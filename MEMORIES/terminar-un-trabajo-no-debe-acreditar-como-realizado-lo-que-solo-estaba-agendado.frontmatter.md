---
description: "Terminar un trabajo no debe acreditar como realizado lo que solo estaba agendado"
datetime: 2026-11-21T00:02:12.938-06:00 # CST
tags: [elm, domain-modeling, deepwork, state-machine]
---

Conservar el horario y acreditar la realización son hechos distintos. En Seguimiento, terminar un trabajo debe mantener los bloques ya Realized, marcar los agendados no futuros como Started (con horario y snapshot) y descartar futuros y sin agendar; WorkCodec serializa «iniciado» y la migración V5→V6 no inventa Started. Así el historial no atribuye trabajo que nadie marcó como realizado.
