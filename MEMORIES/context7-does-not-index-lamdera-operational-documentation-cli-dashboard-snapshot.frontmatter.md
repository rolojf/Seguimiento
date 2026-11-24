---
description: "Context7 does not index Lamdera operational documentation (CLI, dashboard, snapshots); only the /lamdera/program-test code-snippet library exists, so Lamdera ops questions must be answered from the repo README and project files."
datetime: 2026-11-21T17:07:16.481-06:00 # CST
tags: [lamdera, context7, documentation, elm]
---

Looking up Lamdera through the find-docs two-step Context7 flow (`ctx7 library "Lamdera" "<query>"` then `ctx7 docs <libraryId> "<query>"`) returns a single match, `/lamdera/program-test` (a library for simulating user interaction with a Lamdera app, ~673 snippets, Medium reputation).

Consequences for this project:

- Questions about Lamdera CLI behaviour, dashboard features, or production snapshot download/restore cannot be answered from Context7; the lookup yields no CLI or dashboard material.
- Fall back to the repository README.md and source files, which document backup/import formats, `elm-stuff/lamdera/.lamdera-bem-dev` local snapshot behaviour, and the installed Lamdera version.
- Budget the Context7 attempts accordingly instead of retrying with reworded queries against the same index.
