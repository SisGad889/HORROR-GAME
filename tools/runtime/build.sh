#!/usr/bin/env bash
# Build the isolated Linux x86_64 template. System and editor templates stay intact.
set -euo pipefail
cd "$(dirname "$0")/../.."
root=$PWD
recipe=$root/tools/runtime
cache=${RUNTIME_CACHE:-$root/.work/runtime}
mkdir -p "$cache"
cd "$cache"
cache=$PWD
exec 8>runtime.lock
flock 8

godot=godot-4.8-stable
ngx=9981c6350dc58c0ce21f024fd65e31e851c31689
artifact=lib/Linux_x86_64/rel/libnvidia-ngx-dlss.so.310.9.16
fetch() {
    local file="$1" digest="$2" url="$3"
    if [[ -s "$file" ]] && echo "$digest  $file" |sha256sum --status -c -; then return; fi
    mkdir -p "$(dirname "$file")"
    curl -fsSL --retry 3 "$url" -o "$file.part"
    echo "$digest  $file.part" |sha256sum -c -
    mv "$file.part" "$file"
}
fetch "$godot.tgz" 74132e9628bb6ca0875109f10db5ac919b7e458b35d532f09e26a3194146021d \
    https://codeload.github.com/godotengine/godot/tar.gz/refs/tags/4.8-stable
while read -r hash path; do
    fetch "sdk/$path" "$hash" "https://raw.githubusercontent.com/NVIDIA/DLSS/$ngx/$path"
done <"$recipe/ngx.sha256"
(cd sdk && sha256sum --status -c "$recipe/ngx.sha256")

if [[ ! -d "$godot" ]]; then tar xzf "$godot.tgz"; fi
cd "$godot"
for part in godot-4.8.patch effects-4.8.patch; do
    if ! patch --reverse --dry-run --force -s -p1 <"$recipe/$part" >/dev/null 2>&1; then
        patch --forward --batch -p1 <"$recipe/$part"
    fi
done
mkdir -p thirdparty/ngx
cp ../sdk/include/*.h ../sdk/lib/Linux_x86_64/libnvsdk_ngx.a thirdparty/ngx/
cp "$recipe"/basement_dlss.{cpp,h} "$recipe"/basement_taa.h drivers/vulkan/
cp "$recipe"/basement_taa.glsl servers/rendering/renderer_rd/shaders/effects/
if [[ ${1:-} == --prepare-only ]]; then exit 0; fi

scons platform=linuxbsd target=template_release arch=x86_64 use_llvm=yes linker=lld \
    use_static_cpp=yes lto=none optimize=speed accesskit=no -j"${JOBS:-6}"
mkdir -p "$root/.work/runtime/linux"
dest=$root/.work/runtime/linux
cp bin/godot.linuxbsd.template_release.x86_64.llvm "$dest/linux_release.x86_64.new"
mv -f "$dest/linux_release.x86_64.new" "$dest/linux_release.x86_64"
install -m 644 "../sdk/$artifact" "$dest/libnvidia-ngx-dlss.so"
install -m 644 ../sdk/LICENSE.txt "$dest/NVIDIA-RTX-SDK-LICENSE.txt"
(cd "$dest" && sha256sum linux_release.x86_64 libnvidia-ngx-dlss.so NVIDIA-RTX-SDK-LICENSE.txt >runtime.sha256)
(cd "$recipe" && sha256sum basement_dlss.{cpp,h} basement_taa.{glsl,h} godot-4.8.patch effects-4.8.patch ngx.sha256 >"$dest/sources.sha256")
echo "Ready: $dest"

