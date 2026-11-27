---
description: "Verify a Lamdera board change in a throwaway copy instead of the live worktree"
datetime: 2026-11-27T00:32:00.423-06:00 # CST
tags: [lamdera, elm, verification, worktree]
---

The dev board is served from the `../seguimiento-dev` worktree and Lamdera 0.19.3 uses fixed local ports 127.0.0.1:8000 and 8001 with real board data, so compiling or starting another live server in place risks disturbing the running instance.

Verify in a throwaway copy instead:

```sh
git clone --shared --local --single-branch /path/to/seguimiento-dev /tmp/check
# or: git init /tmp/check && git -C /path/to/seguimiento-dev archive HEAD | tar -x -C /tmp/check
# copy src in, excluding src/Env.elm
ELM_HOME=$PWD/node_modules/.cache/elm lamdera make src/Frontend.elm src/Backend.elm src/RPC.elm --output=/dev/null
```

There are no automated test suites here; compilation plus a CSS rebuild with `npm run build:css` that reproduces `public/styles.css` byte for byte is the accepted verification. Never restart or reload the board in use without explicit authorization.
