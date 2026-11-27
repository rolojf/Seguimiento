---
description: "Defer Browser.Dom.focus to the next onAnimationFrame when the target is created or unhidden in the same update"
datetime: 2026-11-27T00:28:11.137-06:00 # CST
tags: [elm, dom, focus, animation-frame]
---

In Elm, `Browser.Dom.focus "pending-content"` issued in the same update that creates an input or removes `hidden` from its accordion runs before the browser paints, so the node is not yet focusable and the call fails silently with no console error; the panel opens but the caret never arrives.

Fix: schedule the focus to the next frame and run it there, listening to `Browser.Events.onAnimationFrame` and then calling `Browser.Dom.focus`, which is the pattern already used in `src/Processes.elm` and is the planned fix for the Pendientes add flow.
