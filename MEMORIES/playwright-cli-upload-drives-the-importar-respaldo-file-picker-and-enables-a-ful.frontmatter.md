---
description: "playwright-cli upload drives the Importar respaldo file picker and enables a full round-trip check"
datetime: 2026-11-21T17:34:57.563-06:00 # CST
tags: [playwright-cli, browser-automation, import, testing]
---

playwright-cli (chromium at /usr/bin/chromium) offers upload <files...>, click/fill/snapshot/eval, run-code with arbitrary Playwright snippets, network inspection and named sessions, which was enough to sign in as Rolo and feed .local/source-backup.json to the application/json file picker behind Importar respaldo. Re-downloading the board afterwards allowed comparing it table by table against the source backup to confirm the import, without writing a test suite.
