class_name Spell
extends SpellResource

## Base class for all castable spells.
## Extends SpellResource (metadata) and adds casting logic + effect composition.
## Concrete spells override cast() and activate() for custom behavior,
## or rely on the @export effects array for data-driven composition.

@export_group("Effects")
@export var effects: Array[SpellEffect]

@export_group("Channeling")
## Channel duration in seconds; 0 = instant-cast spell. Channel spells pulse
## damage around the caster on a schedule — the runtime lives in SpellManager
## (server-authoritative), not in cast(). Effective pulse count = pulse_count
## + Buffs.get_buff_stat(caster, &"channel_ticks"); effective duration is
## divided by the cast_speed buff total (haste). Both snapshot at channel
## start — buffs applied mid-channel take effect on the next cast.
@export var channel_duration: float = 0.0
## Pulses per full channel, evenly spaced INCLUDING both endpoints (3 pulses
## over 2.0s fire at 0s, 1.0s, 2.0s elapsed). Interval = duration/(count-1).
@export var pulse_count: int = 3
## Damage per pulse, applied to every Enemy within pulse_radius (server-side).
@export var pulse_damage: int = 10
@export var pulse_radius: float = 5.0

## Sanity cap: stacked metadata modifiers can never explode the pulse loop.
const MAX_CHANNEL_PULSES: int = 32

## True when this spell channels (channel_duration > 0). Channel spells are
## server-executed like projectiles — they never run_on_owner.
func is_channel_spell() -> bool:
	return channel_duration > 0.0

## Pure snapshot of channel parameters — the single source of truth shared by
## SpellManager._start_channel() and tests/channel_test.gd, so the headless
## suite exercises the real formula instead of a copy.
## pulses = pulse_count + tick_bonus clamped to [1, MAX_CHANNEL_PULSES];
## duration = channel_duration / (1 + haste); interval = duration/(pulses-1)
## (0 when a single pulse). Endpoints included: t_k = k * interval.
static func channel_snapshot(pulse_count: int, channel_duration: float, tick_bonus: float, haste: float) -> Dictionary:
	var pulses: int = clampi(pulse_count + int(tick_bonus), 1, MAX_CHANNEL_PULSES)
	var duration: float = channel_duration / maxf(1.0 + haste, 0.01)
	var interval: float = duration / float(pulses - 1) if pulses > 1 else 0.0
	return {"pulses": pulses, "duration": duration, "interval": interval}

## If true, this spell's cast() runs on the caster's owner peer rather than the
## server — use for effects that mutate owner-simulated player state (teleports,
## movement). Projectile spells always execute on the server regardless.
@export var run_on_owner: bool = false

## Override in subclasses or use the effects array.
## Server-executed by default; run_on_owner spells execute here on the owner peer.
func cast(owner: SpellManager, index: int) -> void:
	if effects.is_empty():
		return

	var direction: Vector3 = owner.source.skin.global_basis.z if owner.source else Vector3.FORWARD
	var params: Dictionary = {
		"caster": owner.source,
		"target": owner.target,
		"owner": owner,
		"index": index,
		"direction": direction,
		"origin": owner.source.global_position if owner.source else Vector3.ZERO
	}

	for effect in effects:
		if effect:
			effect.apply(params)

## Override in subclasses for toggle-on behavior.
func activate(owner: SpellManager) -> void:
	is_activated = true

## Serialize all effects for network replication.
func get_network_data() -> Dictionary:
	var effect_data: Array[Dictionary] = []
	for effect in effects:
		if effect:
			effect_data.append(effect.get_network_data())
	return {
		"spell_name": name,
		"effects": effect_data
	}
