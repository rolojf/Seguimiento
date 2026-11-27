---
description: "Run lamdera check in a throwaway clone because it auto-commits and can fail on production queries"
datetime: 2026-11-26T22:56:36.374-06:00 # CST
tags: [lamdera, evergreen, git, verification]
---

In Lamdera 0.19.3 `lamdera check` is not read-only: after compiling and running Evergreen and config checks it asks "Shall I run git add" and "Shall I run git commit". In a non-interactive shell those prompts take the default Yes even when stdin pipes `n`, so it created a "Preparing for v7" commit (14 files) inside a temporary clone without any real approval.

Safe recipe for verifying a worktree whose Lamdera server is already running on 127.0.0.1:8000/8001:

1. `git clone --shared --local --single-branch -b dev <worktree> /tmp/<check-dir>`
2. Reset origin to the GitHub remote and re-add the lamdera remote
3. `rsync` src/ into the clone, excluding src/Env.elm (it must never be committed)
4. Run `ELM_HOME="$PWD/node_modules/.cache/elm" lamdera check --force`

This avoids stopping the dev server with live data and avoided the production-query HTTP525 seen in the main worktree. A passing check still only proves compile, Evergreen coverage and config validity — it does not prove that migrated data survives.
