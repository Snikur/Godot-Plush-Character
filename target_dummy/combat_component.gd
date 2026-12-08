class_name CombatComponent
extends Node3D

## CombatComponent — Aggregates Health, Mana, and Experience components.
## Keeps RPCs on this node for multiplayer routing.
## Delegates all logic to sub-components.

signal died
signal health_changed(change: int)

@onready var status_label: Label3D = $Status

var health: HealthComponent
var mana: ManaComponent
var experience: ExperienceComponent

func _ready() -> void:
	health = HealthComponent.new()
	mana = ManaComponent.new()
	experience = ExperienceComponent.new()

	health.health_changed.connect(func(_value: int) -> void: update_label())
	health.died.connect(func() -> void: died.emit())

	if not get_parent() is Player:  # TODO: hacky solution
		await MM.connected

	_apply_stats()
	update_label()

	if multiplayer.is_server():
		print("connect slow tick from ", get_parent().name)
		MM.slow_tick.connect(_handle_changes)

func _apply_stats() -> void:
	health.max_health = experience.get_health_from_stats()
	health.health = health.max_health

## --- Health delegation ---

@rpc("authority", "reliable", "call_local")
func change_health(value: int) -> void:
	health.sync_health(value)
	update_label()

## Damage magnitude sanity cap — reject absurd single requests.
const MAX_REQUEST_DELTA: int = 500

@rpc("any_peer", "reliable", "call_local")
func request_change(value: int) -> void:
	# Damage is only processed server-side (slow_tick -> _handle_changes).
	if not multiplayer.is_server():
		return
	var sender_id: int = multiplayer.get_remote_sender_id()
	# Only accept changes from a known player peer (or the server itself, 0).
	if sender_id != 0 and not _is_player_peer(sender_id):
		return
	if abs(value) > MAX_REQUEST_DELTA:
		push_warning("request_change rejected: magnitude %d exceeds cap" % value)
		return
	health.request_change(value, sender_id)
	prints(get_parent().name, "changes for id", sender_id, health.changes_received.get(sender_id, []))

func _is_player_peer(id: int) -> bool:
	for player in MM.list_of_players:
		if player.id == id:
			return true
	return false

@rpc("authority", "reliable", "call_local")
func die() -> void:
	prints(get_parent().name, "died")
	health.die()

func reset() -> void:
	health.reset()

## --- Experience delegation ---

func add_experience_points(points: int) -> void:
	experience.add_experience_points(points)
	_apply_stats()
	update_label()

## --- Networking ---

func _handle_changes() -> void:
	var new_health: int = health.process_changes()
	if new_health == 0:
		change_health.rpc(new_health)
		die.rpc()
	else:
		change_health.rpc(new_health)
		health.changes_received.clear()
	#print("threat table: ", health.threat)

## --- UI ---

func update_label() -> void:
	status_label.text = "HP: " + str(health.health) + "/" + str(health.max_health)
	status_label.text += "\nMANA: " + str(mana.mana) + "/" + str(mana.max_mana)
	status_label.text += "\nLevel: " + str(experience.level)
