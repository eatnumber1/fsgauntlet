// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// What root can do with a file on the disk of a guest: its owner, attributes,
// project id and verity. An example of a test that starts no file system.

#include <fcntl.h>
#include <linux/capability.h>
#include <linux/fs.h>
#include <linux/fsverity.h>
#include <linux/magic.h>
#include <sys/stat.h>
#include <sys/statfs.h>
#include <sys/sysmacros.h>

#include <cstddef>
#include <cstdint>
#include <span>
#include <string>
#include <string_view>
#include <utility>
#include <vector>

#include "absl/status/status.h"
#include "absl/status/status_matchers.h"
#include "absl/strings/str_cat.h"
#include "bedrock/backing_syscalls.h"
#include "bedrock/fd.h"
#include "bedrock/ioctl_requests.h"  // IWYU pragma: keep
#include "bedrock/span_of.h"
#include "bedrock/testonly/assert_ok_and_assign.h"
#include "bedrock/testonly/files.h"
#include "gmock/gmock.h"
#include "gtest/gtest.h"
#include "test/qemu/guest/posix_acl.h"

namespace {

using ::absl_testing::IsOk;
using ::absl_testing::StatusIs;
using ::bedrock::DirFd;
using ::bedrock::FileDescriptor;
using ::testing::ElementsAreArray;
using ::testing::Not;

constexpr mode_t kFileMode = 0644;
// 2^32 - 1 is no id: chown(2) takes it for "leave it as it is".
constexpr uint32_t kLargestId = 4294967294;

// A file on the guest's disk, which is TEST_TMPDIR.
class FilesystemTest : public testing::Test {
 protected:
  void SetUp() override {
    ASSERT_OK_AND_ASSIGN(
        directory_, bedrock::MakeTempDirectory(testing::TempDir(), "files"));
    path_ = absl::StrCat(directory_, "/file");
    ASSERT_OK_AND_ASSIGN(
        file_, bedrock::BackingOpenat(DirFd::kCwd, path_,
                                      O_CREAT | O_EXCL | O_RDWR, kFileMode));
    ASSERT_OK_AND_ASSIGN(struct statfs filesystem,
                         bedrock::BackingFstatfs(file_));
    is_btrfs_ = std::cmp_equal(filesystem.f_type, BTRFS_SUPER_MAGIC);
    is_xfs_ = std::cmp_equal(filesystem.f_type, XFS_SUPER_MAGIC);
  }
  void TearDown() override {
    file_ = FileDescriptor();
    bedrock::RemoveAll(directory_);
  }

  // Sets the attribute `name` of the file and reads it back.
  void ExpectKept(std::string_view name, std::span<const uint8_t> value) {
    ASSERT_THAT(bedrock::BackingFsetxattr(file_, name, value, 0), IsOk())
        << name;
    std::vector<uint8_t> read(value.size() + 1);
    ASSERT_OK_AND_ASSIGN(
        size_t size,
        bedrock::BackingFgetxattr(file_, name, read.data(), read.size()));
    read.resize(size);
    EXPECT_THAT(read, ElementsAreArray(value)) << name;
  }

  std::string directory_;
  std::string path_;
  FileDescriptor file_;
  bool is_btrfs_ = false;
  bool is_xfs_ = false;
};

TEST_F(FilesystemTest, AFileCanHaveTheLargestOwner) {
  ASSERT_THAT(
      bedrock::BackingFchownat(DirFd::kCwd, path_, kLargestId, kLargestId, 0),
      IsOk());
  ASSERT_OK_AND_ASSIGN(struct stat status, bedrock::BackingFstat(file_));
  EXPECT_EQ(status.st_uid, kLargestId);
  EXPECT_EQ(status.st_gid, kLargestId);
}

TEST_F(FilesystemTest, ADeviceKeepsItsNumber) {
  std::string path = absl::StrCat(directory_, "/null");
  dev_t null_device = makedev(1, 3);
  ASSERT_THAT(bedrock::BackingMknodat(DirFd::kCwd, path, S_IFCHR | kFileMode,
                                      null_device),
              IsOk());
  ASSERT_OK_AND_ASSIGN(struct stat status,
                       bedrock::BackingFstatat(DirFd::kCwd, path));
  EXPECT_EQ(status.st_rdev, null_device);
}

TEST_F(FilesystemTest, AnAttributeOfEachNamespaceKeepsAnyBytes) {
  constexpr std::string_view kBytes("\x04\0\xff", 3);
  ExpectKept("user.any", bedrock::BlobOf(kBytes));
  ExpectKept("trusted.any", bedrock::BlobOf(kBytes));
  // Samba's. No security module is loaded that would read it.
  ExpectKept("security.NTACL", bedrock::BlobOf(kBytes));
}

TEST_F(FilesystemTest, AFileCapabilityIsKept) {
  struct vfs_cap_data capability = {};
  capability.magic_etc = VFS_CAP_REVISION_2 | VFS_CAP_FLAGS_EFFECTIVE;
  capability.data[0].permitted = CAP_TO_MASK(CAP_CHOWN);
  ExpectKept("security.capability",
             bedrock::SpanOf(reinterpret_cast<const uint8_t *>(&capability),
                             sizeof(capability)));
}

TEST_F(FilesystemTest, AnAclAndADefaultAclAreKept) {
  std::vector<uint8_t> acl = dcfs::SearchedBy(kLargestId);
  ExpectKept("system.posix_acl_access", acl);
  ASSERT_OK_AND_ASSIGN(
      FileDescriptor directory,
      bedrock::BackingOpenat(DirFd::kCwd, directory_, O_RDONLY | O_DIRECTORY));
  EXPECT_THAT(
      bedrock::BackingFsetxattr(directory, "system.posix_acl_default", acl, 0),
      IsOk());
}

TEST_F(FilesystemTest, AnImmutableFileCannotBeRemoved) {
  int flags = 0;
  ASSERT_THAT(bedrock::BackingIoctl<FS_IOC_GETFLAGS>(file_, &flags), IsOk());
  int immutable = flags | FS_IMMUTABLE_FL;
  ASSERT_THAT(bedrock::BackingIoctl<FS_IOC_SETFLAGS>(file_, &immutable),
              IsOk());
  EXPECT_THAT(bedrock::BackingUnlinkat(DirFd::kCwd, path_, 0),
              StatusIs(absl::StatusCode::kPermissionDenied));
  EXPECT_THAT(bedrock::BackingIoctl<FS_IOC_SETFLAGS>(file_, &flags), IsOk());
}

TEST_F(FilesystemTest, AnUnnamedFileCanBeGivenAName) {
  ASSERT_OK_AND_ASSIGN(FileDescriptor unnamed,
                       bedrock::BackingOpenat(DirFd::kCwd, directory_,
                                              O_TMPFILE | O_RDWR, kFileMode));
  std::string name = absl::StrCat(directory_, "/named");
  ASSERT_THAT(
      bedrock::BackingLinkat(unnamed, "", DirFd::kCwd, name, AT_EMPTY_PATH),
      IsOk());
  EXPECT_THAT(bedrock::BackingFstatat(DirFd::kCwd, name), IsOk());
}

TEST_F(FilesystemTest, AFileOfExt4OrXfsHasAProjectId) {
  struct fsxattr attributes = {};
  ASSERT_THAT(bedrock::BackingIoctl<FS_IOC_FSGETXATTR>(file_, &attributes),
              IsOk());
  attributes.fsx_projid = kLargestId;
  absl::Status set =
      bedrock::BackingIoctl<FS_IOC_FSSETXATTR>(file_, &attributes).status();
  if (is_btrfs_) {
    EXPECT_THAT(set, Not(IsOk()));
    return;
  }
  ASSERT_THAT(set, IsOk());
  attributes = {};
  ASSERT_THAT(bedrock::BackingIoctl<FS_IOC_FSGETXATTR>(file_, &attributes),
              IsOk());
  EXPECT_EQ(attributes.fsx_projid, kLargestId);
}

TEST_F(FilesystemTest, VeritySealsAFileOfExt4OrBtrfs) {
  constexpr uint32_t kBlockSize = 4096;
  ASSERT_THAT(bedrock::WriteStringToFile(path_, "text"), IsOk());
  // The kernel refuses a file that is open for writing.
  file_ = FileDescriptor();
  ASSERT_OK_AND_ASSIGN(FileDescriptor file,
                       bedrock::BackingOpenat(DirFd::kCwd, path_, O_RDONLY));
  struct fsverity_enable_arg verity = {};
  verity.version = 1;
  verity.hash_algorithm = FS_VERITY_HASH_ALG_SHA256;
  verity.block_size = kBlockSize;
  absl::Status enabled =
      bedrock::BackingIoctl(file, FS_IOC_ENABLE_VERITY, &verity).status();
  if (is_xfs_) {
    EXPECT_THAT(enabled, Not(IsOk()));
    return;
  }
  ASSERT_THAT(enabled, IsOk());
  EXPECT_THAT(bedrock::BackingOpenat(DirFd::kCwd, path_, O_WRONLY),
              StatusIs(absl::StatusCode::kPermissionDenied));
}

}  // namespace
