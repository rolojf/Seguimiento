---
description: "Restarting a detached lamdera live server can clear a rapid re-initialization reload loop"
datetime: 2026-11-21T17:34:57.563-06:00 # CST
tags: [lamdera, lamdera-live, reload-loop, debugging, working-copy]
---

Symptom seen on 2026-11-21 in .local/working-copy-bEnW1q: the Elm app re-initialized about every 150 ms ('Initializing new app', OnConnect with a fresh connection key, 'B : SessionStatus Nothing') while the browser reloaded / and /favicon.ico about once per second and the UI stayed on 'Comprobando sesión…', even though lamdera live answered HTTP 200 on 127.0.0.1:8000 and the auxiliary 8001 port was held by the same lamdera process.

Killing the detached lamdera live process group recorded in the copy's .local/server.pid and relaunching it with setsid -f -w (ELM_HOME at the project's node_modules/.cache/elm) cleared the loop, and the next browser session showed the real sign-in form. The root cause was never proven, so a restart is the first remedy to try; the fixed 8001 port still means only one lamdera live instance can run at a time.
