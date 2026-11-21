---
description: "Distinct HTTP ports do not fully isolate Lamdera 0.19.3 live instances"
datetime: 2026-11-20T12:08:40.158-06:00 # CST
tags: [lamdera, local-validation, port-collision]
---

When comparing isolated baseline and candidate copies with Lamdera 0.19.3, distinct HTTP ports alone are insufficient: instances on ports 8111 and 8112 still competed for `127.0.0.1:8001`, and the second emitted `Network.Socket.bind: resource busy (Address in use)`.

Prefer sequential runs with the same configuration unless auxiliary listeners are also isolated. Sequential V5/V6 runs on port 8120 both allowed synthetic login and remained stable for ten seconds. This demonstrates a concurrent-server collision, not the cause of previously observed continuous reloads; do not treat it as proof that an unrelated reload defect is fixed.
