## ManaComponent
## Manages mana resources.
## Pure logic — no scene nodes.

class_name ManaComponent
extends RefCounted

signal mana_changed(value: int)

var max_mana: int = 100
var mana: int = 100

func _init() -> void:
	pass

func modify_mana(amount: int) -> void:
	mana = clamp(mana + amount, 0, max_mana)
	mana_changed.emit(mana)

func sync_mana(value: int) -> void:
	mana = value
	mana_changed.emit(mana)
