---
description: "lamdera check creates git commits from its interactive prompts when run non-interactively"
datetime: 2026-11-27T00:28:11.137-06:00 # CST
tags: [lamdera, git, verification, evergreen]
---

`lamdera check --force` asks prompts such as `Shall I run git add for you? [Y/n]`, and in a non-interactive shell the defaults answer Yes, so a verification run can create a commit in whatever repo it executes in (an observed run produced `Preparing for v7`, 14 files, 1801 insertions).

Mitigations that worked:

- Run it only inside a throwaway copy (`git clone --shared --local --single-branch`, or `git init` plus `git archive`) with the working tree copied in and `src/Env.elm` excluded.
- Put a PATH wrapper named `git` in front that exits nonzero with a message for `add`/`commit`/`push`.
- Or drive it through a PTY (`script -qec ...`) and answer `n` to the staging prompt.

Verify afterwards with `git log` in the copy that no commit was created, and never run it in the worktree that holds real data.
