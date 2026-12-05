## PlayerSync
## Handles position/rotation interpolation for remote players.
## Pure logic — no RPCs. RPCs stay on Player for correct node path routing.

class_name PlayerSync
extends Node

var tween: Tween

func _init() -> void:
	name = &"Sync"

func interpolate_to(player: Player, new_position: Vector3, new_rotation: Vector3) -> void:
	if tween:
		tween.kill()
	tween = create_tween()
	tween.set_process_mode(Tween.TWEEN_PROCESS_PHYSICS)
	tween.tween_property(player, "global_position", new_position, 0.1).from_current()
	tween.parallel().tween_property(player.visual_root, "rotation", new_rotation, 0.1).from_current()
