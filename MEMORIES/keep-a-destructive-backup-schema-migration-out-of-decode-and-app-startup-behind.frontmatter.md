---
description: "Keep a destructive backup schema migration out of decode and app startup, behind an explicit user-triggered conversion."
datetime: 2026-11-27T01:01:59.804-06:00 # CST
tags: [elm, lamdera, backup, migration, data-safety]
---

Ronda 2 merges pendientes and trabajos into one Actividad collection, which would destroy records if applied implicitly to a real board. The safe pattern used here:

- Keep `decode` accepting v8 and older through a legacy bridge that folds `pending`, `pendingLinks` and `workPlan` into `activities`, so old exports still load.
- Put the destructive step in a separate `Backup.migrateLegacy` that is never called by decode or app startup, refuses files already at v9 (`Este archivo ya usa el modelo de actividades. No se eliminará nada.`) and returns the converted JSON string.
- Expose it only through `scripts/MigrateActivities.elm`, a Browser.element page that downloads `seguimiento-migrado-v9.json` and never touches the board.

Result: restoring a backup or restarting the app cannot silently drop records, and running the conversion twice fails instead of deleting again.

Rehearse in `lamdera repl` with fictitious data: decode an old fixture, convert, compare the kept tables by id, create a process after migrating, convert an activity to trabajo and back, then confirm `Backup.encode`/`Backup.decode` round-trips the edited board.
