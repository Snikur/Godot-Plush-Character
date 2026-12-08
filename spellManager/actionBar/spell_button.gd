class_name SpellTextureButton
extends TextureButton

@onready var cooldown: TextureProgressBar = $Cooldown
@onready var key: Label = $Key
@onready var time: Label = $Time
@onready var timer: Timer = $Timer
@onready var charges: Label = $Charges

var spell: SpellResource = null:
	set(value):
		spell = value
		_setup_spell_ui()

var change_key: String = "":
	set(value):
		change_key = value
		key.text = value

		shortcut = Shortcut.new()
		var input_key: InputEventKey = InputEventKey.new()
		input_key.keycode = value.unicode_at(0)

		shortcut.events = [input_key]

## Index of this slot in the SpellManager's spell list (0-based).
var slot_index: int = 0:
	set(value):
		slot_index = value

var _spell_manager: SpellManager = null

func _ready() -> void:
	change_key = "1"
	_find_spell_manager_deferred.call_deferred()
	timer.timeout.connect(_on_timer_timeout)
	self.pressed.connect(_on_pressed)
	set_process(false)

func _find_spell_manager_deferred() -> void:
	_spell_manager = _find_spell_manager()

func _setup_spell_ui() -> void:
	if spell == null:
		return

	texture_normal = spell.texture
	timer.wait_time = spell.cooldown
	cooldown.max_value = spell.cooldown

	if spell.max_charges > 1:
		charges.text = str(spell.charges)
		show_charges(true)
	else:
		show_charges(false)

func _process(_delta: float) -> void:
	time.text = str(int(ceil(timer.time_left)))
	cooldown.value = timer.time_left

func _on_pressed() -> void:
	print("[SpellButton] Pressed! spell=%s, slot_index=%d" % [spell.name if spell else "null", slot_index])
	if spell == null:
		print("[SpellButton] Blocked: no spell assigned")
		return

	# Block if cooldown timer is still running
	if timer.time_left > 0:
		print("[SpellButton] Blocked: cooldown active (%.1fs remaining)" % timer.time_left)
		return

	# Block if GCD is active
	if _spell_manager and _spell_manager.is_gcd_active():
		print("[SpellButton] Blocked: GCD active")
		return

	# Find the SpellManager parent to request the cast
	var _owner: SpellManager = _find_spell_manager()
	if _owner == null:
		print("[SpellButton] Blocked: SpellManager not found")
		return

	if spell.is_activate_spell and not spell.is_activated:
		print("[SpellButton] Activating toggle spell")
		_activate_spell(_owner)
	else:
		print("[SpellButton] Requesting cast for slot %d" % slot_index)
		_cast_spell()
		_owner.request_cast(slot_index)

		# Use the longer of spell cooldown or GCD
		var effective_cooldown: float = spell.cooldown
		if _spell_manager:
			effective_cooldown = maxf(effective_cooldown, _spell_manager.gcd)
		timer.wait_time = effective_cooldown
		cooldown.max_value = effective_cooldown
		cooldown.value = effective_cooldown
		timer.start()
		disabled = true

		if spell.charges <= 0:
			disabled = true

		set_process(true)

func _activate_spell(owner: SpellManager) -> void:
	# Let the spell record activation state (e.g. TimeTravel marks its position)
	spell.activate(owner)
	if spell.activated_texture:
		texture_normal = spell.activated_texture

func _cast_spell() -> void:
	spell.is_activated = false
	texture_normal = spell.texture

func _find_spell_manager() -> SpellManager:
	var node: Node = self
	while node:
		if node is SpellManager:
			return node as SpellManager
		node = node.get_parent()
	return null

func _on_timer_timeout() -> void:
	# Check if GCD is still active — if so, restart timer for remaining GCD time
	if _spell_manager and _spell_manager.is_gcd_active():
		var gcd_remaining: float = _spell_manager._gcd_timer.time_left
		if gcd_remaining > 0:
			timer.wait_time = gcd_remaining
			cooldown.value = gcd_remaining
			timer.start()
			return

	disabled = false
	time.text = ""
	cooldown.value = 0
	set_process(false)

	if spell and spell.max_charges > 1:
		if spell.charges < spell.max_charges:
			spell.charges += 1
			charges.text = str(spell.charges)
			if spell.charges < spell.max_charges:
				timer.start()
				set_process(true)

func show_charges(value: bool) -> void:
	charges.visible = value
