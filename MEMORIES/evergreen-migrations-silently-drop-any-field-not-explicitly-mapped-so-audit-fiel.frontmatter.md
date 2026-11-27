---
description: "Evergreen migrations silently drop any field not explicitly mapped, so audit field-by-field before promoting"
datetime: 2026-11-26T22:56:36.374-06:00 # CST
tags: [lamdera, evergreen, data-migration, data-loss]
---

A Lamdera Evergreen migration can compile and pass `lamdera check` while silently losing persisted data, because only fields explicitly mapped in the migration survive.

In the V6->V7 candidate, `migrate_Domain_Process` (src/Evergreen/Migrate/V7.elm) keeps id, client, startDate, context, status, version and timestamps but drops Process states, closure, legacySummary and templateVersion plus every TaskState's applicability, completions (per-owner OwnerState), evidence, notes and applicabilityReview. The legacy backup decoder `legacyProcessDecoder` (src/Backup.elm) rebuilds processes from old `type` values and drops the same history, so old backups import lossily too.

Before promoting a version: diff each old Domain/BackendModel type field-by-field against the new one, check both current and legacy backup decoders, and remember that an Evergreen pass validates type coverage only.
