---
description: "Moving a deployed Lamdera backend model to local development requires an app-level export route"
datetime: 2026-11-21T17:17:49.184-06:00 # CST
tags: [lamdera, backend-model, production-data, backup]
---

Lamdera's CLI (verified with 1.5.1 on Elm 0.19.3) cannot download or restore a deployed app's backend: `lamdera backend` evaluates only against the local `lamdera live` model or the saved local model, and the dashboard docs describe only platform-side snapshots and realtime BackendMsg persistence. The documented workaround (Elm Discourse topic 9947, with code in jxxcarlson/kitchen-sink) is an app route that returns the BackendModel only when the `X-Lamdera-Model-Key` request header matches `Env.modelKey`, encoded with the undocumented `w3_encode_BackendModel`; local code POSTs to that route and decodes the response with `w3_decode_BackendModel` via `bytesDecode` (`fetchImportedModel`). This is the only concrete path found for pulling production data into local development, and the board JSON backup exported by the UI is not the `.lamdera-bem-dev` snapshot.
