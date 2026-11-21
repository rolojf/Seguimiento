---
description: "Las instantáneas Evergreen históricas son inmutables y la versión del respaldo es independiente"
datetime: 2026-11-20T14:18:46.880-06:00 # CST
tags: [lamdera, evergreen, migration, backup]
---

Los cambios de tipos persistentes se resuelven con una instantánea Evergreen nueva y una migración explícita; no se editan snapshots históricos para ocultar incompatibilidades y se conservan IDs, vínculos, estados, orden, propuestas e historial disponible. La versión del formato de respaldo es independiente de la versión Evergreen: el respaldo exporta v7 y mantiene decodificadores 1–6, mientras Evergreen V6 es la nueva migración de la aplicación.
