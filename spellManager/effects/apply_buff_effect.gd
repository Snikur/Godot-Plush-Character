class_name ApplyBuffEffect
extends SpellEffect

## Applies a temporary modifier to the caster or target.
## Currently supports speed_modifier; extend for other stats.

enum BuffType {
	SPEED,
	## Extend for: HEALTH_REGEN, DAMAGE_MULTIPLIER, etc.
}

@export var effect_target: TargetType = TargetType.CASTER
@export var buff_type: BuffType = BuffType.SPEED
@export var amount: float = 2.0
@export var duration: float = 2.0

func apply(params: Dictionary) -> void:
	var target: Node = params.get("caster", null)
	if effect_target == TargetType.TARGET:
		target = params.get("target", null)
	if target == null:
		return

	if target is Player:
		match buff_type:
			BuffType.SPEED:
				target.speed_modifier += amount
				target.get_tree().create_timer(duration).timeout.connect(func() -> void:
					target.speed_modifier -= amount
				)

func get_network_data() -> Dictionary:
	var data: Dictionary = super.get_network_data()
	data["buff_type"] = buff_type
	data["amount"] = amount
	data["duration"] = duration
	data["target_type"] = effect_target
	return data
