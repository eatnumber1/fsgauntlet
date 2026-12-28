# SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
"""A file system as a module that depends on fsgauntlet describes it."""

load("@bedrock//test/qemu:guest_tables.bzl", "guest_tables")
load("@fsgauntlet//test/qemu:guest_filesystem.bzl", "guest_filesystem")

# How long each test took here. One with no measurement yet is in `unmeasured`.
TABLES = guest_tables(
    not_on = {
        "//file_system:guest_test": {
            "6_12": "the file system needs FUSE over io_uring",
        },
    },
    unmeasured = [
        "//file_system:guest_test",
    ] + ["//file_system:pynfs_%d_test_uml" % shard for shard in range(4)],
)

# The daemon is fusewire's example, which the test starts under this name.
FILE_SYSTEM = guest_filesystem(
    name = "own_loopback",
    daemons = {"plain": "@fusewire//examples/loopback"},
    tables = TABLES,
)
