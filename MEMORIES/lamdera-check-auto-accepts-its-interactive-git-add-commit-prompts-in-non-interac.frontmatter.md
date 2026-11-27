---
description: "lamdera check auto-accepts its interactive git add/commit prompts in non-interactive shells, so run it in a throwaway clone with a no-write git wrapper or under a PTY"
datetime: 2026-11-26T23:06:55.569-06:00 # CST
tags: [lamdera, git, verification, evergreen]
---

`lamdera check --force` ends with prompts like `Shall I run git add for you? [Y/n]` and the same for `git commit`. When stdin is not a TTY these take the default Yes, so piping `n` does not stop them and the command can create a `Preparing for v7` commit in whatever repository it runs in.

Safe recipe:

1. Work in a disposable clone/copy (`git clone --shared --local --single-branch` of the dev branch, or `git init` + `git archive`, then rsync `src` in and exclude `src/Env.elm`), never in the real worktree.
2. Either drive the check through a PTY so the prompt reads the answer, e.g. `script -qec '<cmd>' /dev/null` (expect/pexpect may not be installed), or put a wrapper named `git` first on PATH that exits non-zero for `add`, `commit` and `push`.
3. Expect the stages `Compiling...`, the Evergreen migration list (FrontendModel, BackendModel, FrontendMsg, ToBackend, BackendMsg, ToFrontend), `Config items okay`, `It appears you're all set to deploy v7 of '<app>'.`, a warning that core Browser/Date/Time/Url types are outside Evergreen coverage, and finally `Checking lamdera version...`. A failure at that final step is a production-query/network issue (e.g. HTTP525), not a compile problem.
