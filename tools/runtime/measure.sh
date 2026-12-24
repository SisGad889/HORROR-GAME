#!/usr/bin/env bash
# Package the scripted fight with the same renderer and resources as the release.
# All original saves, graphics settings, export presets and game scenes stay untouched.
set -euo pipefail
cd "$(dirname "$0")/../.."
root=$PWD
runtime="$PWD/.work/runtime/linux"
mode=${1:-0}
case "$mode" in 0|1|2|3) ;; *) echo "Use 0 (native), 1 (quality), 2 (balanced), or 3 (performance)." >&2; exit 2 ;; esac
shift || true
exe=${GODOT:-godot}
(cd "$runtime"; sha256sum --status -c runtime.sha256)
mkdir -p .work
out=$(mktemp -d "$root/.work/measured-XXXXXX")
tmp=$(mktemp -d "$out/source-XXXXXX")
trap 'rm -r -- "$tmp"' EXIT
export XDG_DATA_HOME="$out/data"
cp -a --reflink=auto assets combat creature level native scene shaders ui Main.tscn default_bus_layout.tres project.godot export_presets.cfg "$tmp/"
mkdir -p "$tmp/tests/ward"
for script in frame_cost combat circuit; do
    sed -E -e 's/extends SceneTree/extends Node\n@onready var root:Window=get_tree().root/' \
        -e 's/func _initialize\(/func _ready(/' \
        -e 's/\b(physics_frame|process_frame|current_scene|paused|quit)\b/get_tree().\1/g' \
        "tests/ward/$script.gd" >"$tmp/tests/ward/$script.gd"
done
cp "$runtime/linux_release.x86_64" "$tmp/Trial.x86_64"
cp "$runtime/libnvidia-ngx-dlss.so" native/bin/libviscera.linux.x86_64.so "$tmp/"
cd "$tmp"
sed -i 's|^run/main_scene=.*|run/main_scene="res://FrameBudget.tscn"|' project.godot
sed -i 's/tests\/\*,//' export_presets.cfg
cat >FrameBudget.tscn <<'SCENE'
[gd_scene format=3]

[ext_resource type="Script" path="res://tests/ward/frame_cost.gd" id="1_frame"]

[node name="FrameBudget" type="Node"]
script = ExtResource("1_frame")
SCENE
"$exe" --headless --import >"$out/import.log" 2>&1
"$exe" --headless --export-pack Linux "$tmp/Trial.pck" >"$out/pack.log" 2>&1
if grep -m3 -E 'ERROR:|WARNING:' "$out"/{import,pack}.log; then exit 1; fi
cp "$root/tools/runtime/separate.cfg" override.cfg
for pass in warm measured; do
    echo "$out/$pass.csv"
    ./Trial.x86_64 --audio-driver Dummy --disable-vsync --resolution 1920x1080 -- \
        --test --props --shift --combat --breach --audio-test --attack --limit --wall-only \
        --dlss="$mode" --csv="$out/$pass.csv" "$@" >"$out/$pass.log" 2>&1
    grep -E 'WARD PROFILE|UPSCALER|CIRCUIT checks' "$out/$pass.log"
    grep -q 'CIRCUIT checks=44 failures=0' "$out/$pass.log"
    if grep -E 'ERROR:' "$out/$pass.log"; then exit 1; fi
done
python3 - "$out/measured.csv" <<'PY'
import csv, sys, statistics
with open(sys.argv[1]) as source:
    frames = list(csv.DictReader(source))
for name, lo, hi in [('Before',90,850),('Breach',890,1173),('Combat',1173,1686)]:
    cost = sorted(int(r['wall']) / 1000 for r in frames if lo <= int(r['tick']) < hi)
    print(f"{name:9s} {1000/statistics.mean(cost):.1f} FPS, p95 {statistics.quantiles(cost,n=100,method='inclusive')[94]:.2f} ms, max {max(cost):.2f} ms")
PY
