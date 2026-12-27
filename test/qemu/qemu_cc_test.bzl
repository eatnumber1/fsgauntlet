# SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
"""qemu_cc_test(name, fs, dcfs, ...): bedrock's, with a file system to test."""

load("@bedrock//test/qemu:qemu_cc_test.bzl", bedrock_qemu_cc_test = "qemu_cc_test")
load(":guest_filesystem.bzl", "NO_DAEMON", "fs_build")
load(":tables.bzl", "TABLES")

def guest_test_tables(fs = NO_DAEMON):
    """The guest_tables of a test of `fs` in the package being loaded."""
    here = native.package_relative_label(":all").repo_name
    if fs.tables == None and here == Label("//test/qemu").repo_name:
        return TABLES
    return fs.tables

def qemu_cc_test(
        name,
        size,
        fs = NO_DAEMON,
        dcfs = False,
        programs = {},
        tables = None,
        **kwargs):
    """Declares a GoogleTest test that runs as root in a guest of its own.

    Args:
        name: the test target's name.
        size: the test's tier: small, medium, large or enormous.
        fs: the file system under test (guest_filesystem.bzl).
        dcfs: put the daemon of `fs` in the guest at /test/data/<its name>, for
            a test that mounts it (guest/daemon_mount.h): the checked build for
            the small and medium tiers, where there is one, else the plain one.
            A label names another build to put there.
        programs: more programs, as bedrock's.
        tables: the test's guest_tables, where not those of `fs`.
        **kwargs: the other arguments of bedrock's qemu_cc_test.
    """
    if dcfs:
        daemon = dcfs if type(dcfs) == "string" else fs.daemons[fs_build(fs, size)]
        programs = dict(programs, **{fs.name: daemon})
    bedrock_qemu_cc_test(
        name = name,
        size = size,
        programs = programs,
        tables = tables or guest_test_tables(fs),
        **kwargs
    )
