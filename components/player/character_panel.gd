class_name CharacterPanel
extends CanvasLayer

## Rudimentary character/equipment UI, toggled with the "character" action.
## Built programmatically (same pattern as the Buffs UI) so player.tscn stays
## untouched. One row per equipment slot: right-click a filled slot to unequip
## the item back into the bag.

const SLOT_ICON_SIZE := Vector2(64, 64)

var _equipment: Equipment
var _slot_buttons: Dictionary = {}
var _slot_labels: Dictionary = {}
var _placeholder_icon: Texture2D = null

func _init(equipment: Equipment) -> void:
	_equipment = equipment

func _ready() -> void:
	layer = 10
	visible = false
	_build()
	_equipment.equipment_changed.connect(_refresh)
	_refresh()

func toggle() -> void:
	visible = not visible
	if visible:
		_refresh()

func _build() -> void:
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(center)

	var panel := PanelContainer.new()
	center.add_child(panel)

	var margin := MarginContainer.new()
	for side in ["margin_left", "margin_right", "margin_top", "margin_bottom"]:
		margin.add_theme_constant_override(side, 16)
	panel.add_child(margin)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 12)
	margin.add_child(vbox)

	var title := Label.new()
	title.text = "Character"
	title.add_theme_font_size_override("font_size", 24)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vbox.add_child(title)

	for slot in Equipment.SLOTS:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 12)
		vbox.add_child(row)

		var btn := TextureButton.new()
		btn.custom_minimum_size = SLOT_ICON_SIZE
		btn.texture_normal = _get_placeholder_icon()
		btn.tooltip_text = "Right-click to unequip"
		btn.gui_input.connect(_on_slot_gui_input.bind(slot))
		row.add_child(btn)

		var lbl := Label.new()
		lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		lbl.custom_minimum_size = Vector2(160, 0)
		row.add_child(lbl)

		_slot_buttons[slot] = btn
		_slot_labels[slot] = lbl

func _on_slot_gui_input(event: InputEvent, slot: StringName) -> void:
	var mb: InputEventMouseButton = event as InputEventMouseButton
	if mb != null and mb.pressed and mb.button_index == MOUSE_BUTTON_RIGHT:
		_equipment.unequip(slot)
		# CanvasLayer has no accept_event(); consume at the viewport so the
		# right-click never reaches _unhandled_input (mouse button 2 = "aim").
		get_viewport().set_input_as_handled()

func _refresh() -> void:
	for slot in _slot_buttons:
		var btn: TextureButton = _slot_buttons[slot]
		var lbl: Label = _slot_labels[slot]
		var item: ItemResource = _equipment.equipped.get(slot)
		if item != null:
			if item.icon != null:
				btn.texture_normal = item.icon
			lbl.text = "%s: %s" % [str(slot).capitalize(), item.item_name]
		else:
			btn.texture_normal = _get_placeholder_icon()
			lbl.text = "%s: (empty)" % str(slot).capitalize()

func _get_placeholder_icon() -> Texture2D:
	if _placeholder_icon == null:
		_placeholder_icon = load("res://icon.svg")
	return _placeholder_icon
