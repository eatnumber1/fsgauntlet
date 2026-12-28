# A module that depends on fsgauntlet

Tests a file system as another project does: a GoogleTest test that mounts it, and
the pynfs suite. Bazel treats a dependency differently from the root module, so what
works in fsgauntlet's own build can be refused here. The file system is fusewire's
`examples/loopback`, under a name of this module's own. `suites` builds the rest of
what such a project takes from the suites.

```bash
cd test/other_module
bazel test //...
```

`MODULE.bazel` repeats the `git_override`s of fsgauntlet's, as each such project has
to. `//tools:pins_test` of fsgauntlet checks that they are the same.
