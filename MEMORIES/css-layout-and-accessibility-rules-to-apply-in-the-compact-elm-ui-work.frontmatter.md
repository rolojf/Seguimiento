---
description: "CSS layout and accessibility rules to apply in the compact Elm UI work"
datetime: 2026-11-27T00:50:25.963-06:00 # CST
tags: [accessibility, css-layout, elm, web-ui]
---

Guidance retrieved from the modern-web-guidance skill (works offline via `npx --offline --no modern-web-guidance@latest`) for the compact text-oriented redesign:

- Set `min-width: 0` (`min-inline-size: 0`) on flex items that hold long unbreakable content, otherwise they refuse to shrink and overflow.
- Style `:focus-visible` rather than `:focus` for custom focus indicators, so pointer clicks do not show the ring.
- Give each region a distinguishable accessible name; associate a label with its control via `for`/`id`; prefer `aria-labelledby` over `aria-label` when a visible label exists; never put `aria-label` on role-less `div`/`span` elements.
- The playwright-cli skill (open, goto, snapshot, click, type, screenshot, eval) drives Chromium for the Revisión A/B visual verification that replaces test suites.
