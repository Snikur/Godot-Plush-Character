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

## Remove the slot holding this item (equip moves items out of the bag).
## remove_child first so get_child_count() drops immediately — queue_free()
## alone would keep the slot counted until the frame ends.
func remove_item(item: ItemResource) -> bool:
	for child in grid.get_children():
		var slot := child as InventorySlot
		if slot != null and slot.inventory_item == item:
			grid.remove_child(slot)
			slot.queue_free()
			return true
	return false

## True when the bag has a free slot (unequip needs somewhere to put items).
func has_space() -> bool:
	return grid.get_child_count() < MAX_SLOTS

## Consume one unit from a slot; free the slot when the stack empties.
func consume_slot(slot: InventorySlot) -> void:
	slot.set_amount(slot.amount - 1)
	if slot.amount <= 0:
		grid.remove_child(slot)
		slot.queue_free()
