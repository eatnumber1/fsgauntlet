# SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
"""Tests of guest_filesystem.bzl: what it chooses and what it refuses."""

load("@bazel_skylib//lib:unittest.bzl", "asserts", "unittest")
load(
    "//test/qemu:guest_filesystem.bzl",
    "NO_DAEMON",
    "fs_build",
    "fs_daemon_refusal",
    "guest_filesystem",
    "guest_filesystem_refusal",
)

_EVERY_BUILD = guest_filesystem(
    name = "every",
    daemons = {"plain": "//every:daemon", "checked": "//every:checked"},
)

_PLAIN_ONLY = guest_filesystem(
    name = "other",
    daemons = {"plain": "//other:daemon"},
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

def _daemon_refusal_impl(ctx):
    env = unittest.begin(ctx)
    asserts.equals(
        env,
        "the file system none has no daemon; fix: give the test the `fs` " +
        "whose daemon it starts, or take `dcfs` out; see test/qemu/guest_filesystem.bzl, " +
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
        guest_filesystem_refusal("a/b", {"plain": "//a:b"}),
    )
    asserts.true(
        env,
        "name \"\" is not" in guest_filesystem_refusal("", {}),
    )
    asserts.equals(
        env,
        "guest_filesystem(other): daemons has no \"plain\"; fix: give the " +
        "build that ships as daemons[\"plain\"]; see " +
        "test/qemu/guest_filesystem.bzl, \"guest_filesystem: daemons\"",
        guest_filesystem_refusal("other", {"checked": "//a:b"}),
    )
    asserts.equals(
        env,
        None,
        guest_filesystem_refusal("other", {"plain": "//a:b"}),
    )
    asserts.equals(env, None, guest_filesystem_refusal("other", {}))
    return unittest.end(env)

_build_test = unittest.make(_build_impl)
_daemon_refusal_test = unittest.make(_daemon_refusal_impl)
_description_refusal_test = unittest.make(_description_refusal_impl)

_TESTS = {
    "build": _build_test,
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
