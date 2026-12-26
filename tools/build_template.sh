#!/bin/bash
# Builds Godot's web export template from the official source.
#   tools/build_template.sh <out.zip> [more options for scons]
set -eo pipefail
out=$1; shift
GODOT=4.7.2-stable
GODOT_SHA=a18ce0ccec3ecc40b0dd6c4f5132ca934e9fb7c2979717940ff32aee1eb35481
EMSDK=4.0.20  # what the official template is built with
EMSDK_COMMIT=e4fe26ef59168ff44f4c23c466e497bf60b3411e
work=$(mktemp -d)
cd "$work"
curl -sSfL -o godot.tar.xz "https://github.com/godotengine/godot/releases/download/$GODOT/godot-$GODOT.tar.xz"
echo "$GODOT_SHA  godot.tar.xz" | sha256sum -c -
tar xf godot.tar.xz
git -c advice.detachedHead=false clone -q --depth=1 --branch "$EMSDK" https://github.com/emscripten-core/emsdk
test "$(git -C emsdk rev-parse HEAD)" = "$EMSDK_COMMIT"
emsdk/emsdk install "$EMSDK" > /dev/null
emsdk/emsdk activate "$EMSDK" > /dev/null
source emsdk/emsdk_env.sh > /dev/null 2>&1; command -v emcc
emcc --version | head -1
cd "godot-$GODOT"
scons -j"$(nproc)" progress=no warnings=no platform=web target=template_release threads=no production=yes "$@"
ls -l bin
cp bin/godot.web.template_release.wasm32.nothreads.zip "$out"
