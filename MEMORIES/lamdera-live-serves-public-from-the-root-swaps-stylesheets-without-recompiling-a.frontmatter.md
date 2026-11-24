---
description: "lamdera live serves public/ from the root, swaps stylesheets without recompiling, and logs the reason when it forces a full reload, which helps tell a hot reload apart from a browser or websocket reload loop."
datetime: 2026-11-21T17:20:18.211-06:00 # CST
tags: [lamdera, lamdera-live, hot-reload, debugging]
---

The Lamdera CLI source (`extra/Lamdera/CLI/Live.hs` in github.com/lamdera/compiler, lamdera-next branch) shows how `lamdera live` behaves:

- Files in `public/` are served from root `/`.
- CSS changes are applied in place: `live.js` calls `reloadStylesheets` so a stylesheet edit does not trigger a recompile.
- When a full hot reload is needed the server logs a line of the form `hot patch from build N: full reload` together with a reason, so the log states why a reload happened.
- Watcher paths are canonicalised, so a path reported as `/private/tmp/...` on macOS may really be `/tmp/...`.

Use this when diagnosing a page that keeps reloading: a `full reload` log entry with a reason means the server asked for the reload, while a browser reload with no such entry (repeated `GET /` in the server log and the frontend re-initialising) points at the client or networking layer instead.
