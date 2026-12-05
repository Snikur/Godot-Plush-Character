class_name Inventory
extends Node3D

@export var slot_scene: PackedScene
@onready var grid: GridContainer = $CanvasLayer/PanelContainer/MarginContainer/GridContainer
@onready var parent: Player = get_parent()
@onready var combat: CombatComponent = parent.combat

const MAX_SLOTS: int = 16

func add_item(item: ItemResource, amount: int) -> bool:
	if grid.get_child_count() >= MAX_SLOTS:
		return false

	var new_slot: InventorySlot = slot_scene.instantiate()
	new_slot.inventory_item = item
	new_slot.inventory = self
	new_slot.amount = amount
	grid.add_child(new_slot)

	# Report item collection to QuestManager for collect objectives
	QuestManager.report_item_collected(item)

	return true
