# Exports every arm of $ARMS (name=commit:change) to build/<name>.
set -e
here=$PWD
for arm in $ARMS; do
  name=${arm%%=*}; rest=${arm#*=}; ref=${rest%%:*}; change=${rest#*:}
  git worktree add -q --detach "../$name" "${ref%%+*}"
  case "$ref" in *+*) git -C "../$name" -c user.name=scout -c user.email=scout@localhost merge -q --no-edit "${ref#*+}";; esac
  cp tests/pace.gd tests/pace.tscn "../$name/tests/"
  cd "../$name"
  if [ "$change" = spans ]; then python3 "$here/tests/scout_patch.py" "$here/tests/scout_spans.gd.txt"; fi
  case "$change" in base|top) python3 "$here/tests/scout_patch.py" "$here/tests/scout_spans.gd.txt" "$change";; esac
  sed -i 's#^run/main_scene=.*#run/main_scene="res://tests/pace.tscn"#' project.godot
  sed -i "s#tests/\*, ##; s#^progressive_web_app/enabled=true#progressive_web_app/enabled=false#" export_presets.cfg
  GODOT=~/godot-cache/godot timeout 600 sh tools/check_scripts.sh
  mkdir -p "$here/build/$name"
  for time in 1 2; do ~/godot-cache/godot --headless --path . --import > /dev/null || true; done
  ~/godot-cache/godot --headless --path . --export-release "Web" "$here/build/$name/index.html" > export.txt 2>&1 || { tail -40 export.txt; exit 1; }
  grep -iE "error" export.txt | head -20 || true
  cd "$here"
  test -f "build/$name/index.pck"
done
