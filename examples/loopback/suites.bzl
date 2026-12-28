# SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
"""The suites on fusewire's example, a file system that serves a directory.

They show how to run each on a file system. fusewire runs them on its working
tree with this macro, and this repository on the commit it pins.
"""

load("//test/qemu:guest_filesystem.bzl", "guest_filesystem")
load("//test/qemu:labels.bzl", "own")
load("//test/qemu:ltp_lock_tests.bzl", "LTP_LOCK_PROGRAMS")
load("//test/qemu:qemu_cc_test.bzl", "qemu_cc_test")
load("//test/qemu:sibylfs_data.bzl", "SIBYLFS_DATA")
load("//third_party/pynfs:pynfs_test.bzl", "pynfs_guest_tests", "pynfs_rootfs")

def loopback_suites(program, lists, tables):
    """Declares a test for each suite.

    Args:
        program: the label of fusewire's //examples/loopback.
        lists: the package that has the lists of what the suites find on it
            (pjdfstest.failures, sibylfs.rejected, xfstests.*).
        tables: the guest_tables of the tests. They have no variant on Linux
            6.12 (loopback_not_on in not_on.bzl).
    """
    fs = guest_filesystem(
        name = "loopback",
        daemons = {"plain": program},
        tables = tables,
    )

    # The POSIX suite, a guest for each of its shards.
    qemu_cc_test(
        name = "pjdfstest_test",
        size = "medium",
        srcs = [own("//examples/loopback:pjdfstest_test.cc")],
        data = [
            lists + ":pjdfstest.failures",
            own("//test/qemu:guest/pjdfstest.checks"),
            own("//test/qemu:guest/pjdfstest.shards"),
            own("//test/qemu:pjdfstest_tests"),
            own("//test/qemu:stripped_pjdfstest/pjdfstest"),
        ],
        dcfs = True,
        disks = [("vdb", "ext4", "512M")],
        fs = fs,
        shard_count = 5,
        deps = [
            own("//test/qemu:daemon_mount"),
            own("//test/qemu:pjdfstest"),
            own("@absl//absl/status:status_matchers"),
            own("@absl//absl/strings"),
            own("@bedrock//bedrock/testonly:assert_ok_and_assign"),
            own("@bedrock//bedrock/testonly:files"),
            own("@bedrock//test/qemu:guest"),
            own("@googletest//:gtest"),
            own("@googletest//:gtest_main"),
        ],
    )

    # LTP's lock cases. fcntl14 alone takes 15 s. The guest's memory holds the
    # 29 programs, as //test/qemu:ltp_locks_test_ext4's does.
    qemu_cc_test(
        name = "ltp_test",
        size = "medium",
        srcs = [own("//examples/loopback:ltp_test.cc")],
        asan_mem = 960,
        data = LTP_LOCK_PROGRAMS,
        dcfs = True,
        disks = [("vdb", "ext4", "512M")],
        fs = fs,
        mem = 640,
        deps = [
            own("//test/qemu:daemon_mount"),
            own("//test/qemu:ltp"),
            own("@absl//absl/status:status_matchers"),
            own("@absl//absl/strings"),
            own("@bedrock//bedrock/testonly:assert_ok_and_assign"),
            own("@bedrock//test/qemu:guest"),
            own("@googletest//:gtest"),
            own("@googletest//:gtest_main"),
        ],
    )

    # SibylFS's scripts that were written by hand.
    qemu_cc_test(
        name = "sibylfs_test",
        size = "medium",
        srcs = [own("//examples/loopback:sibylfs_test.cc")],
        asan_mem = 1152,
        data = SIBYLFS_DATA + [
            lists + ":sibylfs.rejected",
            own("//test/qemu:guest/sibylfs.ext4.backing_divergences"),
        ],
        dcfs = True,
        disks = [("vdb", "ext4", "512M")],
        fs = fs,
        mem = 320,
        deps = [
            own("//test/qemu:daemon_mount"),
            own("//test/qemu:sibylfs"),
            own("@absl//absl/status:status_macros"),
            own("@absl//absl/status:status_matchers"),
            own("@absl//absl/status:statusor"),
            own("@absl//absl/strings"),
            own("@bedrock//bedrock/testonly:assert_ok_and_assign"),
            own("@bedrock//bedrock/testonly:files"),
            own("@bedrock//test/qemu:guest"),
            own("@googletest//:gtest"),
            own("@googletest//:gtest_main"),
        ],
    )

    # The Connectathon suite's lock test, a guest for each way to reach the file
    # system: the guest sets up its one NFS server once. The modules and the
    # memory are those of //test/qemu:cthon04_tlock1_ext4_*.
    for mount, cell, modules in [
        ("local", "Locally", []),
        (
            "nfs3",
            "OverNfs3",
            [
                "nfsd",
                "nfsv3",
                "lockd",
            ],
        ),
        (
            "nfs4",
            "OverNfs4",
            [
                "nfsd",
                "nfsv4",
            ],
        ),
    ]:
        qemu_cc_test(
            name = "cthon04_test_%s" % mount,
            size = "small",
            srcs = [own("//examples/loopback:cthon04_test.cc")],
            args = [
                "--gtest_filter=Mounts/LoopbackCthon04Test.Tlock1Passes/" + cell,
                "--gtest_fail_if_no_test_selected",
            ],
            dcfs = True,
            disks = [("vdb", "ext4", "64M")],
            fs = fs,
            mem = 320,
            modules = modules,
            rootfs = own("//third_party/debian:rootfs_cthon04"),
            deps = [
                own("//test/qemu:cthon04_fixture"),
                own("//test/qemu:daemon_mount"),
                own("//test/qemu:nfs_server"),
                own("@absl//absl/base:nullability"),
                own("@absl//absl/status:status_macros"),
                own("@absl//absl/status:statusor"),
                own("@bedrock//bedrock/testonly:case_name"),
                own("@googletest//:gtest"),
                own("@googletest//:gtest_main"),
            ],
        )

    # pynfs's locking groups, the loopback exported beside its backing.
    pynfs_rootfs(
        name = "rootfs_pynfs",
        filesystem = program,
        visibility = ["//visibility:private"],
    )

    pynfs_guest_tests(
        cmdline = "dcfs_pynfs_daemon=/opt/pynfs/loopback fuse.enable_uring=1",
        guest_binary = "/opt/pynfs/runner",
        rootfs = ":rootfs_pynfs",
        tables = tables,
    )

    # The generic tests of xfstests, a guest for each shard.
    qemu_cc_test(
        name = "xfstests_test",
        size = "enormous",
        srcs = [own("//examples/loopback:xfstests_test.cc")],
        # Up to two daemons, each with its quarantine, beside the test's
        # programs: at 3072 MiB on 2026-12-27 the shards had a peak_used of 601
        # to 1430 MiB, reclaim_scans=0, and (1430 + 78 MiB kernel reservation) x
        # 1.5 is 2262.
        asan_mem = 2304,
        data = [
            lists + ":xfstests.excluded",
            lists + ":xfstests.expected_failures",
            lists + ":xfstests.not_run",
        ],
        dcfs = True,
        disks = [("vdb", "ext4", "2G")],
        fs = fs,
        mem = 1024,
        modules = [
            "loop",
            "overlay",
        ],
        rootfs = own("//test/qemu:xfstests_rootfs"),
        shard_count = 8,
        # 17 minutes.
        tags = ["manual"],
        deps = [
            own("//test/qemu:daemon_mount"),
            own("//test/qemu:xfstests"),
            own("//test/qemu:xfstests_lists_lib"),
            own("@absl//absl/status"),
            own("@absl//absl/status:status_macros"),
            own("@absl//absl/status:status_matchers"),
            own("@absl//absl/status:statusor"),
            own("@absl//absl/strings"),
            own("@bedrock//bedrock/testonly:assert_ok_and_assign"),
            own("@bedrock//bedrock/testonly:files"),
            own("@bedrock//bedrock/testonly:process"),
            own("@bedrock//test/qemu:guest"),
            own("@bedrock//test/qemu:rootfs_image"),
            own("@googletest//:gtest"),
            own("@googletest//:gtest_main"),
        ],
    )
