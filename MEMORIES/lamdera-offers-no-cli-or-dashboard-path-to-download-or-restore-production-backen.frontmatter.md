---
description: "Lamdera offers no CLI or dashboard path to download or restore production backend data; only local session state is reachable."
datetime: 2026-11-21T17:08:01.899-06:00 # CST
tags: [lamdera, backups, deployment, data-migration]
---

When a question is "move hosted Lamdera data to local dev and back", the answer is that no supported path exists as of Lamdera CLI 1.5.1.

- `lamdera --help` commands: live, login, check, deploy, init, install, make, repl, reset, update, annotate, eval, backend, format. None download or restore cloud data.
- `lamdera backend` evaluates an expression against the backend model of the local `lamdera live` session (or the saved local model of the last session) — never the deployed app.
- Local state lives at `elm-stuff/lamdera/.lamdera-bem-dev` next to `elm.json` and is written when the server closes; it is a full backend snapshot, not the JSON backup the app exports from the board. Never copy the downloaded JSON backup into `.lamdera-bem-dev`; import it through the app UI instead.
- `dashboard.lamdera.app/docs` is an Elm SPA shell; its bundle only documents platform-side behaviour (daily backend snapshots for all apps, server reboots restoring apps, realtime BackendMsg persistence allowing point-in-time restoration between backups, deploys restoring the preview app's backend state).
- Context7 indexes only `/lamdera/program-test`; instead read `dashboard.lamdera.app/frontend.*.js` and grep the bundle for strings when CLI/docs look empty.

Practical consequence: treat cloud data recovery as a platform/vendor concern (support request) rather than something the repo's backup commands can solve.
