#!/usr/bin/env bash
# Пакуем готовый экспорт из build/house и build/windows в два отдельных ZIP.
set -euo pipefail
cd "$(dirname "$0")/.."
version=$(sed -n 's/^config\/version="\([0-9]*\)"$/\1/p' project.godot)
test -n "$version"
dest=$PWD/build
mkdir -p "$dest"
temp=$(mktemp -d "$dest/package.XXXXXXXX")
trap 'rm -rf -- "$temp"' EXIT
for platform in Linux Windows; do
    name="Basement-House-$platform-$version"
    target="$temp/$name"
    mkdir "$target"
    if [[ $platform == Linux ]]; then
        from=build/house
        files=(Basement.x86_64 libviscera.linux.x86_64.so)
        if [[ -s "$from/libnvidia-ngx-dlss.so" ]]; then
            files+=(libnvidia-ngx-dlss.so NVIDIA-RTX-SDK-LICENSE.txt override.cfg)
        fi
    else
        from=build/windows
        files=(Basement.exe libviscera.windows.x86_64.dll)
    fi
    grep -q "^$version " "$from/VERSION"
    cmp "native/bin/${files[1]}" "$from/${files[1]}"
    files+=(README.md ЗАПУСК.txt VERSION SOURCES.md GODOT-CPP-LICENSE.md
            GODOT-LICENSES.txt JetBrainsMono-OFL.txt Rubik-OFL.txt model-credits.txt
            docs/house.md)
    if [[ -e "$from/docs/performance.md" ]]; then
        files+=(docs/performance.md docs/media/22-comparison.png docs/media/22-frame-times.html)
    fi
    if [[ -e "$from/docs/media/51-compare.html" ]]; then
        files+=(docs/media/51-compare.html ui/fonts/JetBrainsMono-Medium.ttf ui/fonts/Rubik.ttf)
        for img in "$from"/docs/media/51-*.png; do files+=("${img#"$from/"}"); done
    fi
    for file in "${files[@]}"; do
        test -s "$from/$file"
        mkdir -p "$target/$(dirname "$file")"
        cp -p "$from/$file" "$target/$file"
    done
    (cd "$temp" && zip -q -6 -r "$name.zip" "$name" && unzip -tq "$name.zip")
    mv "$temp/$name.zip" "$dest/$name.zip"
    (cd "$dest" && sha256sum "$name.zip" >"$name.zip.sha256")
done
