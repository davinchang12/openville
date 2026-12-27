#!/bin/bash
# The game's engine with its patch, for this machine and without a screen: to run the tests with.
set -eo pipefail
out=$(realpath -m "$1"); patch=$(realpath tools/web_engine.patch)
eval "$(sed -n '/^GODOT=/p;/^GODOT_SHA256=/p;/^SCONS=/p;/^unused=(/,/zip)$/p' tools/build_template.sh)"
options=(platform=linuxbsd target=template_release optimize=speed lto=none disable_path_overrides=no debug_symbols=no
	x11=no wayland=no vulkan=no opengl3=no alsa=no pulseaudio=no dbus=no fontconfig=no udev=no speechd=no touch=no
	disable_physics_2d=yes disable_navigation_2d=yes disable_navigation_3d=yes disable_xr=yes)
for module in "${unused[@]}"; do options+=("module_${module}_enabled=no"); done
work=$(mktemp -d); cd "$work"
python3 -m venv scons; echo "$SCONS" > scons.txt
scons/bin/pip install -q --only-binary :all: --require-hashes -r scons.txt
curl -sSfL -o godot.tar.xz "https://github.com/godotengine/godot/releases/download/$GODOT/godot-$GODOT.tar.xz"
echo "$GODOT_SHA256  godot.tar.xz" | sha256sum -c -
tar xf godot.tar.xz; cd "godot-$GODOT"
[ "$2" != patched ] || patch -p1 --fuzz=0 < "$patch"
sed -i 's/env.AppendUnique(LINKFLAGS=\["-s"\])/pass/' SConstruct
../scons/bin/scons -j"$(nproc)" progress=no warnings=no "${options[@]}"
ls -la bin; cp bin/godot.linuxbsd.template_release.x86_64 "$out"
