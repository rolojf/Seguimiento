---
description: "Compilar y verificar Lamdera sin red y con autenticación de CLI pendiente"
datetime: 2026-11-20T14:18:46.880-06:00 # CST
tags: [lamdera, elm, build, authentication]
---

Para compilar el proyecto sin depender de la caché global, usar `ELM_HOME="$PWD/node_modules/.cache/elm" lamdera make src/Frontend.elm src/Backend.elm --output=/dev/null`, añadir `src/RPC.elm` al final y regenerar el CSS con `npm run build:css` si cambió. `lamdera check` compila la aplicación, la migración y la versión optimizada, pero sin sesión de CLI termina con exit 1 y «No CLI auth, please run lamdera login»; registrar ese bloqueo en lugar de darlo por aprobado.
