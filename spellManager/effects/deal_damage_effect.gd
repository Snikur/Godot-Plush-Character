class_name DealDamageEffect
extends SpellEffect

## Deals damage to a target's combat component.

@export var effect_target: TargetType = TargetType.TARGET
@export var damage: float = 10.0

func apply(params: Dictionary) -> void:
	var target: Node3D = params.get("target", null)
	if target == null:
		return

	if target is Enemy:
		target.combat.request_change(-damage)
	elif target.has_method("take_damage"):
		target.take_damage(damage)

func get_network_data() -> Dictionary:
	var data: Dictionary = super.get_network_data()
	data["damage"] = damage
	data["target_type"] = effect_target
	return data
