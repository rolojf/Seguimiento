#!/usr/bin/env bash
# Back up the last saved local snapshot without starting or stopping Lamdera.

source "$(dirname -- "${BASH_SOURCE[0]}")/persistence.sh"
cd -- "$project_dir"
lock_project
require_stopped

[[ -s "$snapshot_path" ]] || fail 'No hay un snapshot local guardado para respaldar.'
backup_state manual
