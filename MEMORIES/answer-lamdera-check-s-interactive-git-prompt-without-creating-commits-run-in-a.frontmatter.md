---
description: "Answer lamdera check's interactive git prompt without creating commits: run in a throwaway clone, use a PTY via script and a git wrapper that rejects writes"
datetime: 2026-11-26T23:26:17.935-06:00 # CST
tags: [lamdera, verification, git, cli]
---

`lamdera check --force` ends with an interactive prompt ('Shall I run git add for you? [Y/n]'). With no TTY it defaults to Yes and creates a 'Preparing for vN' commit in whatever repository it runs in, so never run it in the real worktree; use a disposable clone of the branch (git clone --shared --local --single-branch, or git init plus git archive, with src rsynced in). If the run needs a real terminal, wrap the command in a pseudo-TTY such as `script -qec '<cmd>' /dev/null` and put a `git` wrapper earlier on PATH that rejects add/commit/push, then answer n at the prompt ('Okay, I did not add it.'); this leaves the copy clean for diffing and prevents unintended commits.
