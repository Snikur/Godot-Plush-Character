extends Node3D

## Buff/debuff UI. Renders the local player's active buffs (Buffs/Slot..Slot3)
## and debuffs (Debuffs/Slot..Slot4) from the Buffs registry mirror.
## Duration bars decay smoothly per frame; the registry emits buffs_changed on
## apply/refresh/expiry. Slot/label/bar references are cached once in _ready —
## nothing here re-resolves node paths per frame.

@onready var _player: Player = get_parent() as Player

var _buffs: Array[BuffInstance] = []
var _buff_slots: Array[TextureButton] = []
var _debuff_slots: Array[TextureButton] = []
var _buff_labels: Array[Label] = []
var _debuff_labels: Array[Label] = []
var _buff_bars: Array[TextureProgressBar] = []
var _debuff_bars: Array[TextureProgressBar] = []

## Friendly display names. Query-based types get per-type names; sources can
## override so the same effect from gear vs. a consumable reads differently.
const DISPLAY_NAMES: Dictionary = {
	&"speed": "Speed",
	&"cast_speed": "Haste",
	&"channel_ticks": "Arcane Channeling",
}
const SOURCE_DISPLAY_NAMES: Dictionary = {
	&"gear_arcane_gloves": "Arcane Gloves",
	&"potion_arcane_channeling": "Arcane Channeling",
}

func _ready() -> void:
	Buffs.buffs_changed.connect(_on_buffs_changed)
	if _player != null:
		Buffs.register_local_player(_player)
	_cache_rows()
	_render()
	set_process(false)

func _on_buffs_changed(player_id: int, buffs: Array[BuffInstance]) -> void:
	if _player == null or player_id != _player.id:
		return
	_buffs = buffs.duplicate()
	_render()

func _cache_rows() -> void:
	_buff_slots = [
		$CanvasLayer/PanelContainer/MarginContainer/Stack/Buffs/Slot,
		$CanvasLayer/PanelContainer/MarginContainer/Stack/Buffs/Slot2,
		$CanvasLayer/PanelContainer/MarginContainer/Stack/Buffs/Slot3,
	]
	_debuff_slots = [
		$CanvasLayer/PanelContainer/MarginContainer/Stack/Debuffs/Slot,
		$CanvasLayer/PanelContainer/MarginContainer/Stack/Debuffs/Slot2,
		$CanvasLayer/PanelContainer/MarginContainer/Stack/Debuffs/Slot3,
		$CanvasLayer/PanelContainer/MarginContainer/Stack/Debuffs/Slot4,
	]
	_cache_row_widgets(_buff_slots, _buff_labels, _buff_bars)
	_cache_row_widgets(_debuff_slots, _debuff_labels, _debuff_bars)

func _cache_row_widgets(slots: Array, labels: Array, bars: Array) -> void:
	for slot in slots:
		bars.append(slot.get_node_or_null("Duration") as TextureProgressBar)
		var label: Label = Label.new()
		label.name = "BuffLabel"
		# Anchor to the slot rect so labels track the button once layout runs
		# (a fixed size set here would pre-date the first layout pass).
		label.set_anchors_preset(Control.PRESET_FULL_RECT)
		label.offset_left = 4.0
		label.offset_top = 4.0
		label.offset_right = -4.0
		label.offset_bottom = -4.0
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		label.add_theme_font_size_override("font_size", 10)
		slot.add_child(label)
		labels.append(label)

func _render() -> void:
	var buffs: Array[BuffInstance] = []
	var debuffs: Array[BuffInstance] = []
	for inst in _buffs:
		if inst.is_debuff:
			debuffs.append(inst)
		else:
			buffs.append(inst)
	_render_row(_buff_slots, _buff_labels, _buff_bars, buffs)
	_render_row(_debuff_slots, _debuff_labels, _debuff_bars, debuffs)
	set_process(not _buffs.is_empty())

func _render_row(slots: Array, labels: Array, bars: Array, insts: Array) -> void:
	for i in slots.size():
		var slot: Control = slots[i]
		if i >= insts.size():
			slot.visible = false
			continue
		var inst: BuffInstance = insts[i]
		slot.visible = true
		if i < bars.size() and bars[i] != null:
			var bar: TextureProgressBar = bars[i]
			# Permanent buffs (duration <= 0) render a full bar.
			var frac: float = 1.0 if inst.duration <= 0.0 else clampf(1.0 - _elapsed(inst) / maxf(inst.duration, 0.001), 0.0, 1.0)
			bar.value = frac * 100.0
		if i < labels.size():
			var stacks_text: String = " x%d" % inst.stacks if inst.stacks > 1 else ""
			labels[i].text = "%s%s" % [_display_name(inst), stacks_text]

func _elapsed(inst: BuffInstance) -> float:
	return float(Time.get_ticks_msec() - inst.started_at_ms) / 1000.0

## Friendly buff name: source-specific names win (gear vs. consumable read
## differently), then per-type names, then the raw type capitalized.
func _display_name(inst: BuffInstance) -> String:
	if inst.source != &"" and SOURCE_DISPLAY_NAMES.has(inst.source):
		return str(SOURCE_DISPLAY_NAMES[inst.source])
	if DISPLAY_NAMES.has(inst.buff_type):
		return str(DISPLAY_NAMES[inst.buff_type])
	return str(inst.buff_type).capitalize()

func _process(_delta: float) -> void:
	# Smooth bar decay between registry events; stop once everything expired
	var any_active: bool = false
	for inst in _buffs:
		if inst.duration <= 0.0 or Time.get_ticks_msec() - inst.started_at_ms < int(inst.duration * 1000.0):
			any_active = true
			break
	_render()
	if not any_active:
		set_process(false)
