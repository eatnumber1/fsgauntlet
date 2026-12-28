# SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
"""xfstests_rootfs: the image of the xfstests guests."""

load(
    "//third_party/xfstests:helpers.bzl",
    "XFSTESTS_AIO_DIO_REGRESS",
    "XFSTESTS_HELPERS",
    "XFSTESTS_VFS_HELPERS",
)
load(":labels.bzl", "own")

def _locations(labels):
    return "".join([" $(locations %s)" % label for label in labels])

def xfstests_rootfs(
        name,
        helpers = [],
        lists = [],
        wrappers = {},
        visibility = None):
    """An ext4 image with xfstests and what it runs on (guest/xfstests.h).

    The runtime (bash, GNU coreutils, util-linux's mount, xfs_io and the rest of
    the tests' tools from Debian, xfstests' scripts and its helper programs) is
    far too big for the busybox initramfs. third_party/xfstests/README.md, "The
    runtime", has the list of what is in it and what was left out.

    The image needs nothing of a file system under test: its test copies the
    mount helper in (examples/loopback/xfstests_test.cc). The arguments add
    what a file system wants there from the start.

    Args:
        name: the target's name; the image is <name>.ext4.
        helpers: labels of more programs for /xfstests/src, each named
            helper_<name>.
        lists: labels of files for /xfstests/dcfs.
        wrappers: programs for /usr/local/bin, which is before /bin in PATH:
            name to label.
        visibility: the target's.
    """
    programs = [
        own("@xfstests//:" + program)
        for program in ["fsstress", "fsx", "aio-stress"] + [
            "helper_aio-dio-regress_" + helper
            for helper in XFSTESTS_AIO_DIO_REGRESS
        ] + ["helper_fssum"] + [
            "helper_" + helper
            for helper in XFSTESTS_HELPERS + XFSTESTS_VFS_HELPERS
        ]
    ] + helpers
    busybox = own("@bedrock//test/env:busybox")
    userland = own("@bedrock//test/env:xfstests_userland")
    scripts = own("@xfstests//:scripts")
    mkguest_rootfs = own("//test/qemu:mkguest_rootfs")
    debugfs = own("@bedrock//test/env:debugfs")
    mke2fs = own("@bedrock//test/env:mke2fs")
    mke2fs_conf = own("@bedrock//third_party/e2fsprogs:mke2fs.conf")
    native.genrule(
        name = name,
        testonly = 1,
        srcs = [busybox, userland, scripts] + programs + lists +
               wrappers.values(),
        outs = [name + ".ext4"],
        # The image is its contents plus --margin (guest_rootfs.h, ImageBytes),
        # so a larger build of the programs (a sanitizer's) makes a larger
        # image. The margin is the room for what the guest writes into it: its
        # init, or the test, copies in the file system's programs and, under a
        # sanitizer, the libraries of the initramfs, at most 170 MiB.
        cmd = "$(location %s)" % mkguest_rootfs +
              " --image xfstests --out $@ --margin 256M" +
              " --debugfs $(location %s)" % debugfs +
              " --mke2fs $(location %s)" % mke2fs +
              " --mke2fs-conf $(location %s)" % mke2fs_conf +
              " --busybox $(location %s)" % busybox +
              " --debian $(location %s)" % userland +
              " --xfstests" + _locations([scripts]) +
              " --helpers" + _locations(programs) +
              "".join([
                  " --wrapper %s=$(location %s)" % (program, label)
                  for program, label in wrappers.items()
              ]) +
              (" --list" + _locations(lists) if lists else ""),
        tools = [
            mkguest_rootfs,
            debugfs,
            mke2fs,
            mke2fs_conf,
            own("@bedrock//test/env:host_tools_root"),
        ],
        visibility = visibility,
    )
