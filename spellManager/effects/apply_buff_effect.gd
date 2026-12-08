class_name ApplyBuffEffect
extends SpellEffect

## Applies a buff or debuff to the caster or target through the Buffs registry.
## The registry tracks duration/stacks, replicates to the relevant peer (owner
## for players, server for enemies), and feeds the buff UI.
## NOTE: spell effects execute on the server — keep spells using this effect
## server-executed (run_on_owner = false).
## To add a new buff type: extend BuffRegistry._apply_stat() and the target's
## stat properties.

@export var effect_target: TargetType = TargetType.CASTER
@export var buff_type: StringName = &"speed"
@export var amount: float = 2.0
@export var duration: float = 2.0
@export var is_debuff: bool = false

func apply(params: Dictionary) -> void:
	var target: Node = params.get("caster", null)
	if effect_target == TargetType.TARGET:
		target = params.get("target", null)
	if target == null:
		return
	Buffs.apply_buff(target, buff_type, amount, duration, is_debuff)

func get_network_data() -> Dictionary:
	var data: Dictionary = super.get_network_data()
	data["buff_type"] = buff_type
	data["amount"] = amount
	data["duration"] = duration
	data["target_type"] = effect_target
	data["is_debuff"] = is_debuff
	return data
