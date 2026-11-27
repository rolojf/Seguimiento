---
description: "Run lamdera check without letting it auto-commit: PTY via script plus a git write-blocking PATH wrapper"
datetime: 2026-11-26T23:16:08.024-06:00 # CST
tags: [lamdera, verification, git, pty]
---

`lamdera check` is interactive: at the end it may ask 'Shall I run git add for you? [Y/n]' and defaults to Yes, creating a 'Preparing for vN' commit in whatever repo it runs in. In a non-interactive shell that prompt is auto-accepted, so a plain `lamdera check --force` pollutes history.

Two safeguards that work together:

1. Run inside a pseudo-terminal so answers can be typed: `script -qec '<command>' /dev/null` (or a Python PTY). Note that `expect` and python `pexpect` are absent on this machine, but `/usr/sbin/script` exists.
2. Put a wrapper earlier in PATH that blocks repository writes, e.g. a `no-git-write/git` script rejecting `add`, `commit` and `push` with a fixed message, and answer `n` to the git prompt.

Doing both produced a full verification run (compile, Evergreen, config, 'It appears you're all set to deploy v7', migration listing, final version check) with no commit created. Running it in a throwaway clone is still the safer default, since lamdera check also touches elm-stuff and may query production.

