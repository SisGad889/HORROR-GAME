#!/usr/bin/env bash
# Release checks for both entrances into the first chapter.
set -euo pipefail
cd "$(dirname "$0")/../.."
engine=${GODOT:-godot}
folder="${REPORT:-.work/chapter/checks}"
mkdir -p "$folder"
failed=0
verify_scene() {
    local file="$1" name="$1${case_tag:-}" code=0
    local log="$folder/${name////-}.log"
    shift
    timeout 240 "$engine" --headless --fixed-fps 60 --script "tests/$file.gd" -- --test "$@" >"$log" 2>&1 || code=$?
    if ((code!=0)) || grep -qE '(^|[[:space:]])(SCRIPT ERROR:|ERROR:|WARNING:|FAIL )' "$log"; then
        printf 'FAIL %s (%s)\n' "$name" "$code"
        grep -m3 -E 'ERROR:|WARNING:|FAIL ' "$log" |cut -c1-160 || true
        failed=$((failed+1))
    else
        printf 'PASS %-21s ' "$name"
        tail -n 1 "$log" |cut -c1-172
    fi
}
ward=(--shift --combat --props --breach)
verify_scene ward/visibility
verify_scene ward/upscaler
verify_scene flow_tasks
# film_pages reads textures back and runs separately with a graphics device.
verify_scene film_views
verify_scene contact_jobs
verify_scene ward/motion_queries
verify_scene ward/skin_stream
verify_scene ward/stain_clock
verify_scene ward/saliva_batch
verify_scene liquid
verify_scene ward/caster_tracks "${ward[@]}"
verify_scene reloading --combat
verify_scene weapons --combat
verify_scene level_ui_flow "${ward[@]}" --ui-test --audio-test
verify_scene ward/stain_restart "${ward[@]}" --ui-test --audio-test
case_tag=-quit-wet verify_scene ward/stain_restart "${ward[@]}" --ui-test --audio-test --quit-wet
verify_scene ward/surfaces "${ward[@]}"
verify_scene detachment --combat --props --breach
verify_scene roar
verify_scene backpedal
verify_scene water --props
verify_scene affliction --combat
verify_scene ocular --combat
verify_scene paw_impacts --props --audio-test
verify_scene wisp --combat
verify_scene ward/pickups "${ward[@]}"
verify_scene ward/circuit "${ward[@]}"
printf 'Failed %s\n' "$failed"
exit "$failed"
