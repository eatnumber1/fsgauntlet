# fsgauntlet

Runs the tests of a file system in QEMU guests, from Bazel: your own GoogleTest
tests, and the pjdfstest, SibylFS, LTP, Connectathon and pynfs suites.

It is being split off from [dircachefs](https://github.com/eatnumber1/dircachefs),
and the code is not here yet. Until it is, the harness is dircachefs's
[test/qemu](https://github.com/eatnumber1/dircachefs/tree/main/test/qemu).

## Submitting a change

Changes reach `main` through [Mergify](https://docs.mergify.com/merge-queue/)'s
merge queue (`.mergify.yml`). When a pull request is reviewed and its check
`test` passes, put the label `submit` on it. The queue tests it on top of
`main` and of the pull requests ahead of it, and submits its commits by a rebase:
each keeps its message, but its id changes. So it holds only its own commits,
each fit for `main`.

- A push takes the label off (`.github/workflows/submit-label.yml`). Set it again
  once the new commits are reviewed and that run has ended. If the run failed, run
  it again first: until it passes, the queue doesn't take the pull request.
- CI fails if that rebase would give other files than the branch has, as when a
  merge commit resolved a conflict. Rebase the branch on `main` then.
- The queue takes no pull request from a fork, because its tests could read the
  repository's BuildBuddy key. Push its commits to a branch here, once you have
  read them.

## Licence

[PolyForm Noncommercial 1.0.0](LICENSE). A commercial use needs a licence of its
own; the file says whom to ask.
