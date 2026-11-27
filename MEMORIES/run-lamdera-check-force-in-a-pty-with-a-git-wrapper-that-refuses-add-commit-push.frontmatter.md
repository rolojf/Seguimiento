---
description: "Run lamdera check --force in a PTY with a git wrapper that refuses add/commit/push, because its prompts default to Yes and auto-commit the migration files"
datetime: 2026-11-26T23:07:54.067-06:00 # CST
tags: [lamdera, evergreen, verification, git-safety, cli]
---

`lamdera check --force` finishes by asking "Shall I run git add for you? [Y/n]" and "Shall I run git commit for you?". In a non-interactive shell (or when answers are piped) the defaults win, so it silently creates a commit such as "Preparing for v7" containing the Evergreen migration modules even if the prompt was answered with n.

What worked instead, inside a throwaway copy of the repo:

1. Put a fake `git` early on PATH (e.g. a `no-git-write/git` wrapper) that rejects `add`, `commit` and `push` with a message like "Git write disabled for verification" and otherwise delegates to the real git. That makes an accidental write impossible.
2. Give the tool a real terminal so prompts can be answered: run it through a PTY, e.g. `script -qec "lamdera check --force" /dev/null` and drive the prompt with python/expect, or answer `n` at the add prompt ("Okay, I did not add it.").

With that harness the run still passes the compile, Evergreen and config stages, lists the model/msg migrations, and reaches "Checking lamdera version..." while leaving the copy's git history untouched. Note the separate caveat that Evergreen reports it does not cover core Browser/Date/Time/Url type changes, so a passing check does not prove data preservation.
