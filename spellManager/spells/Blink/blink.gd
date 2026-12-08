class_name BlinkSpell
extends Spell

## Teleports the caster forward a set distance with raycast safety.

func _init() -> void:
	cooldown = 3.0
	max_charges = 2
	run_on_owner = true
	name = &"Blink"
	description = &"Instantly teleport 30 chimichangas."
	texture = preload("res://spellManager/spells/Blink/snaik.png")

func cast(owner: SpellManager, index: int) -> void:
	if not is_instance_valid(owner.source):
		push_warning("Blink: no owner source")
		return

	var skin: Node3D = owner.source.skin
	var shape_cast := ShapeCast3D.new()
	# Configure shape + sweep BEFORE entering the tree: ShapeCast3D auto-casts
	# every physics frame once in-tree, so a node left with a null shape (e.g. if
	# an earlier line errored) would spam "Null reference to shape" each frame.
	shape_cast.shape = SphereShape3D.new()
	shape_cast.collide_with_areas = true
	shape_cast.position = Vector3(0.0, 1.0, 0.0)
	shape_cast.target_position = Vector3(0.0, 0.0, 30.0)
	owner.source.skin.add_child(shape_cast)
	# ShapeCast3D is NOT a CollisionObject3D — exclude the caster with
	# add_exception(); add_collision_exception_with() does not exist on it.
	shape_cast.add_exception(owner.source)
	shape_cast.force_shapecast_update()

	if shape_cast.is_colliding():
		owner.source.global_position = shape_cast.get_collision_point(0) - skin.global_basis.z
	else:
		owner.source.global_position = owner.source.global_position + skin.global_basis.z * 30.0
	shape_cast.queue_free()
