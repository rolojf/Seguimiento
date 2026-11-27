---
description: "Defer Elm DOM focus to the next animation frame after a view change"
datetime: 2026-11-27T00:32:00.423-06:00 # CST
tags: [elm, dom, focus, ui]
---

Calling `Browser.Dom.focus "some-id"` in the same `update` that creates, unhides or re-enables the target fails silently, because Elm has not painted the element yet (and the focus error is usually swallowed by `Task.attempt ... (always (Ok ()))`).

Do the focus inside `Browser.Events.onAnimationFrame` after the state change, the pattern already used in `src/Processes.elm`, so the element exists when focus runs. This is the fix planned for the `Añadir pendiente` accordion, where `AddTask` focuses `pending-content` before the input is painted and before `hidden` is removed from the accordion.
