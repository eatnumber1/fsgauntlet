// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// How many system calls, allocations of memory and instructions it takes to lay
// out the root file systems of the guests (guest_rootfs.h). The numbers grow
// with each file of Debian, of xfstests and of SQLite, which are thousands. No
// proof tried: it is callgrind that counts.
#include "bedrock/testonly/instruction_counts.h"

#include <array>
#include <cstddef>
#include <cstdint>
#include <string>
#include <string_view>
#include <vector>

#include "absl/base/attributes.h"
#include "absl/base/nullability.h"
#include "absl/log/check.h"
#include "absl/status/status.h"
#include "absl/status/status_macros.h"
#include "absl/status/status_matchers.h"
#include "absl/status/statusor.h"
#include "absl/strings/str_cat.h"
#include "absl/strings/str_format.h"
#include "bedrock/span_of.h"
#include "bedrock/syscalls.h"
#include "bedrock/testonly/assert_ok_and_assign.h"
#include "gmock/gmock.h"
#include "gtest/gtest.h"
#include "test/qemu/guest_rootfs.h"
#include "tools/script_test.h"

namespace dcfs {
namespace {

using ::absl_testing::IsOk;

constexpr int64_t kEpoch = 1700000000;
// How many files there are of each kind.
constexpr int kFiles = 100;

// All that is counted runs in here.
template <typename Work>
ABSL_ATTRIBUTE_NOINLINE void Counted(const Work &work) {
  work();
}

template <typename Work>
void Count(std::string_view operation, const Work &work) {
  CountInstructions(operation, [&] { Counted(work); });
}

// Writes the files `prefix`0`suffix` and so on, and returns their names.
absl::StatusOr<std::vector<std::string>> MakeFiles(std::string_view prefix,
                                                   std::string_view suffix) {
  std::vector<std::string> names;
  for (int i = 0; i < kFiles; ++i) {
    names.push_back(absl::StrCat(prefix, i, suffix));
    RETURN_IF_ERROR(ScriptWriteFile(names.back(), "_begin_fstest auto\n"));
  }
  return names;
}

void CountTree(std::string_view operation) {
  ASSERT_OK_AND_ASSIGN(std::string busybox,
                       syscalls::readlink("/proc/self/exe"));
  // The names are relative, since a longer one takes more instructions.
  ASSERT_OK_AND_ASSIGN(std::string directory, ScriptNewDirectory("inputs"));
  ASSERT_THAT(syscalls::chdir(directory), IsOk());
  ASSERT_THAT(syscalls::symlink(busybox, "busybox"), IsOk());
  if (operation == "sqlite_tree") {
    SqliteInputs inputs;
    inputs.busybox = "./busybox";
    ASSERT_THAT(ScriptWriteFile("testfixture", ""), IsOk());
    inputs.testfixture = "testfixture";
    ASSERT_OK_AND_ASSIGN(
        inputs.tests,
        MakeFiles("external/+http_archive+sqlite_src/test/", ".test"));
    Count(operation, [&] { CHECK_OK(SqliteTree(inputs, kEpoch)); });
    return;
  }
  XfstestsInputs inputs;
  inputs.busybox = "./busybox";
  inputs.debian = "debian";
  ASSERT_THAT(MakeFiles("debian/usr/bin/", ""), IsOk());
  ASSERT_OK_AND_ASSIGN(
      inputs.xfstests,
      MakeFiles("external/+http_archive+xfstests/tests/generic/1000", ""));
  Count(operation, [&] { CHECK_OK(XfstestsTree(inputs, kEpoch)); });
}

TEST(InstructionCountsTest, EachTreeHasItsNumbers) {
  constexpr std::array<std::string_view, 2> kOperations = {"xfstests_tree",
                                                           "sqlite_tree"};
  ExpectPinnedInstructions(
      {.names = kOperations,
       .code = {.loop_entry = "void dcfs::(anonymous namespace)::Counted<",
                .test_only = {},
                .trampolines = {},
                .hooks = {}}},
      CountTree);
}

}  // namespace
}  // namespace dcfs

int main(int argc, char *absl_nonnull *absl_nonnull argv) {
  // As the busybox of a tree, which is asked for its applets.
  std::string_view last = dcfs::SpanOf(argv, static_cast<size_t>(argc)).back();
  if (last == "--list-full") {
    absl::PrintF("bin/sh\nusr/bin/awk\n");
    return 0;
  }
  ::testing::InitGoogleTest(&argc, argv);
  return RUN_ALL_TESTS();
}
