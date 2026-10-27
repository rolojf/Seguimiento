#!/usr/bin/env bash
# run-pty launches this wrapper instead of launching Lamdera directly.

source "$(dirname -- "${BASH_SOURCE[0]}")/persistence.sh"
cd -- "$project_dir"
lock_project
require_stopped

# Evergreen migrates hosted data; live does not migrate older local snapshots.
if [[ -s "$snapshot_path" && ! -f "$box_schema" ]]; then
    fail 'Snapshot anterior a Box: no se inició Lamdera ni se modificaron datos. Conserva el snapshot y su código compatible en una copia privada antes de convertirlo. Consulta «Actualizar a Box» en README.'
fi
: >"$box_schema"

before=$(stat -c '%y:%s' -- "$snapshot_path" 2>/dev/null || true)
session_model=$(model_files)
session_compiler=$(compiler_version)
# A forced close must not leave an earlier compatibility signature valid.
: >"$snapshot_stamp"
status=0

# Keep Lamdera in the foreground so Ctrl+C reaches it. Bash waits for its
# finalizer before recording compatibility metadata, without making a backup.
trap ':' INT TERM HUP
lamdera live "$@" || status=$?
trap '' INT TERM HUP

after=$(stat -c '%y:%s' -- "$snapshot_path" 2>/dev/null || true)
if [[ -s "$snapshot_path" && "$after" != "$before" ]]; then
    if [[ "$session_model" == "$(model_files)" && "$session_compiler" == "$(compiler_version)" ]]; then
        snapshot_signature "$snapshot_path" "$session_model" "$session_compiler" >"$snapshot_stamp"
    else
        printf '\nLa compatibilidad del snapshot no quedó verificada: el modelo o compilador cambió durante la sesión.\n' >&2
    fi
else
    printf '\nLamdera no escribió un snapshot nuevo al cerrar; una copia manual solo conservará el archivo anterior, si existe.\n' >&2
fi

exit "$status"
