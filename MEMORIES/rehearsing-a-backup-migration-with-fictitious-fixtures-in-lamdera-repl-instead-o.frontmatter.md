---
description: "Rehearsing a backup migration with fictitious fixtures in lamdera repl instead of a test suite"
datetime: 2026-11-27T00:50:25.963-06:00 # CST
tags: [elm, lamdera, verification, migration]
---

Verification on this project is compile-and-review only (no new test suites), so data migrations are rehearsed in `lamdera repl` from the isolated copy (run with `ELM_HOME="$PWD/node_modules/.cache/elm"`).

Pattern that satisfied the v8-to-v9 rehearsal requirement:

1. Hand-build an old-format fixture JSON string with a handful of records (opportunity, responsibility, process, template, pending, work, proposal) and decode it with the real decoder.
2. Run the conversion function, re-decode its output, and compare with the source by record ids and content (e.g. `sameOpps`/`retained` checks), not just by "it decoded".
3. Create a record after migrating and exercise the normal commands on it (convert, schedule, prerequisites) to prove ids, origins and links survive.
4. Encode the edited board and decode it again, comparing to the in-memory board for a round-trip check.
5. Assert the converter refuses an already-migrated file with its expected error string.

This proves the selective deletion happens exactly once without touching the live board or adding dependencies.
