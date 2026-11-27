---
description: "Defer Elm DOM focus to the next animation frame after opening or unhiding an input"
datetime: 2026-11-27T00:11:36.529-06:00 # CST
tags: [elm, dom, focus, animation-frame]
---

In Elm, `Browser.Dom.focus` on a node that is still hidden or not yet painted fails silently. The Pendientes 'Añadir pendiente' path in `src/Pending.elm` focuses `#pending-content` before the input is rendered and before `hidden` is removed from the accordion, so the focus never lands.

Defer the focus to the next frame with `Browser.Events.onAnimationFrame`, the pattern `src/Processes.elm` already uses, and apply the same rule to any focus target inside a dialog or accordion that is revealed by the same message.
