#!/usr/bin/env bash
# Build the Godot 4.8 extension outside the live library directory. Replace the
# binary atomically after link, so a running editor keeps its original mapping.
set -euo pipefail
cd "$(dirname "$0")/.."
root=$PWD
platform=${1:-linux}
case "$platform" in
 linux) suffix=so ;;
 windows) suffix=dll ;;
 *) echo 'Usage: tools/build_native.sh [linux|windows]' >&2; exit 2 ;;
esac
commit=7d69bf214ce5f4bd2a75ce9047f606bdd536e679
export GODOT_CPP=${GODOT_CPP:-"$root/.work/godot-cpp"}
if [[ ! -f "$GODOT_CPP/SConstruct" ]]; then
    git init -q "$GODOT_CPP"
    git -C "$GODOT_CPP" fetch --depth 1 https://github.com/godotengine/godot-cpp.git "$commit"
    git -C "$GODOT_CPP" checkout --detach "$commit"
fi
export VISCERA_STAGE="$root/.work/native-stage"
mkdir -p "$VISCERA_STAGE" native/bin
cd tools/native
scons -j"${JOBS:-6}" platform="$platform" target=template_release arch=x86_64 \
    api_version=4.8 build_profile="$PWD/profile.json" optimize=speed
lib="libviscera.$platform.x86_64.$suffix"
test -s "$VISCERA_STAGE/$lib"
cp "$VISCERA_STAGE/$lib" "$root/native/bin/.$lib.new"
mv -f "$root/native/bin/.$lib.new" "$root/native/bin/$lib"
cp "$GODOT_CPP/LICENSE.md" "$root/native/GODOT-CPP-LICENSE.md"
