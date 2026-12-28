# SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
"""The kernels that the tests of loopback_suites (suites.bzl) do not run on."""

def loopback_not_on(package):
    """The rows of `not_on` in the guest_tables of the suites in `package`."""
    return {
        "%s:%s" % (package, test): {
            "6_12": "the file system needs FUSE over io_uring, which came " +
                    "with Linux 6.14",
        }
        for test in [
            "cthon04_test_local",
            "cthon04_test_nfs3",
            "cthon04_test_nfs4",
            "ltp_test",
            "pjdfstest_test",
            "sibylfs_test",
            "xfstests_test",
        ]
    }
