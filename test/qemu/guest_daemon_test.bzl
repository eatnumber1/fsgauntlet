# SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
"""Analysis tests of guest_daemon: what the guest's dcfs is built with.

Nothing else notices if the plain build, and with it the daemon that the
initramfs takes, drops back to -O0, or gains -DNDEBUG (which would turn off the
asserts the guests check).
"""

load("@bazel_skylib//lib:unittest.bzl", "analysistest", "asserts")
load(":guest_daemon.bzl", "GuestDaemonInfo", "OPTIMIZE_FLAG")

def _optimized_impl(ctx):
    env = analysistest.begin(ctx)
    copts = analysistest.target_under_test(env)[GuestDaemonInfo].copts
    asserts.true(
        env,
        OPTIMIZE_FLAG in copts,
        "%s missing from %s" % (OPTIMIZE_FLAG, copts),
    )
    asserts.false(
        env,
        "-DNDEBUG" in copts,
        "-DNDEBUG on the guest daemon: %s" % copts,
    )
    return analysistest.end(env)

guest_daemon_optimized_test = analysistest.make(_optimized_impl)

def _untransitioned_impl(ctx):
    env = analysistest.begin(ctx)
    copts = analysistest.target_under_test(env)[GuestDaemonInfo].copts
    asserts.equals(
        env,
        list(ctx.fragments.cpp.copts),
        copts,
        "the daemon's flags are not the build's",
    )
    return analysistest.end(env)

# The daemon is the invocation's own build, in every configuration.
guest_daemon_untransitioned_test = analysistest.make(
    _untransitioned_impl,
    fragments = ["cpp"],
)
