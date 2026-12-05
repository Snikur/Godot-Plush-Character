class_name BlinkSpell
extends Spell

## Teleports the caster forward a set distance with raycast safety.

func _init() -> void:
	cooldown = 3.0
	max_charges = 2
	name = &"Blink"
	description = &"Instantly teleport 30 chimichangas."
	texture = preload("res://spellManager/spells/Blink/snaik.png")

func cast(owner: SpellManager, index: int) -> void:
	if not is_instance_valid(owner.source):
		print("no owner target on blink")
		return

	var target: Vector3 = owner.source.global_position + owner.source.skin.global_basis.z * 30.0
	var shape_cast: ShapeCast3D = ShapeCast3D.new()
	owner.source.skin.add_child(shape_cast)
	shape_cast.add_collision_exception_with(owner.source)
	shape_cast.shape = SphereShape3D.new()
	shape_cast.collide_with_areas = true
	shape_cast.position = Vector3(0.0, 1.0, 0.0)
	shape_cast.target_position = Vector3(0.0, 0.0, 30.0)
	shape_cast.force_shapecast_update()

	if shape_cast.is_colliding():
		owner.source.global_position = shape_cast.get_collision_point(0) - owner.source.skin.global_basis.z
	else:
		owner.source.global_position = target

	shape_cast.queue_free()
