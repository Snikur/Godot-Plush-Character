class_name InventorySlot
extends TextureButton

var inventory: Inventory
var amount: int = 1

@export var inventory_item: ItemResource = null

@onready var amount_label: Label = $MarginContainer/AmountLabel

func _ready() -> void:
	assert(amount <= inventory_item.max_stack, "Reduce the amount to below or equal the max stack")
	amount_label.text = str(amount)
	self.mouse_entered.connect(_mouse_entered)
	self.mouse_exited.connect(_mouse_exited)
	self.gui_input.connect(_on_gui_input)

func _mouse_entered() -> void:
	Tooltip.set_tooltip(inventory_item)

func _mouse_exited() -> void:
	if Tooltip.get_item() == inventory_item:
		Tooltip.set_tooltip(null)

## Right-click is the primary slot interaction: equippable items equip into
## their slot; everything else runs its on-use actions (consumables).
func _on_gui_input(event: InputEvent) -> void:
	var mb: InputEventMouseButton = event as InputEventMouseButton
	if mb != null and mb.pressed and mb.button_index == MOUSE_BUTTON_RIGHT:
		_on_right_click()
		accept_event()

func _on_right_click() -> void:
	if inventory_item == null or inventory == null:
		return
	var player: Player = inventory.parent
	if player == null or player.equipment == null:
		return
	if inventory_item.equipment_slot != &"":
		player.equipment.equip(inventory_item.equipment_slot, inventory_item)
	elif not inventory_item.actions.is_empty():
		# Consume only when an action actually did something: a no-op (missing
		# metadata, no player) must not burn a potion unit.
		var any_applied: bool = false
		for action in inventory_item.actions:
			if action != null and action.on_use(inventory, inventory_item):
				any_applied = true
		if any_applied:
			inventory.consume_slot(self)

func set_amount(value: int) -> void:
	amount = value
	amount_label.text = str(amount)
