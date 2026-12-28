// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// The "sleep 1" of pjdfstest's tests, as the patched tests/misc.sh runs it
// (0002-sleep-margin.patch): it waits longer than the whole second the tests
// name, so that two changes it separates are stamped in different seconds
// whatever the lag of the kernel's coarse clock.
#include <sys/wait.h>

#include <string>
#include <string_view>
#include <vector>

#include "absl/strings/ascii.h"
#include "absl/strings/match.h"
#include "absl/strings/numbers.h"
#include "absl/strings/str_cat.h"
#include "absl/strings/str_split.h"
#include "bedrock/subprocess.h"
#include "bedrock/testonly/assert_ok_and_assign.h"
#include "gmock/gmock.h"
#include "gtest/gtest.h"
#include "test/qemu/test_environment_value.h"

namespace dcfs {
namespace {

using ::testing::IsEmpty;
using ::testing::Not;

// The path of tests/misc.sh among the files of the suite.
std::string MiscSh() {
  for (std::string_view file :
       absl::StrSplit(TestEnvironmentValue("PJDFSTEST_TESTS"), ' ')) {
    if (absl::EndsWith(file, "/tests/misc.sh")) return std::string(file);
  }
  return "";
}

// The function sleep() of misc.sh runs with `command`, which would start the
// program, replaced by one that prints what it was given.
TEST(PjdfstestSleepTest, SleepOneSecondWaitsLongerThanOneSecond) {
  std::string busybox = TestEnvironmentValue("BUSYBOX");
  std::string misc_sh = MiscSh();
  ASSERT_THAT(misc_sh, Not(IsEmpty())) << "tests/misc.sh is not in the data";
  std::string script =
      absl::StrCat("eval \"$(", busybox, " sed -n '/^sleep()/,/^}/p' ", misc_sh,
                   ")\"\n", "command() { shift; echo \"$@\"; }\n", "sleep 1\n");
  std::vector<std::string> argv = {"sh", "-c", script};
  ASSERT_OK_AND_ASSIGN(ProgramRun run,
                       RunProgram(busybox, argv, Capture::kOutput));
  ASSERT_TRUE(WIFEXITED(run.wait_status) && WEXITSTATUS(run.wait_status) == 0)
      << run.output;
  double seconds = 0;
  ASSERT_TRUE(
      absl::SimpleAtod(absl::StripAsciiWhitespace(run.output), &seconds))
      << run.output;
  EXPECT_GT(seconds, 1.0);
}

}  // namespace
}  // namespace dcfs
