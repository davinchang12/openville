# Exports every arm of $ARMS (name=commit:template:change) to build/<name>.
set -e
ROUTE='{"arriving": 3.0, "standing": 10.0, "walking": 14.0, "driving": 26.0, "chase": 24.0}'
here=$PWD
for arm in $ARMS; do
  name=${arm%%=*}; rest=${arm#*=}; ref=${rest%%:*}; rest=${rest#*:}; template=${rest%%:*}; change=${rest#*:}
  git worktree add -q --detach "../$name" "$ref"
  cp tests/pace.gd tests/pace.tscn "../$name/tests/"
  cd "../$name"
  sed -i "s#^const ROUTE := .*#const ROUTE := $ROUTE#" tests/pace.gd
  sed -i 's#^run/main_scene=.*#run/main_scene="res://tests/pace.tscn"#' project.godot
  sed -i "s#tests/\*, ##; s#^progressive_web_app/enabled=true#progressive_web_app/enabled=false#; s#^custom_template/release=.*#custom_template/release=\"$here/templates/template-$template/web_nothreads_release.zip\"#" export_presets.cfg
  sh "$here/tests/scout_mods.sh" "$change"
  GODOT=~/godot-cache/godot timeout 400 sh tools/check_scripts.sh
  mkdir -p "$here/build/$name"
  for time in 1 2; do ~/godot-cache/godot --headless --path . --import > /dev/null || true; done
  ~/godot-cache/godot --headless --path . --export-release "Web" "$here/build/$name/index.html" > /dev/null
  cd "$here"
  test -f "build/$name/index.pck"
  ls -l "build/$name/index.wasm"
done
