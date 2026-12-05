## InteractionLabel
## Floating label above an NPC/interactable.
## Shown when player is in range, hidden when out of range.

class_name InteractionLabel
extends Label3D

@export var prompt_text: String = "Press E to interact"

func _ready() -> void:
	text = prompt_text
	visible = false
