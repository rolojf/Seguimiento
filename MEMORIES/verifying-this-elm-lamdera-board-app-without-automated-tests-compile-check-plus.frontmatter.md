---
description: "Verifying this Elm/Lamdera board app without automated tests: compile check plus Tailwind freshness diff"
datetime: 2026-11-26T22:53:07.559-06:00 # CST
tags: [elm, lamdera, tailwind, verification]
---

Standing user instruction for this repo: do not add tests or run board tests. Verification is compilation plus manual review.

Joint Elm/Lamdera compile:

```
ELM_HOME="$PWD/node_modules/.cache/elm" lamdera make src/Frontend.elm src/Backend.elm --output=/dev/null
```

Add `src/RPC.elm` and `src/Evergreen/Migrate/V7.elm` to the module list when those change. Success prints `Success! Compiled N modules.` with exit 0; `lamdera check` additionally needs CLI auth and network reach to production, so it can stop at `No CLI auth` or HTTP 525.

Tailwind freshness (no watch mode needed):

```
npx tailwindcss -i ./src/styles.css -o /tmp/out.css
diff /tmp/out.css public/styles.css
```

No diff means `public/styles.css` is up to date; otherwise run `npm run build:css` and commit the result.
