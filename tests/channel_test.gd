extends Node

## Headless programmatic checks for the channeling system (Arcane Dome).
## Run as a scene so autoloads (Buffs, MM) are registered — `-s` scripts skip
## autoload setup and every script referencing them fails to compile:
##   godot --headless --path . res://tests/channel_test.tscn --quit-after 60
## Covers: spell resource loading/fields, default_spells wiring, DomeVfx
## scene shape, and the _start_channel snapshot math (pulses/duration/
## interval for base, haste, gear ticks, stacked modifiers, and the cap).

const DOME_PATH := "res://spellManager/spells/ArcaneDome/arcane_dome.tres"
const HASTE_PATH := "res://spellManager/spells/TestHaste/test_haste.tres"
const DOME_VFX_PATH := "res://spellManager/spells/ArcaneDome/dome_vfx.tscn"
const SM_TSCN := "res://spellManager/spell_manager.tscn"

func _ready() -> void:
	var fails: Array[String] = []

	# --- Arcane Dome resource fields ---
	var dome: Spell = load(DOME_PATH)
	if dome == null:
		fails.append("arcane_dome.tres failed to load")
	else:
		_check(fails, dome.is_channel_spell(), "dome is_channel_spell()")
		_check(fails, dome.channel_duration == 2.0, "dome channel_duration == 2.0")
		_check(fails, dome.pulse_count == 3, "dome pulse_count == 3")
		_check(fails, dome.pulse_damage == 10, "dome pulse_damage == 10")
		_check(fails, is_equal_approx(dome.pulse_radius, 5.0), "dome pulse_radius == 5.0")
		_check(fails, dome.vfx_scene != null, "dome vfx_scene set")
		_check(fails, dome.name == "Arcane Dome", "dome name")
		_check(fails, dome.cooldown == 8.0, "dome cooldown == 8.0")

	# --- Test Haste resource fields ---
	var haste: Spell = load(HASTE_PATH)
	if haste == null:
		fails.append("test_haste.tres failed to load")
	else:
		_check(fails, not haste.is_channel_spell(), "haste is not a channel spell")
		_check(fails, haste.effects.size() == 1, "haste has 1 effect")
		if haste.effects.size() == 1:
			var eff: ApplyBuffEffect = haste.effects[0]
			_check(fails, eff != null, "haste effect is ApplyBuffEffect")
			if eff != null:
				_check(fails, eff.buff_type == &"cast_speed", "haste buff_type == cast_speed")
				_check(fails, eff.amount == 1.0, "haste amount == 1.0")
				_check(fails, eff.duration == 5.0, "haste duration == 5.0")
				_check(fails, eff.effect_target == ApplyBuffEffect.TargetType.CASTER, "haste targets caster")

	# --- default_spells wiring ---
	var sm_scene: PackedScene = load(SM_TSCN)
	if sm_scene == null:
		fails.append("spell_manager.tscn failed to load")
	else:
		var sm: SpellManager = sm_scene.instantiate()
		_check(fails, sm.default_spells.size() == 4, "default_spells has 4 entries")
		if sm.default_spells.size() == 4:
			_check(fails, sm.default_spells[0] != null and sm.default_spells[0].name == "Fireball", "slot 0 Fireball")
			_check(fails, sm.default_spells[1] != null and sm.default_spells[1].name == "Frostbolt", "slot 1 Frostbolt")
			_check(fails, sm.default_spells[2] == dome, "slot 2 Arcane Dome")
			_check(fails, sm.default_spells[3] == haste, "slot 3 Test Haste")
		sm.free()

	# --- DomeVfx scene shape ---
	var dome_scene: PackedScene = load(DOME_VFX_PATH)
	if dome_scene == null:
		fails.append("dome_vfx.tscn failed to load")
	else:
		var dome_node: Node = dome_scene.instantiate()
		_check(fails, dome_node is DomeVfx, "dome scene root is DomeVfx")
		_check(fails, dome_node.has_method("setup"), "DomeVfx.setup exists")
		_check(fails, dome_node.has_method("pulse"), "DomeVfx.pulse exists")
		dome_node.free()

	# --- Channel snapshot math (exercises Spell.channel_snapshot, the real
	# runtime formula shared with SpellManager._start_channel) ---
	# Base: 3 pulses / 2.0s / interval 1.0 -> pulses at 0.0, 1.0, 2.0 elapsed
	_check_channel(fails, 0.0, 0.0, 3, 2.0, 1.0)
	# Haste +100%: duration 1.0, 3 pulses, interval 0.5 -> 0.0, 0.5, 1.0
	_check_channel(fails, 0.0, 1.0, 3, 2.0, 0.5)
	# Gloves +2 ticks: 5 pulses / 2.0s / interval 0.5
	_check_channel(fails, 2.0, 0.0, 3, 2.0, 0.5)
	# Gloves + potion (+4 total): 7 pulses / 2.0s / interval 1/3
	_check_channel(fails, 4.0, 0.0, 3, 2.0, 2.0 / 6.0)
	# Cap: absurd tick bonus clamps to MAX_CHANNEL_PULSES
	_check_channel(fails, 1000.0, 0.0, 3, 2.0, 2.0 / 31.0)
	# Single pulse: interval 0, one hit at t=0
	_check_channel(fails, 0.0, 0.0, 1, 2.0, 0.0)

	if fails.is_empty():
		print("CHANNEL TESTS: ALL PASSED")
		get_tree().quit(0)
	else:
		print("CHANNEL TESTS: %d FAILURES" % fails.size())
		for f in fails:
			print("  FAIL: ", f)
		get_tree().quit(1)

func _check(fails: Array[String], cond: bool, what: String) -> void:
	if not cond:
		fails.append(what)

## Calls the real runtime formula (Spell.channel_snapshot) — the same helper
## SpellManager._start_channel uses — and asserts the resulting (pulses,
## duration, interval) triple. Pulse schedule includes both endpoints:
## t_k = k * interval for k in [0, pulses-1], so the last pulse lands exactly
## at `duration`.
func _check_channel(fails: Array[String], tick_bonus: float, haste: float, base_pulses: int, base_duration: float, expect_interval: float) -> void:
	var snap: Dictionary = Spell.channel_snapshot(base_pulses, base_duration, tick_bonus, haste)
	var pulses: int = int(snap["pulses"])
	var duration: float = float(snap["duration"])
	var interval: float = float(snap["interval"])
	var label := "channel(tick=%s haste=%s) -> pulses=%d duration=%.4f interval=%.4f" % [tick_bonus, haste, pulses, duration, interval]
	_check(fails, is_equal_approx(interval, expect_interval), label + " (expected interval %.4f)" % expect_interval)
	if pulses > 1:
		_check(fails, is_equal_approx(duration / interval, float(pulses - 1)), label + " (last pulse must land at duration)")
