---
description: "Run lamdera check only in a disposable clone because it auto-commits in non-interactive shells"
datetime: 2026-11-26T22:57:38.358-06:00 # CST
tags: [lamdera, cli, evergreen, git]
---

`lamdera check` asks "Shall I run git add" and "Shall I run git commit" but both prompts default to Yes when stdin is not a TTY; piping `n`/`n` did not prevent it. In this project that produced commit `1520983` "Preparing for v7" (14 files, 1801 insertions: `src/Evergreen/Migrate/V7.elm` plus the 13 `src/Evergreen/V7` modules) inside the temp copy.

Consequence: never run `lamdera check` in the real worktree when you do not intend to commit Evergreen artifacts. Clone the branch into /tmp (`git clone --shared --local --single-branch`, rsync `src` in without `src/Env.elm`, re-add the `lamdera` remote) and run it there, then treat the result as compile/Evergreen/config evidence only, not as data-preservation proof.
