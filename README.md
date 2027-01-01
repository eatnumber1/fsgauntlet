# fsgauntlet

Runs the tests of a file system in QEMU guests, from Bazel: your own GoogleTest
tests, and the xfstests, pjdfstest, SibylFS, LTP, Connectathon and pynfs suites.

[`examples/loopback`](examples/loopback) shows how: all of the suites on a small
FUSE file system, the example of
[fusewire](https://github.com/eatnumber1/fusewire). A guest is a QEMU machine or
User-Mode Linux, with Linux 6.12, 6.18 or 7.3, and ext4, XFS and btrfs disks.

The guests themselves come from
[bedrock](https://github.com/eatnumber1/bedrock), which runs any program in one:
the kernels, QEMU, the Debian packages and the test rules are there. This
repository adds what tests a file system:

| | |
|---|---|
| [`test/qemu/guest_filesystem.bzl`](test/qemu/guest_filesystem.bzl) | describes a file system to the tests: the name and the builds of its daemon |
| [`test/qemu/qemu_cc_test.bzl`](test/qemu/qemu_cc_test.bzl) | bedrock's `qemu_cc_test`, which puts that daemon in the guest too |
| [`test/qemu/guest/daemon_mount.h`](test/qemu/guest/daemon_mount.h) | starts, stops and crashes a daemon in a test |
| `test/qemu/guest`, `third_party` | the suites |

[`test/other_module`](test/other_module) is a project that uses it. Such a
project writes the `git_override`s of `MODULE.bazel` too: Bazel reads only those
of the root module.

It is being split off from
[dircachefs](https://github.com/eatnumber1/dircachefs), and the files still have
the namespace `dcfs`.

## Building

`bazel test //...` runs everything on Linux 6.18, but for
`//examples/loopback:xfstests_test`, which takes 17 minutes. Name that test, and
those on the other kernels (their names end in `_6_12` or `_latest`), to run
them. `--config=sanitize` tests with the address and undefined-behaviour
sanitizers.

CI runs both on each change, and with them `//test/qemu:other_kernels` and
`//third_party/pynfs:other_kernels`, which test the harness and the runners of
the suites on the other kernels. Every night it runs all the tests that have to
be named. It uses [BuildBuddy](https://www.buildbuddy.io), as `--config=remote`
does (`buildbuddy.bazelrc`; the key goes into your own `~/.bazelrc`).

Who can push here needs no key: the workflow `.github/workflows/run.yml` runs
one Bazel command on a pushed branch. Bazel is then on a runner of GitHub's, and
the builds and tests are on BuildBuddy.

```bash
gh workflow run run.yml --ref BRANCH -f command='test //...'
gh run list --workflow=run.yml --branch=BRANCH
```

With `-f commands='["test //a", "test //b"]'` instead, each command has a job of
its own, and four of them run at once.

## The rules

`AGENTS.md` has the rules of this project. It is generated: a shared rule is
changed in
[bedrock](https://github.com/eatnumber1/bedrock/blob/main/groundrules/README.md),
and what is fsgauntlet's own in `docs/rules/_agents.md`. To take newer rules,
and the checks that come with them, move the pin of bedrock in `MODULE.bazel`.
After either change:

```sh
bazel build //docs/rules:agents
install -m 644 bazel-bin/docs/rules/agents.md AGENTS.md
```

`//docs/rules:agents_current_test` fails until that is done.

[Programs](https://github.com/eatnumber1/bedrock/blob/main/groundrules/README.md#the-checks-of-the-files)
check some of the rules. Each build runs them on its C and C++, and CI runs them
on every file. To do that here:

```sh
bazel run @bedrock//checks:tree_checks
```

`source_checks.txt` lists what was there before a check came. It only shrinks.

CI also reads the commits of a pull request, with the
[Weakens check](https://github.com/eatnumber1/bedrock/blob/main/groundrules/README.md#the-weakens-check)
(`weakens.conf` says what are tests here) and the
[checks of messages and lists](https://github.com/eatnumber1/bedrock/blob/main/groundrules/README.md#the-other-checks-of-a-range).

## Submitting a change

Changes reach `main` through [Mergify](https://docs.mergify.com/merge-queue/)'s
merge queue (`.mergify.yml`). When a pull request is reviewed and its checks
`//:presubmit` and `//:own_mistakes` pass, ask Mergify's API to queue it
(below). The queue tests it on top of `main` and of the pull requests ahead of
it, and submits its commits by a rebase: each keeps its message, but its id
changes. So it holds only its own commits, each fit for `main`.

[BuildBuddy](https://www.buildbuddy.io/docs/workflows-config) makes the check
`//:presubmit` (`buildbuddy.yaml`) on a saved machine, whose Bazel has read the
tree already; `main`'s run once a day keeps the machine fresh. A step that fails
lets the next ones run, and the last step lists those that failed. A pull
request from a fork gets no key and fails at once.

One step runs `bazel coverage //test/qemu/... //third_party/pynfs/... //examples/loopback:cthon04_test_local`.
The local lock test exercises the shared Connectathon teardown. The report
measures how many lines and branches of the first two directories run on
the host and in guests. It fails below `test/qemu/coverage_floor.txt`, and for a
change that lowers that floor. When the tests run more, raise it.

CI also fails for each line or branch of these directories that a commit adds or
changes and no test runs ([the rule](https://github.com/eatnumber1/bedrock/blob/main/docs/rules/style/never-lower-coverage.md)).
It passes over the files that the floor names as unmeasured. For a line that no
test can run, add a row to `test/qemu/coverage_exempt_lines.md`.

[`instruction_counts_test`](test/qemu/instruction_counts_test.cc) holds which
system calls, how many allocations of memory, and how many instructions, it
takes to lay out the root file systems of the guests, to
[numbers in a file](test/qemu/instruction_counts.txt)
([how it works](https://github.com/eatnumber1/bedrock#instructions-of-each-operation)).
Its failure has the command that corrects the file. For a number that rises, the
commit needs a line `Grows: test/qemu/instruction_counts.txt REASON`.

```bash
curl -sS -w '%{http_code}\n' -X POST \
    https://api.mergify.com/v1/repos/eatnumber1/fsgauntlet/merge-queue/pull/NUMBER/queue
```

202 says that the request is recorded. A pull request that is reviewed before
its checks have passed waits for that. In a cloud thread the environment adds
the key, and no thread sees it; russ's machine has none yet, and russ can
comment `@mergifyio queue` instead. The same call brings a pull request back
that left the queue for a failure that is not its own.

- A push [cancels the request, or takes the pull request out of the
  queue](https://docs.mergify.com/commands/queue/). Ask again once the new
  commits are reviewed. Dequeue a pull request before you close it (`POST` to
  `.../pull/NUMBER/dequeue`): GitHub reports no push to it while it is closed.
- A change of the base alone does not start `//:own_mistakes`. If a pull request
  is based on another one, change its base to `main` first and push then. If it
  is pushed already, close it and reopen it.
- CI fails if that rebase would give other files than the branch has, as when a
  merge commit resolved a conflict. Rebase the branch on `main` then.
- The queue takes no pull request from a fork, because its tests could read the
  repository's BuildBuddy key. Push its commits to a branch here, once you have
  read them.

## Licence

[PolyForm Noncommercial 1.0.0](LICENSE). A commercial use needs a licence of its
own; the file says whom to ask.
