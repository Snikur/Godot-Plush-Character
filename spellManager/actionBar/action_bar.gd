extends HBoxContainer

@onready var spellbook_grid: GridContainer = %SpellGridContainer

var slots: Array[SpellTextureButton]

## GCD state for the bar: a slot filled by add_spell() while the GCD is up
## must receive the in-flight sweep too, or it looks pressable but is
## silently blocked by is_gcd_active().
var _gcd_active: bool = false
var _gcd_duration: float = 0.0

func _ready() -> void:
	init.call_deferred()

func init() -> void:
	slots = []
	for child in get_children():
		if child is SpellTextureButton:
			slots.append(child as SpellTextureButton)

	# Assign key bindings and slot indices
	for i in slots.size():
		slots[i].change_key = str(i + 1)
		slots[i].slot_index = i

	# Fill slots + spellbook from the SpellManager's registered spells (the
	# source of truth). Registration lives in SpellManager._ready/add_spell —
	# this node is UI-only and is freed on remote puppets, so it never registers.
	var _owner: SpellManager = get_parent().get_parent()
	if _owner is SpellManager:
		# Surface the GCD across every slot: when any spell triggers it, all
		# buttons show the sweep so the player sees the whole bar locked.
		_owner.gcd_started.connect(_on_gcd_started)
		_owner.gcd_ended.connect(_on_gcd_ended)
		for i in slots.size():
			if i < _owner.spells.size():
				slots[i].spell = _owner.spells[i]
				spellbook_grid.add_spell(_owner.spells[i])

func add_spell(new_spell: Spell) -> void:
	for slot in slots:
		if slot.spell == null:
			slot.spell = new_spell
			spellbook_grid.add_spell(new_spell)
			if _gcd_active:
				slot.show_gcd(_gcd_duration)
			break

## Update a slot's charge counter. SpellManager calls this when the server
## pushes an authoritative charge count (consume/regen) for a spell.
func update_charge_display(spell_idx: int, charges: int) -> void:
	if spell_idx < 0 or spell_idx >= slots.size():
		return
	slots[spell_idx].set_charges_display(charges)

## GCD broadcast. Deferred one frame: a button casting in this same frame
## starts its own cooldown right after request_cast() returns, so by idle
## time its timer.time_left > 0 and show_gcd() skips it — the GCD sweep and
## the spell-cooldown sweep never fight over the same Cooldown bar.
func _on_gcd_started(duration: float) -> void:
	_gcd_active = true
	_gcd_duration = duration
	_apply_gcd.call_deferred(duration)

func _apply_gcd(duration: float) -> void:
	for slot in slots:
		if is_instance_valid(slot):
			slot.show_gcd(duration)

func _on_gcd_ended() -> void:
	_gcd_active = false
	for slot in slots:
		if is_instance_valid(slot):
			slot.hide_gcd()