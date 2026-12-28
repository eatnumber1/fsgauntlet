// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// The Connectathon suite's lock test on the loopback file system: on the mount
// itself, and by an NFS client of an export of it.

#include "test/qemu/guest/cthon04_test.h"

#include <memory>
#include <optional>
#include <string>

#include "absl/base/nullability.h"
#include "absl/status/status_macros.h"
#include "absl/status/statusor.h"
#include "bedrock/testonly/case_name.h"
#include "gtest/gtest.h"
#include "test/qemu/guest/daemon_mount.h"
#include "test/qemu/guest/nfs_server.h"

namespace loopback {
namespace {

using ::dcfs::DaemonMount;
using ::dcfs::NfsVersion;

// The NFS version of a mount, or none for a local one.
using MountCase = bedrock::NamedInput<std::optional<NfsVersion>>;

class LoopbackCthon04Test : public dcfs::Cthon04Test,
                            public testing::WithParamInterface<MountCase> {
 protected:
  absl::StatusOr<std::unique_ptr<DaemonMount> absl_nonnull> StartFileSystem(
      const std::string &source, const std::string &mount) const override {
    RETURN_IF_ERROR(dcfs::TurnOnFuseRing());
    return DaemonMount::Start({.program = "/test/data/loopback",
                               .argv = {"loopback", source, mount},
                               .type = "fuse.loopback",
                               .mountpoint = mount});
  }
};

// NOLINTNEXTLINE(misc-override-with-different-visibility): gtest macro code
TEST_P(LoopbackCthon04Test, Tlock1Passes) { RunCell(1, GetParam().input); }

// A guest runs one of these, as the Debian image is set up once.
// NOLINTNEXTLINE(modernize-type-traits): gtest macro expansion.
INSTANTIATE_TEST_SUITE_P(Mounts, LoopbackCthon04Test,
                         testing::Values(MountCase{"Locally", std::nullopt},
                                         MountCase{"OverNfs3", NfsVersion::kV3},
                                         MountCase{"OverNfs4",
                                                   NfsVersion::kV4}),
                         bedrock::CaseName());

}  // namespace
}  // namespace loopback
