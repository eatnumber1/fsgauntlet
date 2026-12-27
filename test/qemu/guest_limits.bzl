# SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
"""The timeout class of every guest test, from measurement.

russ, 2026-12-19: guest tests get size-based limits instead of the hour;
shown seven days of measurements he chose "Limit class, sizes kept": each
test keeps its `size` (its tier) and Bazel's separate `timeout` class is set
per test from the measurement, twice its worst passing run. This supersedes
his 2026-12-11 "One generous limit".

GUEST_LIMITS maps the label of a test to (class, runs, median s, max s, date,
build): the uncached runs of the gate's logs in the seven days to the date, the
median and the longest of their durations over the builds, and the build that
gave the longest (plain, from the gate's logs; asan, ubsan, msan or coverage,
from one run of the build on the date, with the timeout lifted so that a slow
test shows its time). A GitHub runner can be slower than both, up to five times
(2026-12-23), so an entry whose limit is under twice the longest run of CI's
jobs takes that run, its date and its build. Bazel's `timeout` is not
configurable, so one class serves every build and is sized from the slowest. A
test that a build does not run (incompatible, or large or enormous for
coverage) is sized from the builds that ran it. The class is the smallest
whose limit, as the guest has it (pressure_probe --guest-limit, which
run-qemu.sh and uml_runner both use: Bazel's limit less the smaller of 60 s and
a quarter of it: short 45 s, moderate 240 s, long 840 s, eternal 3540 s), is at
least twice the longest run. The rows of 2026-12-26 take the uncached runs of
CI's jobs and of the developer's machine together. The latter were up to twelve
times as long, beside other builds, so a test that had not run there has one
class more than CI's runs ask for. UNMEASURED is the tests with no usable
measurement, which have the class eternal: no observation, fewer than five
uncached runs, an xfstests shard (cases landed after the measurement), or no
twofold headroom even at an hour. It is a list that only shrinks
(test/qemu/guest_limits_unmeasured.txt, which //tools:repo_shape_test keeps
equal to it): a test leaves it by getting an entry of GUEST_LIMITS.

A healthy test that times out is raised here with its new observation, never
retried. A test in neither is refused at load (guest_limit_refusal).
"""

load("//test/qemu:refusals.bzl", "guest_limit_refusal")

GUEST_LIMITS = {
    "@fusewire//fusewire:fuse_request_channel_test": ("short", 131, 3.6, 9.8, "2026-12-19", "plain"),
    "@fusewire//fusewire:fuse_request_test": ("short", 132, 3.95, 10.8, "2026-12-19", "plain"),
    "@fusewire//fusewire:session_loop_test": ("short", 102, 4.0, 14.1, "2026-12-19", "plain"),
    "//examples/loopback:cthon04_test_local": ("moderate", 173, 6.5, 27.4, "2026-12-26", "plain"),
    "//examples/loopback:cthon04_test_nfs3": ("moderate", 175, 31.9, 48.1, "2026-12-26", "plain"),
    "//examples/loopback:cthon04_test_nfs4": ("moderate", 174, 35.0, 48.8, "2026-12-26", "plain"),
    "//examples/loopback:loopback_test": ("short", 6, 5.95, 9.9, "2026-12-26", "plain"),
    "//examples/loopback:ltp_test": ("moderate", 5, 43.2, 93.9, "2026-12-26", "asan"),
    "//examples/loopback:pjdfstest_test": ("long", 10, 53, 128.6, "2026-12-26", "asan"),
    "//examples/loopback:pynfs_0_test_uml": ("moderate", 8, 16, 27.4, "2026-12-26", "plain"),
    "//examples/loopback:pynfs_1_test_uml": ("moderate", 8, 12.5, 21.5, "2026-12-26", "plain"),
    "//examples/loopback:pynfs_2_test_uml": ("moderate", 8, 15.5, 27.4, "2026-12-26", "plain"),
    "//examples/loopback:pynfs_3_test_uml": ("moderate", 8, 13, 22.5, "2026-12-26", "plain"),
    "//examples/loopback:sibylfs_test": ("moderate", 8, 17, 46, "2026-12-26", "asan"),
    "//examples/no_daemon:filesystem_test_btrfs": ("short", 5, 4.08, 6.1, "2026-12-27", "plain"),
    "//examples/no_daemon:filesystem_test_btrfs_6_12": ("short", 5, 3.57, 6.0, "2026-12-27", "plain"),
    "//examples/no_daemon:filesystem_test_btrfs_latest": ("short", 5, 3.78, 5.4, "2026-12-27", "plain"),
    "//examples/no_daemon:filesystem_test_ext4": ("short", 5, 3.75, 5.7, "2026-12-27", "plain"),
    "//examples/no_daemon:filesystem_test_ext4_6_12": ("short", 5, 3.82, 5.9, "2026-12-27", "plain"),
    "//examples/no_daemon:filesystem_test_ext4_latest": ("short", 5, 3.5, 5.8, "2026-12-27", "plain"),
    "//examples/no_daemon:filesystem_test_xfs": ("short", 5, 3.77, 10.5, "2026-12-27", "plain"),
    "//examples/no_daemon:filesystem_test_xfs_6_12": ("short", 5, 3.46, 5.2, "2026-12-27", "plain"),
    "//examples/no_daemon:filesystem_test_xfs_latest": ("short", 5, 3.87, 5.6, "2026-12-27", "plain"),
    "//test/qemu:cost_line_test": ("short", 90, 4.0, 11.2, "2026-12-19", "plain"),
    "//test/qemu:cpus_test": ("short", 99, 4.0, 10.7, "2026-12-19", "plain"),
    "//test/qemu:cthon04_failure_test": ("moderate", 124, 16.7, 55.9, "2026-12-19", "plain"),
    "//test/qemu:deadlock_hang_test": ("short", 20, 11.8, 16.6, "2026-12-20", "asan"),
    "//test/qemu:deadlock_hang_test_uml": ("short", 5, 11.4, 11.6, "2026-12-20", "plain"),
    "//test/qemu:deadlock_state_test": ("short", 20, 6.1, 11.7, "2026-12-20", "asan"),
    "//test/qemu:deadlock_state_test_uml": ("short", 5, 2.4, 4.4, "2026-12-20", "plain"),
    "//test/qemu:dirty_pin_test_uml": ("short", 16, 1.6, 3.4, "2026-12-19", "coverage"),
    "//test/qemu:drop_caches_reads_device_test": ("short", 3, 4.0, 4.6, "2026-12-22", "plain"),
    "//test/qemu:drop_caches_reads_device_test_uml": ("short", 3, 1.9, 2.0, "2026-12-22", "plain"),
    "//test/qemu:disk_counters_test": ("short", 102, 4.2, 12.3, "2026-12-19", "plain"),
    "//test/qemu:disk_counters_test_uml": ("short", 117, 1.4, 6.7, "2026-12-19", "plain"),
    "//test/qemu:environment_probe_test": ("short", 75, 4.1, 11.5, "2026-12-19", "plain"),
    "//test/qemu:environment_test": ("short", 78, 4.7, 13.9, "2026-12-19", "plain"),
    "//test/qemu:flight_channel_check_test": ("short", 100, 7.2, 21.2, "2026-12-19", "plain"),
    "//test/qemu:flight_channel_kill_test": ("short", 98, 3.55, 11.2, "2026-12-19", "plain"),
    "//test/qemu:flight_channel_test": ("short", 99, 4.2, 9.6, "2026-12-19", "plain"),
    "//test/qemu:flight_check_binaries_test": ("short", 100, 5.2, 14.2, "2026-12-19", "plain"),
    "//test/qemu:flight_pages_test": ("short", 99, 3.4, 9.2, "2026-12-19", "plain"),
    "//test/qemu:flight_probe_test": ("short", 99, 3.9, 10.4, "2026-12-19", "plain"),
    "//test/qemu:flight_reader_test": ("short", 99, 3.7, 8.7, "2026-12-19", "plain"),
    "//test/qemu:flight_recorder_failed_test": ("short", 99, 3.8, 19.3, "2026-12-19", "plain"),
    "//test/qemu:flight_recorder_kill_test": ("short", 98, 4.3, 14.3, "2026-12-19", "plain"),
    "//test/qemu:flight_recorder_test": ("short", 98, 3.2, 7.6, "2026-12-19", "plain"),
    "//test/qemu:perf_switch_events_test_uml": ("short", 1, 1.0, 1.0, "2026-12-27", "plain"),
    "//test/qemu:quiet_disks_test": ("short", 10, 4.3, 6.9, "2026-12-22", "plain"),
    "//test/qemu:kernel_oops_guest_test": ("short", 97, 4.7, 15.9, "2026-12-19", "plain"),
    "//test/qemu:mem_sampler_test": ("short", 96, 4.55, 12, "2026-12-19", "plain"),
    "//test/qemu:nfs_server_test": ("short", 99, 3.8, 13.1, "2026-12-19", "plain"),
    "//test/qemu:pressure_probe_test": ("long", 108, 4.9, 282.1, "2026-12-25", "plain"),
    "//test/qemu:pynfs_0_test_uml": ("moderate", 35, 36.5, 44.6, "2026-12-19", "plain"),
    # Two boots under one limit, like pynfs_2_test_uml, which a slow host
    # killed at the short limit (boot 1 at 21.5 s against 7-10 s usually):
    # the same host kills this one, so it moves with it (2026-12-21).
    "//test/qemu:pynfs_1_test_uml": ("long", 15, 15, 134.6, "2026-12-26", "plain"),
    "//test/qemu:pynfs_2_test_uml": ("moderate", 36, 18.4, 45.0, "2026-12-21", "plain"),
    "//test/qemu:pynfs_3_test_uml": ("moderate", 34, 18.5, 23.1, "2026-12-19", "coverage"),
    "//test/qemu:quiet_kernel_test": ("moderate", 165, 16.6, 44.6, "2026-12-19", "plain"),
    "//test/qemu:run_qemu_verdict_cc_test": ("long", 91, 31.8, 187.3, "2026-12-25", "plain"),
    "//test/qemu:scsi_disks_test": ("short", 99, 4.3, 13.7, "2026-12-19", "plain"),
    "//test/qemu:shard_test": ("short", 86, 4.2, 18.5, "2026-12-19", "plain"),
    "//test/qemu:sibylfs_selftest_test": ("short", 165, 5.3, 17, "2026-12-19", "plain"),
    "//test/qemu:testutil_seedfile_test": ("short", 1, 6.0, 6.0, "2026-12-24", "plain"),
    "//test/qemu:testutil_seedfile_test_latest": ("short", 1, 6.0, 6.0, "2026-12-24", "plain"),
    "//test/qemu:sysrq_hang_test": ("moderate", 22, 60.3, 61, "2026-12-19", "plain"),
    "//test/qemu:test_filter_test": ("short", 31, 4.2, 10.8, "2026-12-19", "plain"),
    "//test/qemu:test_filter_test_uml": ("short", 39, 1.2, 1.9, "2026-12-19", "plain"),
    "//test/qemu:time_travel_cross_disk_ruled_test_uml": ("short", 40, 1.6, 4.3, "2026-12-19", "plain"),
    "//test/qemu:time_travel_cross_disk_unruled_test_uml": ("short", 40, 1.2, 3.1, "2026-12-19", "coverage"),
    "//test/qemu:time_travel_cut_test_uml": ("short", 35, 2.3, 5.3, "2026-12-19", "coverage"),
    "//test/qemu:time_travel_determinism_test_uml": ("short", 42, 2.6, 7.5, "2026-12-19", "plain"),
    "//test/qemu:time_travel_disk_clock_test_uml": ("short", 43, 1.4, 3.1, "2026-12-19", "coverage"),
    "//test/qemu:time_travel_disks_test_uml": ("short", 42, 0.8, 2.7, "2026-12-19", "plain"),
    "//test/qemu:time_travel_image_test_uml": ("short", 42, 1.4, 3.2, "2026-12-19", "coverage"),
    "//test/qemu:time_travel_iowait_test_uml": ("moderate", 120, 7.5, 31.7, "2026-12-23", "plain"),
    "//test/qemu:time_travel_memory_test_uml": ("short", 25, 4.1, 8.9, "2026-12-19", "coverage"),
    "//test/qemu:time_travel_mounted_btrfs_test_uml": ("moderate", 14, 2.4, 26.3, "2026-12-26", "plain"),
    "//test/qemu:time_travel_mounted_xfs_test_uml": ("short", 42, 2.6, 12.2, "2026-12-19", "plain"),
    "//test/qemu:time_travel_random_test_uml": ("short", 42, 2.7, 10.6, "2026-12-19", "plain"),
    "//test/qemu:time_travel_schedule_read_first_test_uml": ("short", 41, 1.2, 3.1, "2026-12-19", "coverage"),
    "//test/qemu:time_travel_schedule_write_first_test_uml": ("short", 41, 1.2, 5.5, "2026-12-19", "coverage"),
    "//test/qemu:time_travel_unseeded_random_test_uml": ("short", 42, 2.7, 12.3, "2026-12-19", "plain"),
    "//test/qemu:waitexit_test": ("short", 92, 4.5, 10.9, "2026-12-19", "plain"),
    "//test/qemu:xfs_features_test": ("short", 45, 5.7, 11.3, "2026-12-19", "plain"),
    "//third_party/pynfs:pynfs_file_test": ("short", 101, 3.8, 9.5, "2026-12-19", "plain"),
    "//third_party/pynfs:pynfs_runner_cleanup_test": ("short", 103, 4.4, 13.6, "2026-12-19", "plain"),
    "//test/qemu:kernel_facts_btrfs_drop_caches_test": ("short", 5, 4, 7.9, "2026-12-21", "plain"),
    "//test/qemu:kernel_facts_btrfs_drop_caches_test_6_12": ("short", 5, 5, 8.5, "2026-12-21", "plain"),
    "//test/qemu:kernel_facts_btrfs_drop_caches_test_latest": ("short", 5, 4, 4.9, "2026-12-21", "plain"),
    "//test/qemu:rootfs_program_test": ("short", 5, 4.0, 6.0, "2026-12-26", "plain"),
    "//test/qemu:rootfs_program_test_uml": ("short", 5, 1.0, 2.0, "2026-12-26", "plain"),
    # Fourteen mounts, half of them dcfs's: on a slow host, where the boot took
    # 34 s, btrfs's was killed at the short limit as it ended (2026-12-24).
    "//test/qemu:kernel_facts_failslab_test": ("short", 5, 5, 5.3, "2026-12-21", "plain"),
    "//test/qemu:kernel_facts_guest_clocks_test": ("short", 1, 5, 5, "2026-12-24", "plain"),
    "//test/qemu:kernel_facts_guest_clocks_test_6_12": ("short", 1, 5, 5, "2026-12-24", "plain"),
    "//test/qemu:kernel_facts_guest_clocks_test_latest": ("short", 1, 5, 5, "2026-12-24", "plain"),
    "//test/qemu:kernel_facts_reclaim_test": ("short", 24, 3.15, 11.9, "2026-12-26", "msan"),
    "//test/qemu:kernel_facts_reclaim_test_6_12": ("short", 8, 1.65, 5.2, "2026-12-26", "asan"),
    "//test/qemu:kernel_facts_reclaim_test_latest": ("short", 8, 1.15, 4, "2026-12-26", "plain"),
    "//test/qemu:noisy_kernel_test": ("moderate", 11, 1.6, 2.3, "2026-12-26", "asan"),
    "//test/qemu:sysrq_count_test_uml": ("moderate", 14, 60.1, 62.3, "2026-12-26", "coverage"),
    "//test/qemu:sysrq_hang_ext_test_uml": ("moderate", 14, 60.05, 61.7, "2026-12-26", "coverage"),
    "//test/qemu:sysrq_hang_test_uml": ("moderate", 11, 60, 60.2, "2026-12-26", "plain"),
    "//test/qemu:sysrq_spin_test": ("moderate", 35, 60.2, 61.1, "2026-12-26", "msan"),
    "//test/qemu:sysrq_spin_test_uml": ("moderate", 9, 60, 60.6, "2026-12-26", "plain"),
    "//test/qemu:tt_bound_test_uml": ("eternal", 14, 154, 656.9, "2026-12-26", "plain"),
    "//test/qemu:guest_test": ("moderate", 147, 6.0, 30.4, "2026-12-19", "plain"),
    "//tools/base:nfs_stock_trace_test": ("short", 92, 4.65, 10.8, "2026-12-19", "plain"),
    "//tools/base:stress_phase_test": ("moderate", 90, 3.9, 24.9, "2026-12-19", "plain"),
    "//examples/loopback:xfstests_test": ("eternal", 16, 568, 1143, "2026-12-26", "plain"),
    "//test/qemu:xfstests_image_test": ("short", 1, 11.6, 11.6, "2026-12-26", "plain"),
}

# shrink-only list: see test/qemu/guest_limits_unmeasured.txt
UNMEASURED = [
    "//test/qemu:expected_skips_fixture_cc_test",
    "//test/qemu:expected_skips_fixture_cc_test_uml",
    "//test/qemu:memory_selection_test_unit_fixture_test",
]

def guest_class(label, limits = GUEST_LIMITS):
    """The timeout class of a test that has one: its row's, or "eternal".

    Args:
        label: the test's label, "//package:name".
        limits: the measured table (GUEST_LIMITS; a unit test passes its own).

    Returns:
        "short", "moderate", "long" or "eternal".
    """
    return limits[label][0] if label in limits else "eternal"

def guest_timeout(name, base = None, limits = None):
    """The timeout class of the test `name` of the package being loaded.

    Args:
        name: the test's name.
        base: the test that `name` is a kernel variant of
            (kernel_variants.bzl): a variant with no row of its own has its
            base's class, as the same test on another kernel; a variant with
            one (measured on its kernel) has its own.
        limits: the measured table of another repository's file system
            (guest_filesystem's `limits`), or None for this one's tables.

    Returns:
        The class; fails with the refusal for a test in neither table.
    """
    measured = GUEST_LIMITS if limits == None else limits
    unmeasured = UNMEASURED if limits == None else []
    label = "//%s:%s" % (native.package_name(), name)
    if base and label not in measured and label not in unmeasured:
        label = "//%s:%s" % (native.package_name(), base)
    refusal = guest_limit_refusal(label, measured, unmeasured)
    if refusal:
        fail(refusal)
    return guest_class(label, measured)
