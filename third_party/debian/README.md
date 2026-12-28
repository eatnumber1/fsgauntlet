# The Debian image of the cthon04 tests

`:rootfs_cthon04` is bedrock's Debian image with the three lock programs of
[cthon04](/third_party/cthon04/README.md) in `/usr/local/bin`. The guests of
`//test/qemu:cthon04_*` mount it and change their root to it.

## Pin

Nothing is pinned here. The packages (`@debian`), their versions and checksums
are those of `third_party/debian` in bedrock, so they are pinned by bedrock's
commit in `MODULE.bazel`, and the README there says how each is obtained. The
three programs are pinned with cthon04.

## Updating the pin

1. Move bedrock's commit in `MODULE.bazel`, or cthon04's as its README says.
2. When bedrock's snapshot of Debian changed, set `--source-date-epoch` in
   `BUILD.bazel` to the `epoch` in bedrock's `third_party/debian/BUILD.bazel`.
3. `bazel test //test/qemu/...`, which starts guests from the image.
