#!/usr/bin/env bash
# Run from any directory. The long surface audit is opt-in and needs Python.
set -euo pipefail
cd "$(dirname "$0")/.."
engine=${GODOT:-godot}
python=${PYTHON:-python3}
mkdir -p .work/tests
export OPENBLAS_NUM_THREADS=2
run_case() {
    local tag=$1 log=".work/tests/$1.log" code=0
    shift
    echo "---- $tag"
    timeout 240 "$@" >"$log" 2>&1 || code=$?
    if ((code != 0)) || grep -qE '(^|[[:space:]])(SCRIPT ERROR:|ERROR:|WARNING:|FAIL )' "$log"; then
        tail -n 25 "$log" | cut -c -200
        echo "Test failed, see $log" >&2
        exit 1
    fi
    grep -E '^(PASS|LOCOMOTION|SCENARIOS|RETURN_PATH|TEMPERAMENT|ROAR|UPPER_GRIPS|ASSAULT|COORDINATION|ENCOUNTERS|DIAGNOSTICS|Capture |Audio events|Samples|.*signed clearance|Final centre)' "$log" || true
}
run_case import "$engine" --headless --import
run_case pause "$engine" --headless --fixed-fps 60 --script tests/test_ui_layout.gd -- --test --props --ui-test
run_case flow-restart "$engine" --headless --fixed-fps 60 --script tests/restart_flow.gd -- --test --props --ui-test --audio-test
for case_name in liquid flow_tasks locomotion return_path scenarios temperament roar upper_grips assault coordination encounters diagnostic_capture capture; do
    run_case "$case_name" "$engine" --headless --fixed-fps 60 --script "tests/$case_name.gd" -- --test
done
run_case outpour-floor "$engine" --headless --fixed-fps 60 --script tests/outpour.gd -- --test --props --early
for case_name in outpour press; do
    run_case "$case_name" "$engine" --headless --fixed-fps 60 --script "tests/$case_name.gd" -- --test --props
done
run_case press-side "$engine" --headless --fixed-fps 60 --script tests/press.gd -- --test --props --flat
# AudioServer mixes against wall time. Do not fast-forward this test.
run_case audio "$engine" --headless --max-fps 180 --script tests/check_audio.gd -- --test --audio-test
if [[ ${1:-} == --dense ]]; then
    for route in forward retreat reverse; do
        name="tests-$route.bin"
        run_case "poses-$route" "$engine" --headless --fixed-fps 60 --script tests/dump_poses.gd -- --test --dense "--$route" "--record=$name"
        run_case "joints-$route" "$python" tools/motion_audit.py --poses ".work/$name"
        run_case "skin-$route" "$python" tools/skin_audit.py --poses ".work/$name" --output ".work/tests/skin-$route.npz" --limit-mm 15
    done
fi
echo 'PASS  All requested tests'
