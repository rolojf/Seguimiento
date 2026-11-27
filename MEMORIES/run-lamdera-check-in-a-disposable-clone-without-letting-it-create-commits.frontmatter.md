---
description: "Run lamdera check in a disposable clone without letting it create commits"
datetime: 2026-11-27T00:32:00.423-06:00 # CST
tags: [lamdera, git, verification, evergreen]
---

`lamdera check --force` asks `Shall I run git add for you? [Y/n]` and defaults to yes in a non-interactive shell, so a throwaway verification clone can end up with a `Preparing for vN` commit.

To keep the clone clean and still let the check finish:

1. In the clone, prepend a directory to `PATH` holding a `git` wrapper that rejects `add`, `commit` and `push` with a message such as `Git write disabled for verification` and otherwise execs the real git.
2. Run the check under a PTY (`script -qec ...` or a small python pty) so prompts can be answered.
3. Answer `n` to the git add prompt (`Okay, I did not add it.`).

The run still passes the compile, Evergreen and config stages (`It appears you're all set to deploy vN`) and reaches `Checking lamdera version...`. Expect a warning that core Browser, Date, Time and Url types are outside Evergreen's coverage. Reaching the version check is what proves the production HTTP525 blocker is gone.
