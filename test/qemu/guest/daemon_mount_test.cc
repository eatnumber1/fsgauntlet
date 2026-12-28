// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// DaemonMount and StatTopmostRoot, in a guest, against a mount of the example.
#include "test/qemu/guest/daemon_mount.h"

#include <fcntl.h>
#include <linux/fuse.h>
#include <sched.h>
// include-cleaner looks for SIGKILL in <signal.h>, not <csignal>.
// NOLINTNEXTLINE(modernize-deprecated-headers): the macro's header
#include <signal.h>
#include <sys/mount.h>  // IWYU pragma: keep (MS_* macros)
#include <sys/poll.h>
#include <sys/stat.h>
#include <sys/types.h>

// include-cleaner looks for WEXITED in <stdlib.h>, not <cstdlib>.
// NOLINTNEXTLINE(modernize-deprecated-headers): the macro's header
#include <stdlib.h>

#include <array>
#include <cstddef>
#include <cstdint>
#include <memory>
#include <span>
#include <string>
#include <string_view>
#include <utility>
#include <vector>

#include "absl/base/log_severity.h"
#include "absl/cleanup/cleanup.h"
#include "absl/log/scoped_mock_log.h"
#include "absl/status/status.h"
#include "absl/status/status_macros.h"
#include "absl/status/status_matchers.h"
#include "absl/status/statusor.h"
#include "absl/strings/match.h"
#include "absl/strings/str_cat.h"
#include "absl/time/time.h"
#include "bedrock/backing_syscalls.h"
#include "bedrock/fd.h"
#include "bedrock/ret_check.h"
#include "bedrock/span_of.h"
#include "bedrock/status.h"
#include "bedrock/syscalls.h"
#include "bedrock/syscalls_process.h"
#include "bedrock/testonly/assert_ok_and_assign.h"
#include "bedrock/testonly/files.h"
#include "bedrock/testonly/process.h"
#include "gmock/gmock.h"
#include "gtest/gtest.h"
#include "test/qemu/guest/guest.h"

namespace dcfs {
namespace {

using ::absl_testing::IsOk;
using ::absl_testing::IsOkAndHolds;
using ::absl_testing::StatusIs;
using ::testing::AllOf;
using ::testing::ElementsAre;
using ::testing::HasSubstr;
using ::testing::IsEmpty;

// What fusewire's example file system (its examples/loopback) serves, and
// where.
struct LoopbackSpec {
  std::string source;
  std::string mountpoint;
  std::string extra_argument = {};
};

// A source directory on the guest's disk and a mount point (/mnt is
// guest/init's).
absl::StatusOr<LoopbackSpec> NewSpec(std::string_view name) {
  LoopbackSpec spec = {.source = absl::StrCat(TestTmp(), "/", name, "-src"),
                       .mountpoint = absl::StrCat("/mnt/", name)};
  RETURN_IF_ERROR(TurnOnFuseRing());
  RETURN_IF_ERROR(Mkdir(spec.source));
  RETURN_IF_ERROR(Mkdir(spec.mountpoint));
  return spec;
}

absl::StatusOr<std::unique_ptr<DaemonMount>> StartLoopback(
    const LoopbackSpec &spec) {
  std::vector<std::string> argv = {"loopback", spec.source, spec.mountpoint};
  if (!spec.extra_argument.empty()) argv.push_back(spec.extra_argument);
  return DaemonMount::Start({.program = "/test/data/loopback",
                             .argv = std::move(argv),
                             .type = "fuse.loopback",
                             .mountpoint = spec.mountpoint});
}

// The request of `opcode` on the node `nodeid` read from the FUSE device
// `device`; an error if the next request is another.
absl::StatusOr<fuse_in_header> ReadRequest(const FileDescriptor &device,
                                           uint32_t opcode, uint64_t nodeid) {
  // fs/fuse/dev.c:fuse_dev_do_read refuses a buffer smaller than this, and a
  // server that grants a max_write of 4096 needs no larger one (Linux
  // v7.3-rc7).
  std::array<char, FUSE_MIN_READ_BUFFER> buffer{};
  ASSIGN_OR_RETURN(size_t n, BackingRead(device, buffer.data(), buffer.size()));
  fuse_in_header header = {};
  RET_CHECK_GE(n, sizeof(header)) << "a FUSE request has its header";
  header = Load<fuse_in_header>(std::span<const char>(buffer));
  if (header.opcode != opcode || header.nodeid != nodeid) {
    return FailedPreconditionErrorBuilder()
           << "the server read opcode " << header.opcode << " on node "
           << header.nodeid << ", not " << opcode << " on " << nodeid;
  }
  return header;
}

// Writes the reply `out` of `size` bytes to the request `header`.
absl::Status Reply(const FileDescriptor &device, const fuse_in_header &header,
                   const void *out, size_t size) {
  fuse_out_header reply = {};
  reply.len = static_cast<uint32_t>(sizeof(reply) + size);
  reply.unique = header.unique;
  std::string bytes(reinterpret_cast<const char *>(&reply), sizeof(reply));
  bytes.append(static_cast<const char *>(out), size);
  ASSIGN_OR_RETURN(size_t n, BackingWrite(device, bytes.data(), bytes.size()));
  RET_CHECK_EQ(n, bytes.size()) << "a FUSE reply is written whole";
  return absl::OkStatus();
}

// In a mount namespace of its own, a FUSE server of this function's own at
// `mountpoint`, and StatTopmostRoot of it in a child: OK if that stat asked
// the server, which it can only after the server answered FUSE_INIT
// (fs/fuse/dev.c:fuse_get_req, Linux v7.3-rc7). An error if the child ended
// first: the filesystem under the mount answered. The server fails, after
// reading it, on a stat request of another opcode than `stat_opcode`.
absl::Status StatTopmostRootAsksTheServer(std::string_view mountpoint,
                                          uint32_t stat_opcode) {
  RETURN_IF_ERROR(syscalls::unshare(CLONE_NEWNS));
  RETURN_IF_ERROR(
      BackingMount("none", "/", nullptr, MS_REC | MS_PRIVATE, nullptr));
  ASSIGN_OR_RETURN(FileDescriptor device,
                   BackingOpenat(DirFd::kCwd, "/dev/fuse", O_RDWR));
  std::string data = FuseMountData(device);
  RETURN_IF_ERROR(
      BackingMount("stat-root", mountpoint, "fuse", 0, data.c_str()));
  // A request the server has read waits for its answer even through SIGKILL
  // (fs/fuse/dev.c:request_wait_answer); the device's last release aborts
  // the connection, which ends it (fuse_dev_release). So the waiter holds no
  // reference to the device, and the cleanup closes the server's first.
  ASSIGN_OR_RETURN(pid_t waiter, syscalls::fork());
  if (waiter == 0) {
    bool stated = device.Close().ok() && StatTopmostRoot(mountpoint).ok();
    syscalls::_exit(stated ? 0 : 1);
  }
  absl::Cleanup reap = [waiter, &device] {
    device.Close().IgnoreError();
    syscalls::kill(waiter, SIGKILL).IgnoreError();
    syscalls::waitpid(waiter, nullptr, 0).IgnoreError();
  };
  ASSIGN_OR_RETURN(FileDescriptor waiter_done, syscalls::pidfd_open(waiter));

  // The mount queued FUSE_INIT (fs/fuse/inode.c:fuse_fill_super), which
  // names no node.
  ASSIGN_OR_RETURN(fuse_in_header init, ReadRequest(device, FUSE_INIT, 0));
  fuse_init_out init_out = {};
  init_out.major = FUSE_KERNEL_VERSION;
  init_out.minor = FUSE_KERNEL_MINOR_VERSION;
  // The smallest the kernel takes (fs/fuse/inode.c:process_init_reply).
  constexpr uint32_t kMaxWrite = 4096;
  init_out.max_write = kMaxWrite;
  RETURN_IF_ERROR(Reply(device, init, &init_out, sizeof(init_out)));

  // The waiter's stat reaches the server, or the waiter ends without it.
  std::array<syscalls::PollEntry, 2> wait = {
      syscalls::PollEntry{.fd = device, .events = POLLIN},
      syscalls::PollEntry{.fd = waiter_done, .events = POLLIN}};
  RETURN_IF_ERROR(syscalls::poll(wait, absl::InfiniteDuration()).status());
  if ((wait[0].revents & POLLIN) == 0) {
    return FailedPreconditionErrorBuilder()
           << "StatTopmostRoot(" << mountpoint
           << ") returned without asking the server";
  }
  ASSIGN_OR_RETURN(fuse_in_header getattr,
                   ReadRequest(device, stat_opcode, FUSE_ROOT_ID));
  // chosen: an empty directory's mode and link count, which no check reads.
  constexpr mode_t kRootMode = S_IFDIR | 0755;
  constexpr uint32_t kRootLinks = 2;
  fuse_attr_out attr_out = {};
  attr_out.attr.ino = FUSE_ROOT_ID;
  attr_out.attr.mode = kRootMode;
  attr_out.attr.nlink = kRootLinks;
  RETURN_IF_ERROR(Reply(device, getattr, &attr_out, sizeof(attr_out)));
  int wait_status = -1;
  RETURN_IF_ERROR(syscalls::waitpid(waiter, &wait_status, 0).status());
  std::move(reap).Cancel();
  RET_CHECK_EQ(wait_status, 0) << "the stat of the served root succeeds";
  return absl::OkStatus();
}

// StatTopmostRootAsksTheServer(`mountpoint`, `stat_opcode`) in a child, whose
// mount namespace ends with it.
absl::Status InChildStatTopmostRootAsksTheServer(std::string_view mountpoint,
                                                 uint32_t stat_opcode) {
  return InChild([&]() -> absl::StatusOr<std::string> {
           RETURN_IF_ERROR(
               StatTopmostRootAsksTheServer(mountpoint, stat_opcode));
           return "";
         })
      .status();
}

TEST(StatTopmostRootTest, AsksTheServerOfAMountOnADirectory) {
  std::string dir = absl::StrCat(TestTmp(), "/stat_topmost");
  ASSERT_THAT(Mkdir(dir), IsOk());
  EXPECT_THAT(InChildStatTopmostRootAsksTheServer(dir, FUSE_GETATTR), IsOk());
}

// The check's own failure after the server has read the waiter's request
// is reported, not a hang: here the server expects a FUSE_LOOKUP.
TEST(StatTopmostRootTest, AServerThatFailsAfterReadingTheRequestEnds) {
  std::string dir = absl::StrCat(TestTmp(), "/stat_topmost_fails");
  ASSERT_THAT(Mkdir(dir), IsOk());
  EXPECT_THAT(InChildStatTopmostRootAsksTheServer(dir, FUSE_LOOKUP),
              StatusIs(absl::StatusCode::kFailedPrecondition,
                       absl::StrCat("the server read opcode ", FUSE_GETATTR,
                                    " on node ", FUSE_ROOT_ID, ", not ",
                                    FUSE_LOOKUP, " on ", FUSE_ROOT_ID)));
}

// A walk of "/" starts at the process's root and stays there
// (fs/namei.c:path_init and nd_jump_root; link_path_walk returns at once when
// nothing follows the slashes), so a stat of "/" is answered by the
// filesystem under a mount stacked on it (Linux v7.3-rc7).
TEST(StatTopmostRootTest, AsksTheServerOfAMountOnTheProcessRoot) {
  EXPECT_THAT(InChildStatTopmostRootAsksTheServer("/", FUSE_GETATTR), IsOk());
}

TEST(DaemonMountTest, ServesTheBackingAndUnmountsCleanly) {
  ASSERT_OK_AND_ASSIGN(LoopbackSpec spec, NewSpec("serve"));
  ASSERT_THAT(WriteFile(absl::StrCat(spec.source, "/f"), "data"), IsOk());
  absl::StatusOr<std::unique_ptr<DaemonMount>> mount = StartLoopback(spec);
  ASSERT_THAT(mount, IsOk());
  EXPECT_THAT(ListDirectory(spec.mountpoint), IsOkAndHolds(ElementsAre("f")));
  ASSERT_THAT(WriteFile(absl::StrCat(spec.mountpoint, "/g"), "through"),
              IsOk());
  EXPECT_THAT(CompareTrees(spec.mountpoint, spec.source), IsOk());
  EXPECT_THAT((*mount)->Unmount(), IsOk());
  EXPECT_THAT(ListDirectory(spec.mountpoint), IsOkAndHolds(IsEmpty()));
}

TEST(DaemonMountTest, ACrashedDaemonLeavesTheBackingAndItCanBeMountedAgain) {
  ASSERT_OK_AND_ASSIGN(LoopbackSpec spec, NewSpec("crash"));
  absl::StatusOr<std::unique_ptr<DaemonMount>> mount = StartLoopback(spec);
  ASSERT_THAT(mount, IsOk());
  ASSERT_THAT(WriteFile(absl::StrCat(spec.mountpoint, "/f"), "x"), IsOk());
  ASSERT_THAT((*mount)->Crash(), IsOk());
  EXPECT_THAT(ListDirectory(spec.mountpoint), IsOkAndHolds(IsEmpty()));
  absl::StatusOr<std::unique_ptr<DaemonMount>> again = StartLoopback(spec);
  ASSERT_THAT(again, IsOk());
  EXPECT_THAT(ListDirectory(spec.mountpoint), IsOkAndHolds(ElementsAre("f")));
  EXPECT_THAT((*again)->Unmount(), IsOk());
}

// Running() says whether the daemon was reaped, not whether it is alive:
// Alive() is the check that a daemon has not died unnoticed.
TEST(DaemonMountTest, AnExitedButUnreapedDaemonIsNotAlive) {
  ASSERT_OK_AND_ASSIGN(LoopbackSpec spec, NewSpec("alive"));
  absl::StatusOr<std::unique_ptr<DaemonMount>> mount = StartLoopback(spec);
  ASSERT_THAT(mount, IsOk());
  EXPECT_THAT((*mount)->Alive(), IsOk());
  ASSERT_OK_AND_ASSIGN(pid_t pid, (*mount)->Running());
  ASSERT_THAT((*mount)->Kill(), IsOk());
  // Wait for the exit without reaping: the daemon is a zombie, so Running()
  // still answers.
  ASSERT_OK_AND_ASSIGN(syscalls::WaitIdResult ended,
                       syscalls::waitid(pid, WEXITED | WNOWAIT));
  ASSERT_EQ(ended.pid, pid);
  EXPECT_THAT((*mount)->Running(), IsOk());
  EXPECT_THAT((*mount)->Alive(), StatusIs(absl::StatusCode::kInternal,
                                          HasSubstr("was killed by signal 9")));
  EXPECT_THAT((*mount)->Crash(), IsOk());
}

TEST(DaemonMountTest, ADaemonThatExitsWithoutMountingIsReported) {
  ASSERT_OK_AND_ASSIGN(LoopbackSpec spec, NewSpec("bad"));
  absl::StrAppend(&spec.source, "-missing");
  EXPECT_THAT(StartLoopback(spec), StatusIs(absl::StatusCode::kInternal,
                                            HasSubstr("without mounting")));
}

TEST(DaemonMountTest, AMountPointThatDoesNotExistIsAnError) {
  ASSERT_OK_AND_ASSIGN(LoopbackSpec spec, NewSpec("nowhere"));
  absl::StrAppend(&spec.mountpoint, "-missing");
  EXPECT_THAT(StartLoopback(spec),
              StatusIs(absl::StatusCode::kInternal,
                       HasSubstr("No such file or directory")));
}

TEST(DaemonMountTest, TheErrorCarriesWhatTheDaemonWrote) {
  ASSERT_OK_AND_ASSIGN(LoopbackSpec spec, NewSpec("log"));
  spec.extra_argument = "one_too_many";
  EXPECT_THAT(StartLoopback(spec),
              StatusIs(absl::StatusCode::kInternal,
                       HasSubstr("usage: loopback SOURCE MOUNTPOINT")));
}

TEST(DaemonMountTest, AMountThatIsGoneCannotBeUnmountedOrCrashedAgain) {
  ASSERT_OK_AND_ASSIGN(LoopbackSpec spec, NewSpec("twice"));
  absl::StatusOr<std::unique_ptr<DaemonMount>> mount = StartLoopback(spec);
  ASSERT_THAT(mount, IsOk());
  ASSERT_THAT((*mount)->Unmount(), IsOk());
  EXPECT_THAT((*mount)->Unmount(),
              StatusIs(absl::StatusCode::kFailedPrecondition,
                       HasSubstr("already unmounted or crashed")));
  EXPECT_THAT((*mount)->Crash(),
              StatusIs(absl::StatusCode::kFailedPrecondition,
                       HasSubstr("already unmounted or crashed")));
}

TEST(DaemonMountTest, ADaemonKilledAtUnmountIsReported) {
  ASSERT_OK_AND_ASSIGN(LoopbackSpec spec, NewSpec("killed"));
  absl::StatusOr<std::unique_ptr<DaemonMount>> mount = StartLoopback(spec);
  ASSERT_THAT(mount, IsOk());
  ASSERT_THAT(RunCommand({"/bin/busybox", "killall", "-9", "loopback"}),
              IsOk());
  EXPECT_THAT((*mount)->Unmount(),
              StatusIs(absl::StatusCode::kInternal,
                       HasSubstr("was killed by signal 9 at unmount")));
}

TEST(DaemonMountTest, ALogThatCannotBeReadIsSaidSoInTheError) {
  ASSERT_OK_AND_ASSIGN(LoopbackSpec spec, NewSpec("nolog"));
  absl::StatusOr<std::unique_ptr<DaemonMount>> mount = StartLoopback(spec);
  ASSERT_THAT(mount, IsOk());
  // The only log in /tmp is this mount's: the others are gone with theirs.
  ASSERT_OK_AND_ASSIGN(std::vector<std::string> names, ListDirectory("/tmp"));
  for (const std::string &name : names) {
    if (absl::StartsWith(name, "daemon-")) {
      ASSERT_THAT(syscalls::unlink(absl::StrCat("/tmp/", name)), IsOk());
    }
  }
  ASSERT_THAT(RunCommand({"/bin/busybox", "killall", "-9", "loopback"}),
              IsOk());
  EXPECT_THAT((*mount)->Unmount(),
              StatusIs(absl::StatusCode::kInternal,
                       AllOf(HasSubstr("was killed by signal 9 at unmount"),
                             HasSubstr("its stderr: unreadable ("))));
}

TEST(DaemonMountTest, ADestroyedMountThatCannotBeCleanedUpSaysSo) {
  ASSERT_OK_AND_ASSIGN(LoopbackSpec spec, NewSpec("leftover"));
  absl::StatusOr<std::unique_ptr<DaemonMount>> mount = StartLoopback(spec);
  ASSERT_THAT(mount, IsOk());
  // The daemon exits by itself; the destructor's lazy umount then finds
  // nothing mounted.
  ASSERT_THAT(RunCommand({"/bin/umount", spec.mountpoint}), IsOk());
  absl::ScopedMockLog log(absl::MockLogDefault::kIgnoreUnexpected);
  EXPECT_CALL(log, Log(absl::LogSeverity::kError, testing::_,
                       AllOf(HasSubstr("Cleaning up the mount on"),
                             HasSubstr("/bin/umount -l"))));
  log.StartCapturingLogs();
  mount->reset();
}

}  // namespace
}  // namespace dcfs
