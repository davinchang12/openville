#!/bin/bash
# Builds the engine of the browser version: Godot's web export template, from Godot's own source,
# for speed. The official one is built for size (-Os, platform/web/detect.py). And without
# the parts of the engine the game does not use, which makes up for most of what speed adds to
# the download. And with a few lines of our own (web_engine.patch). About half an hour on four cores;
# whoever changes this file or those lines builds it anew.
#   tools/build_template.sh <out.zip>
set -eo pipefail
out=$(realpath "$1")
patch=$(realpath "$(dirname "$0")/web_engine.patch")

GODOT=4.7.2-stable
GODOT_SHA256=a18ce0ccec3ecc40b0dd6c4f5132ca934e9fb7c2979717940ff32aee1eb35481
# What Godot's makers build theirs with.
EMSDK=4.0.20
EMSDK_COMMIT=e4fe26ef59168ff44f4c23c466e497bf60b3411e
SCONS="scons==4.10.1 --hash=sha256:bd9d1c52f908d874eba92a8c0c0a8dcf2ed9f3b88ab956d0fce1da479c4e7126"

# (lto=full instead of the thin one `production` picks needs more memory than GitHub's machines have.)
options=(platform=web target=template_release threads=no production=yes optimize=speed
	disable_physics_2d=yes disable_navigation_2d=yes disable_navigation_3d=yes disable_xr=yes)
unused=(astcenc basis_universal bcdec betsy bmp camera csg cvtt dds enet etcpak fbx glslang gltf
	godot_physics_2d gridmap hdr interactive_music jolt_physics jsonrpc ktx lightmapper_rd mbedtls
	mobile_vr multiplayer navigation_2d navigation_3d objectdb_profiler ogg openxr raycast tga theora
	tinyexr upnp vhacd visual_shader vorbis webrtc websocket webxr xatlas_unwrap zip)
for module in "${unused[@]}"; do options+=("module_${module}_enabled=no"); done

work=$(mktemp -d)
cd "$work"
python3 -m venv scons
echo "$SCONS" > scons.txt
scons/bin/pip install -q --only-binary :all: --require-hashes -r scons.txt
curl -sSfL -o godot.tar.xz "https://github.com/godotengine/godot/releases/download/$GODOT/godot-$GODOT.tar.xz"
echo "$GODOT_SHA256  godot.tar.xz" | sha256sum -c -
tar xf godot.tar.xz
git -c advice.detachedHead=false clone -q --depth=1 --branch "$EMSDK" https://github.com/emscripten-core/emsdk
test "$(git -C emsdk rev-parse HEAD)" = "$EMSDK_COMMIT"
emsdk/emsdk install "$EMSDK" > /dev/null
emsdk/emsdk activate "$EMSDK" > /dev/null
source emsdk/emsdk_env.sh > /dev/null 2>&1
cd "godot-$GODOT"
patch -p1 --fuzz=0 < "$patch"  # (where it does not fit, this ends here)
# (Scout only: the names of functions stay in, and nothing else is changed: -s would have the linker take them out.)
test "$(grep -c 'LINKFLAGS=\["-s"\]' SConstruct)" = 1
sed -i 's/LINKFLAGS=\["-s"\]/LINKFLAGS=["--profiling-funcs"]/' SConstruct
../scons/bin/scons -j"$(nproc)" progress=no warnings=no "${options[@]}"
cp bin/godot.web.template_release.wasm32.nothreads.zip "$out"
