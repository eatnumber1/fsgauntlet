// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// test/other_module pins the same commits as this module. Bazel reads only the
// root module's overrides, so with others it would test this module against a
// bedrock that nobody uses with it, and pass.

#include <string>
#include <string_view>
#include <vector>

#include "absl/strings/str_split.h"
#include "bedrock/testonly/assert_ok_and_assign.h"
#include "bedrock/testonly/files.h"
#include "gmock/gmock.h"
#include "gtest/gtest.h"

namespace dcfs {
namespace {

using ::testing::IsEmpty;
using ::testing::Not;
using ::testing::UnorderedElementsAreArray;

// Each git_override(...) of a MODULE.bazel, as buildifier writes it: its last
// line is a lone parenthesis.
std::vector<std::string> GitOverrides(std::string_view module_file) {
  std::vector<std::string> overrides;
  bool inside = false;
  for (std::string_view line : absl::StrSplit(module_file, '\n')) {
    if (line == "git_override(") {
      inside = true;
      overrides.emplace_back();
    }
    if (inside) {
      overrides.back().append(line).append("\n");
    }
    if (line == ")") {
      inside = false;
    }
  }
  return overrides;
}

TEST(PinsTest, TheOtherModuleHasTheOverridesOfThisOne) {
  ASSERT_OK_AND_ASSIGN(std::string ours, ReadFileToString("MODULE.bazel"));
  ASSERT_OK_AND_ASSIGN(std::string other,
                       ReadFileToString("test/other_module/MODULE.bazel"));
  EXPECT_THAT(GitOverrides(ours), Not(IsEmpty()));
  EXPECT_THAT(GitOverrides(other),
              UnorderedElementsAreArray(GitOverrides(ours)))
      << "copy the git_override()s of MODULE.bazel to "
         "test/other_module/MODULE.bazel";
}

}  // namespace
}  // namespace dcfs
