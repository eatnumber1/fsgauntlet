# SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
"""Tests of guest_filesystem.bzl: what it chooses and what it refuses."""

load("@bazel_skylib//lib:unittest.bzl", "asserts", "unittest")
load(
    "//test/qemu:guest_filesystem.bzl",
    "NO_DAEMON",
    "fs_build",
    "fs_image",
    "guest_filesystem",
)
load(
    "//test/qemu:refusals.bzl",
    "fs_build_refusal",
    "fs_daemon_refusal",
    "guest_filesystem_refusal",
)

_EVERY_BUILD = guest_filesystem(
    name = "every",
    daemons = {"plain": "//every:daemon", "checked": "//every:checked"},
    images = {
        "plain": "//every:initramfs",
        "checked": "//every:initramfs_checked",
        "sanitized": "//every:initramfs_sanitized",
    },
)

_PLAIN_ONLY = guest_filesystem(
    name = "other",
    daemons = {"plain": "//other:daemon"},
    images = {"plain": "//other:initramfs"},
)

def _build_impl(ctx):
    env = unittest.begin(ctx)
    for size, build in {
        "small": "checked",
        "medium": "checked",
        "large": "plain",
        "enormous": "plain",
    }.items():
        asserts.equals(env, build, fs_build(_EVERY_BUILD, size))
        asserts.equals(env, "plain", fs_build(_PLAIN_ONLY, size))
    return unittest.end(env)

def _image_impl(ctx):
    env = unittest.begin(ctx)
    asserts.equals(env, "//every:initramfs", fs_image(_EVERY_BUILD, "plain"))
    asserts.equals(env, "//every:initramfs_checked", fs_image(_EVERY_BUILD, "checked"))
    asserts.equals(env, "//test/qemu:initramfs_no_dcfs", fs_image(_EVERY_BUILD, "none"))
    asserts.equals(env, "//every:initramfs_sanitized", fs_image(_EVERY_BUILD, "sanitized"))
    asserts.equals(env, "//other:initramfs", fs_image(_PLAIN_ONLY, "plain"))
    asserts.equals(env, "//test/qemu:initramfs_no_dcfs", fs_image(_PLAIN_ONLY, "none"))
    asserts.equals(env, "//test/qemu:initramfs_no_dcfs", fs_image(NO_DAEMON, "none"))
    return unittest.end(env)

def _build_refusal_impl(ctx):
    env = unittest.begin(ctx)
    asserts.equals(
        env,
        "the file system other has no checked image, only plain; fix: name " +
        "a build it has, or give it that image in images; see " +
        "test/qemu/guest_filesystem.bzl, \"guest_filesystem: images\"",
        fs_build_refusal("other", "checked", _PLAIN_ONLY.images),
    )
    asserts.equals(
        env,
        None,
        fs_build_refusal("other", "plain", _PLAIN_ONLY.images),
    )
    asserts.true(
        env,
        "has no plain image, only none;" in
        fs_build_refusal("other", "plain", {}),
    )
    return unittest.end(env)

def _daemon_refusal_impl(ctx):
    env = unittest.begin(ctx)
    asserts.equals(
        env,
        "the file system none has no daemon; fix: give the test the `fs` " +
        "whose daemon it starts, or take `dcfs` out (of a qemu_test, set " +
        "`no_dcfs`); see test/qemu/guest_filesystem.bzl, " +
        "\"guest_filesystem: daemons\"",
        fs_daemon_refusal(NO_DAEMON.name, NO_DAEMON.daemons),
    )
    asserts.equals(
        env,
        None,
        fs_daemon_refusal(_PLAIN_ONLY.name, _PLAIN_ONLY.daemons),
    )
    return unittest.end(env)

def _description_refusal_impl(ctx):
    env = unittest.begin(ctx)
    asserts.equals(
        env,
        "guest_filesystem(): name \"a/b\" is not a file name; fix: give the " +
        "daemon's file name in the guest, with no slash; see " +
        "test/qemu/guest_filesystem.bzl, \"guest_filesystem: name\"",
        guest_filesystem_refusal("a/b", {"plain": "//a:b"}, {"plain": ":i"}),
    )
    asserts.true(
        env,
        "name \"\" is not" in guest_filesystem_refusal("", {}, {}),
    )
    asserts.equals(
        env,
        "guest_filesystem(other): daemons has no \"plain\"; fix: give the " +
        "build that ships as daemons[\"plain\"]; see " +
        "test/qemu/guest_filesystem.bzl, \"guest_filesystem: daemons\"",
        guest_filesystem_refusal("other", {"checked": "//a:b"}, {}),
    )
    asserts.equals(
        env,
        "guest_filesystem(other): images has no \"checked\"; fix: give every " +
        "build of daemons an image, or drop the daemon; see " +
        "test/qemu/guest_filesystem.bzl, \"guest_filesystem: images\"",
        guest_filesystem_refusal(
            "other",
            {"plain": "//a:b", "checked": "//a:c"},
            {"plain": ":i"},
        ),
    )
    asserts.equals(
        env,
        None,
        guest_filesystem_refusal("other", {"plain": "//a:b"}, {"plain": ":i"}),
    )
    asserts.equals(
        env,
        None,
        guest_filesystem_refusal("other", {"plain": "//a:b"}, {}),
    )
    asserts.equals(env, None, guest_filesystem_refusal("other", {}, {}))
    return unittest.end(env)

_build_test = unittest.make(_build_impl)
_image_test = unittest.make(_image_impl)
_build_refusal_test = unittest.make(_build_refusal_impl)
_daemon_refusal_test = unittest.make(_daemon_refusal_impl)
_description_refusal_test = unittest.make(_description_refusal_impl)

_TESTS = {
    "build": _build_test,
    "image": _image_test,
    "build_refusal": _build_refusal_test,
    "daemon_refusal": _daemon_refusal_test,
    "description_refusal": _description_refusal_test,
}

def guest_filesystem_test_suite(name):
    """Declares one small test per rule and a test_suite `name` of them."""
    names = []
    for test, test_rule in _TESTS.items():
        test_name = name + "_" + test
        test_rule(name = test_name, size = "small", timeout = "short")
        names.append(test_name)
    native.test_suite(name = name, tests = names)
