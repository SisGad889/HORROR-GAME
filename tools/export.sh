#!/usr/bin/env bash
# Use the isolated 4.8 Vulkan template when present. Never replace editor templates.
set -euo pipefail
cd "$(dirname "$0")/.."
engine=${GODOT:-godot}
version=$(sed -n 's/^config\/version="\([0-9]*\)"$/\1/p' project.godot)
test -n "$version"
runtime=$PWD/.work/runtime/linux
mode=auto
windows=false
folder=combat
for arg in "$@"; do
    case "$arg" in
        --dlss) mode=dlss ;;
        --stock) mode=stock ;;
        --windows) windows=true ;;
        --house) folder=house ;;
        *) echo "Usage: tools/export.sh [--dlss|--stock] [--house] [--windows]" >&2; exit 2 ;;
    esac
done
if [[ "$mode" == dlss && ! -s "$runtime/runtime.sha256" ]]; then bash tools/runtime/build.sh; fi
custom=false
if [[ "$mode" != stock && -s "$runtime/runtime.sha256" ]]; then
    (cd "$runtime"; sha256sum --status -c runtime.sha256)
    (cd tools/runtime; sha256sum --status -c "$runtime/sources.sha256") || {
        echo 'Renderer changed. Run tools/runtime/build.sh before export.' >&2
        exit 1
    }
    custom=true
fi
linux_dir="build/$folder"
executable="$PWD/$linux_dir/Basement.x86_64"
mkdir -p .work "$linux_dir"
touch build/.gdignore
build_target() {
    local target=$1 log=".work/export-${1%% *}.log" code=0
    shift
    "$engine" --headless "$@" >"$log" 2>&1 || code=$?
    if ((code != 0)) || grep -qE '(^|[[:space:]])(SCRIPT ERROR:|ERROR:|WARNING:)' "$log"; then
        grep -m8 -E 'ERROR:|WARNING:' "$log" | cut -c -180 || true
        tail -5 "$log"|cut -c -180
        exit 1
    fi
    echo "OK  $target"
}
build_target import --import
if $custom; then
    data=$PWD/.work/runtime/export-data
    template=$data/godot/export_templates/4.8.stable
    mkdir -p "$template"
    ln -sfn "$runtime/linux_release.x86_64" "$template/linux_release.x86_64"
    XDG_DATA_HOME=$data build_target Linux --export-release Linux "$executable"
    install -m 644 "$runtime"/{libnvidia-ngx-dlss.so,NVIDIA-RTX-SDK-LICENSE.txt} "$linux_dir/"
    cp tools/runtime/separate.cfg "$linux_dir/override.cfg"
else
    build_target Linux --export-release Linux "$executable"
    for lib in libnvidia-ngx-dlss.so NVIDIA-RTX-SDK-LICENSE.txt; do
        if [[ -f "$linux_dir/$lib" ]]; then mv -f "$linux_dir/$lib" ".work/$lib.previous"; fi
    done
    if cmp -s tools/runtime/separate.cfg "$linux_dir/override.cfg"; then mv "$linux_dir/override.cfg" .work/previous-runtime.cfg; fi
fi
targets=("$folder")
if $windows; then
    mkdir -p build/windows
    build_target 'Windows Desktop' --export-release 'Windows Desktop'
    targets+=(windows)
fi
build_target notices --script tools/notices.gd -- "${targets[@]}"
for folder in "${targets[@]}"; do
    if [[ -f docs/performance.md && -f docs/media/22-frame-times.html && -f docs/media/22-comparison.png ]]; then
        mkdir -p "build/$folder/docs/media"
        cp docs/performance.md "build/$folder/docs/"
        cp docs/media/22-{frame-times.html,comparison.png} "build/$folder/docs/media/"
    fi
    if [[ -e docs/media/51-compare.html ]]; then
        mkdir -p "build/$folder/docs/media" "build/$folder/ui/fonts"
        cp docs/media/51-*.{html,png} "build/$folder/docs/media/"
        cp ui/fonts/{JetBrainsMono-Medium,Rubik}.ttf "build/$folder/ui/fonts/"
    fi
    test -s "build/$folder/GODOT-LICENSES.txt"
    mkdir -p "build/$folder/docs"
    cp docs/house.md "build/$folder/docs/"
    printf '%s · Подъезд № 3\n' "$version" >"build/$folder/VERSION"
    cp docs/materials.md "build/$folder/SOURCES.md"
    cp docs/model-credits.txt native/GODOT-CPP-LICENSE.md ui/fonts/*-OFL.txt docs/ЗАПУСК.txt "build/$folder/"
    sed -E 's@\]\((house\.md|performance\.md|media/)@](docs/\1@g' docs/player.md >"build/$folder/README.md"
done
test -s "$linux_dir/libviscera.linux.x86_64.so"
if $windows; then test -s build/windows/libviscera.windows.x86_64.dll; fi
if [[ $(uname -s) == Linux ]]; then
    timeout 80 "$executable" --headless --render-thread safe --fixed-fps 60 --quit-after 400 >.work/linux-smoke.log 2>&1
    if grep -qE '(ERROR|WARNING):' .work/linux-smoke.log; then
        head -n 12 .work/linux-smoke.log | cut -c -170
        exit 1
    fi
    echo 'OK  Linux smoke'
fi
