# SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
"""The file system a guest test tests: its daemon.

qemu_cc_test takes it as `fs`, NO_DAEMON unless the test says otherwise. It is a
struct, not a provider: the macro chooses labels by the test's size while the
package loads, and a provider is read only in analysis.
"""

load("@bedrock//test/qemu:refusals.bzl", "refusal")

def guest_filesystem_refusal(name, daemons):
    """Why guest_filesystem refuses this description, or None."""
    if not name or "/" in name:
        return refusal(
            "guest_filesystem(): name \"%s\" is not a file name" % name,
            "give the daemon's file name in the guest, with no slash",
            "test/qemu/guest_filesystem.bzl, \"guest_filesystem: name\"",
        )
    if daemons and "plain" not in daemons:
        return refusal(
            "guest_filesystem(%s): daemons has no \"plain\"" % name,
            "give the build that ships as daemons[\"plain\"]",
            "test/qemu/guest_filesystem.bzl, \"guest_filesystem: daemons\"",
        )
    return None

def fs_daemon_refusal(name, daemons):
    """Why a test cannot have the daemon of the file system `name`, or None."""
    if not daemons:
        return refusal(
            "the file system %s has no daemon" % name,
            "give the test the `fs` whose daemon it starts, or take " +
            "`dcfs` out",
            "test/qemu/guest_filesystem.bzl, \"guest_filesystem: daemons\"",
        )
    return None

def guest_filesystem(name, daemons, tables = None):
    """Describes a file system to qemu_cc_test.

    Args:
        name: the daemon's file name in the guest (/test/data/<name>).
        daemons: the daemon's label by build: "plain", the build that ships,
            and, where the file system has one, "checked", the testonly build
            that checks its own invariants. Empty for tests that start no
            daemon, such as those of the kernel's file systems.
        tables: the guest_tables of its tests (guest_tables.bzl of bedrock),
            where they are not given to each. With none, a test in another
            repository has the timeout class "eternal".

    Returns:
        The struct, for `fs`.
    """
    problem = guest_filesystem_refusal(name, daemons)
    if problem:
        fail(problem)
    return struct(name = name, daemons = daemons, tables = tables)

def fs_build(fs, size):
    """The daemon build a test of tier `size` runs when it names none.

    The small and medium tiers run the checked build, where the file system has
    one, and the others the plain one.
    """
    problem = fs_daemon_refusal(fs.name, fs.daemons)
    if problem:
        fail(problem)
    if size in ("small", "medium") and "checked" in fs.daemons:
        return "checked"
    return "plain"

# No daemon: the test runs on the disks of the guest alone.
NO_DAEMON = guest_filesystem(name = "none", daemons = {})
