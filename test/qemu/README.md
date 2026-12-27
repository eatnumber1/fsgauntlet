# The guest harness

Each test boots a Linux guest of its own, in QEMU or as User-Mode Linux, and runs a
GoogleTest binary or a third-party suite in it. [`examples/loopback`](../../examples/loopback)
is a small FUSE file system with all of the suites, to copy from.

The reference is still in dircachefs:
[test/qemu/README.md](https://github.com/eatnumber1/dircachefs/blob/main/test/qemu/README.md).
A comment here that names a section of README.md means that file. It moves here when
dircachefs changes over to this repository.
