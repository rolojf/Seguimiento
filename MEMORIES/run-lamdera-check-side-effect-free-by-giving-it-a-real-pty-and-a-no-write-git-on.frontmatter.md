---
description: "Run lamdera check side-effect free by giving it a real PTY and a no-write git on PATH, then answering n to its git add prompt"
datetime: 2026-11-26T23:06:14.662-06:00 # CST
tags: [lamdera, evergreen, git, verification]
---

`lamdera check` ends by offering to run `git add` and `git commit`, and in a non-interactive shell those prompts take the default Y, so it silently creates a "Preparing for vN" commit even when the caller pipes `n`.

Working recipe, used successfully on this board app:

1. Work in a throwaway clone (never the real worktree).
2. Create a directory with an executable `git` wrapper that rejects `add`, `commit` and `push` (e.g. print `Git write disabled for verification` and exit non-zero), and put it first on `PATH`.
3. Run the command inside a pseudo-terminal: `script -qec "<command>" /dev/null` (or a python `pty`/`pexpect` wrapper if `pexpect` is installed; `expect` is often absent, but `/usr/sbin/script` exists).
4. Answer `n` to `Shall I run git add for you?`.

Result: compile, Evergreen and config stages can be validated, the run reaches `Checking lamdera version...`, and nothing is committed.
