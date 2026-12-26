# sh scout_mods.sh <mod>, in the folder of the game: a change for one arm
set -e
case $1 in
  -) ;;
  step30)
    sed -i 's#^common/physics_ticks_per_second=60#common/physics_ticks_per_second=30#' project.godot
    sed -i 's#int(seconds \* 60.0)#int(seconds * 30.0)#; s#pace / 60.0#pace / 30.0#' tests/pace.gd
    grep -q "physics_ticks_per_second=30" project.godot; grep -q "seconds \* 30.0" tests/pace.gd ;;
  empty400)  # what being called costs: 400 nodes with a script that does nothing
    cat > core/scout_empty.gd <<'GD'
extends Node


func _process(_delta: float) -> void:
	pass
GD
    sed -i 's#^\t_run.call_deferred()#\tfor i in 400:\n\t\tvar idle := Node.new()\n\t\tidle.set_script(load("res://core/scout_empty.gd"))\n\t\tadd_child(idle)\n\t_run.call_deferred()#' tests/pace.gd
    grep -q "for i in 400" tests/pace.gd ;;
  *) echo "no such change: $1"; exit 1 ;;
esac
