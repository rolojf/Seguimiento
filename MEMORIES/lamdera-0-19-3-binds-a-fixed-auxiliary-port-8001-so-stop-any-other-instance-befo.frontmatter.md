---
description: "Lamdera 0.19.3 binds a fixed auxiliary port 8001, so stop any other instance before starting the dev worktree"
datetime: 2026-11-26T22:53:07.559-06:00 # CST
tags: [lamdera, ports, local-development]
---

Lamdera 0.19.3 binds a fixed auxiliary port at `127.0.0.1:8001` (app on `127.0.0.1:8000`) regardless of which worktree started it. Starting `npm start` in a dev worktree while another instance (typically the production app) is running collides on that port or silently connects to the wrong board.

Before starting the dev server:

- Find the owner of the ports: `lsof -iTCP:8000 -iTCP:8001 -sTCP:LISTEN` (or `ss -lntp`).
- Note the working directory of that PID; a process already running in the dev worktree means no restart is needed.
- Otherwise stop the other instance first (this repo keeps real data on `main`, so avoid killing production mid-write), then run `npm start` in the dev worktree.
