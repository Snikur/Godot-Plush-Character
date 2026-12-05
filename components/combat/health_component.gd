## HealthComponent
## Manages health, damage processing, threat tracking, and death.
## Pure logic — no scene nodes.

class_name HealthComponent
extends RefCounted

signal died
signal health_changed(value: int)

var max_health: int = 100
var health: int = 100
var changes_received: Dictionary = {}
var threat: Dictionary = {}
var evading: bool = false

func _init() -> void:
	pass

func request_change(value: int, sender_id: int) -> void:
	if evading:
		return
	if health == 0:
		changes_received.clear()
	if changes_received.has(sender_id):
		changes_received[sender_id].append(value)
	else:
		changes_received[sender_id] = [value]

func process_changes() -> int:
	if changes_received.size() == 0:
		return health

	var new_health: int = health
	for key in changes_received.keys():
		for change in changes_received[key]:
			threat[key] = threat.get(key, 0) + abs(change)
			new_health = max(min(new_health + change, max_health), 0)
		changes_received[key] = []

	health = new_health
	health_changed.emit(health)
	return health

func die() -> void:
	threat.clear()
	changes_received.clear()
	health = 0
	health_changed.emit(health)
	died.emit()

func reset() -> void:
	changes_received.clear()
	threat.clear()

func sync_health(value: int) -> void:
	health = value
	health_changed.emit(health)
