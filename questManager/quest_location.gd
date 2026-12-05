## QuestLocation
## Area3D that triggers visit objectives when the player enters.
## Attach to any world object that serves as a quest destination.

class_name QuestLocation
extends Area3D

@export var location_name: String = ""

var _visited: bool = false

func _ready() -> void:
	body_entered.connect(_on_body_entered)

func _on_body_entered(body: Node3D) -> void:
	if body is Player and not _visited:
		_visited = true
		QuestManager.report_visit(location_name)
