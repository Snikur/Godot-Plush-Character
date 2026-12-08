class_name SyncTransform
extends Node3D

## Handles interpolation of a projectile's position on the client side.
## RPCs are defined on SpellManager (stable path); this node only does the interpolation work.

@onready var parent: Node3D = get_parent()

var tween: Tween
var ticks: int = 0

signal tick(amount: int)

func _ready() -> void:
	if not parent is Projectile:
		await MM.connected
	if multiplayer.is_server():
		MM.tick.connect(_tick)

func _tick() -> void:
	# Emit position to SpellManager so it can broadcast via RPC (stable path).
	var manager: SpellManager = get_spell_manager()
	if manager:
		var proj: Projectile = parent as Projectile
		var index: int = int(proj.name) if proj else -1
		manager.sync_projectile_state_rpc.rpc(index, parent.global_position)
	ticks += 1
	tick.emit(ticks)

## Called by SpellManager RPC to interpolate this projectile's position on clients.
func update_position(new_position: Vector3) -> void:
	# Server uses physics for movement — skip interpolation
	if multiplayer.is_server():
		return
	if tween:
		tween.kill()
	tween = create_tween()
	tween.set_process_mode(Tween.TWEEN_PROCESS_PHYSICS)
	tween.tween_property(parent, "global_position", new_position, 0.1).from_current()

## Called by SpellManager RPC to delete the projectile on all peers.
func delete_projectile() -> void:
	parent.queue_free()

## Walk up to find the SpellManager ancestor.
func get_spell_manager() -> SpellManager:
	var node: Node = self
	while node:
		if node is SpellManager:
			return node
		node = node.get_parent()
	return null
