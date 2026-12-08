class_name TeleportEffect
extends SpellEffect

## Teleports a target (usually the caster) to a position.
## Supports raycast safety check to avoid teleporting into walls.

@export var effect_target: TargetType = TargetType.CASTER
@export var distance: float = 30.0
@export var use_raycast_safety: bool = true

func apply(params: Dictionary) -> void:
	var caster: Player = params.get("caster", null)
	if caster == null:
		return

	var direction: Vector3 = params.get("direction", caster.skin.global_basis.z)
	var target_pos: Vector3 = params.get("target_position", null)

	if target_pos == null:
		target_pos = caster.global_position + direction * distance

	if use_raycast_safety and target_pos != null:
		var shape_cast := ShapeCast3D.new()
		# Configure shape + sweep BEFORE entering the tree (null-shape rationale
		# as in BlinkSpell.cast).
		shape_cast.shape = SphereShape3D.new()
		shape_cast.collide_with_areas = true
		shape_cast.position = Vector3(0.0, 1.0, 0.0)
		shape_cast.target_position = (target_pos - caster.global_position)
		caster.skin.add_child(shape_cast)
		# ShapeCast3D is NOT a CollisionObject3D — exclude the caster with
		# add_exception(); add_collision_exception_with() does not exist on it.
		shape_cast.add_exception(caster)
		shape_cast.force_shapecast_update()

		if shape_cast.is_colliding():
			target_pos = shape_cast.get_collision_point(0) - caster.skin.global_basis.z

		shape_cast.queue_free()

	caster.global_position = target_pos

func get_network_data() -> Dictionary:
	var data: Dictionary = super.get_network_data()
	data["distance"] = distance
	data["use_raycast_safety"] = use_raycast_safety
	data["target_type"] = effect_target
	return data
