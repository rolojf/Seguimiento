---
description: "Dos instancias lamdera live simultáneas comparten el puerto fijo 8001 y no quedan aisladas"
datetime: 2026-11-21T00:02:12.938-06:00 # CST
tags: [lamdera, live, ports, cold-start]
---

Al levantar copias aisladas de Seguimiento con lamdera live, dos instancias simultáneas comparten el puerto fijo 8001; una segunda copia puede chocar con «Network.Socket.bind: resource busy (Address in use)». Antes de comparar arranques, verificar los puertos con `ss -ltn` y tratar «Address in use» como pista, no como causa demostrada del bucle de recargas. En la comparación V5 vs V6 con 8120/8001 libres no hubo errores de consola y la sesión y el tablero se conservaron tras recargar.
