---
description: "Importar respaldos no debe retroceder las revisiones del tablero receptor"
datetime: 2026-11-21T00:02:12.938-06:00 # CST
tags: [elm, backup, import, revisions]
---

En Backend.ApplyImport, fijar `revision = max(board.revision, receptor.revision + 1)`, `pendingOrderRevision` con la misma fórmula y `nextId = max(model.board.nextId, board.nextId)` evita que una importación retroceda versiones o reutilice IDs. Comprobar solo el decodificador no basta: hay que recorrer la importación completa con un tablero receptor no vacío y verificar que una pestaña con orden obsoleto se rechaza.
