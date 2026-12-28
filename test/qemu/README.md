# The guest tests of a file system

A test boots a Linux guest of its own, in QEMU or as User-Mode Linux, with the
daemon of the file system in it, and runs a GoogleTest binary or a third-party
suite there. [`examples/loopback`](../../examples/loopback) runs all of the
suites on the small file system of fusewire's example, to copy from.

The rules of the guests are bedrock's
([test/qemu](https://github.com/eatnumber1/bedrock/tree/main/test/qemu)). The
reference is still in dircachefs:
[test/qemu/README.md](https://github.com/eatnumber1/dircachefs/blob/main/test/qemu/README.md).
A comment here that names a section of README.md means that file.
