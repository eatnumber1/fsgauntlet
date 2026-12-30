# SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
"""What this repository has measured and decided of its guest tests.

A row of `limits` is one of bedrock's GUEST_LIMITS, whose comment says what it
is made from (test/qemu/guest_limits.bzl there).
"""

load("@bedrock//test/qemu:guest_tables.bzl", "guest_tables")
load("//examples/loopback:not_on.bzl", "loopback_not_on")

TABLES = guest_tables(
    limits = {
        "//examples/loopback:cthon04_test_local": ("moderate", 173, 6.5, 27.4, "2026-12-26", "plain"),
        "//examples/loopback:cthon04_test_nfs3": ("moderate", 175, 31.9, 48.1, "2026-12-26", "plain"),
        "//examples/loopback:cthon04_test_nfs4": ("moderate", 174, 35.0, 48.8, "2026-12-26", "plain"),
        # Ten plain runs and one sanitized. Median guest wall and
        # longest Bazel action, including startup.
        "//examples/loopback:cthon04_test_nfs3_tt_uml": ("short", 11, 1.8, 4.7, "2026-12-30", "asan"),
        "//examples/loopback:cthon04_test_nfs4_tt_uml": ("short", 11, 2.2, 8.5, "2026-12-30", "asan"),
        "//examples/loopback:ltp_test": ("moderate", 5, 43.2, 93.9, "2026-12-26", "asan"),
        "//examples/loopback:pjdfstest_test": ("long", 10, 53, 128.6, "2026-12-26", "asan"),
        "//examples/loopback:pynfs_0_test_uml": ("moderate", 8, 16, 27.4, "2026-12-26", "plain"),
        "//examples/loopback:pynfs_1_test_uml": ("moderate", 8, 12.5, 21.5, "2026-12-26", "plain"),
        "//examples/loopback:pynfs_2_test_uml": ("moderate", 8, 15.5, 27.4, "2026-12-26", "plain"),
        "//examples/loopback:pynfs_3_test_uml": ("moderate", 8, 13, 22.5, "2026-12-26", "plain"),
        "//examples/loopback:sibylfs_test": ("moderate", 8, 17, 46, "2026-12-26", "asan"),
        "//examples/loopback:xfstests_test": ("eternal", 16, 568, 1143, "2026-12-26", "plain"),
        "//test/qemu:cthon04_failure_test": ("moderate", 124, 16.7, 55.9, "2026-12-19", "plain"),
        # As bedrock's guest_test, which these cases were part of.
        "//test/qemu:daemon_mount_test": ("moderate", 147, 6.0, 30.4, "2026-12-19", "plain"),
        "//test/qemu:kernel_facts_btrfs_drop_caches_test": ("short", 5, 4, 7.9, "2026-12-21", "plain"),
        "//test/qemu:kernel_facts_btrfs_drop_caches_test_6_12": ("short", 5, 5, 8.5, "2026-12-21", "plain"),
        "//test/qemu:kernel_facts_btrfs_drop_caches_test_latest": ("short", 5, 4, 4.9, "2026-12-21", "plain"),
        "//test/qemu:nfs_server_test": ("short", 99, 3.8, 13.1, "2026-12-19", "plain"),
        "//test/qemu:sibylfs_selftest_test": ("short", 165, 5.3, 17, "2026-12-19", "plain"),
        "//test/qemu:xfstests_image_test": ("moderate", 3, 22.7, 23.3, "2026-12-28", "asan"),
        "//third_party/pynfs:pynfs_file_test": ("short", 101, 3.8, 9.5, "2026-12-19", "plain"),
        "//third_party/pynfs:pynfs_runner_cleanup_test": ("short", 103, 4.4, 13.6, "2026-12-19", "plain"),
    },
    not_on = loopback_not_on("//examples/loopback") | {
        "//test/qemu:daemon_mount_test": {
            "6_12": "its file system needs FUSE over io_uring",
        },
    },
    push = {
        "//test/qemu:nfs_server_test": {
            kernel: "NFS server: the start of nfsd and mountd, which every " +
                    "NFS test needs"
            for kernel in ["6_12", "latest"]
        },
    },
)
