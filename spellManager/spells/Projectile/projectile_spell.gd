class_name ProjectileSpell
extends Spell

## Spell that spawns a projectile.
## Configure via ProjectileData resource (speed, damage, arc, pierce, AoE).

@export var projectile_data: ProjectileData = null

func cast(owner: SpellManager, index: int) -> void:
	if spell_scene == null:
		print("[ProjectileSpell] Blocked: spell_scene is null")
		return

	var projectile: Projectile = spell_scene.instantiate()
	owner.add_child(projectile)
	projectile.top_level = true

	# Configure projectile with its data
	var data: ProjectileData = projectile_data
	if data == null:
		print("[ProjectileSpell] Warning: projectile_data is null, using defaults")
		data = ProjectileData.new()
		data.speed = 25.0
		data.damage = 15.0
		data.arc_gravity = 9.8
		if vfx_scene:
			data.vfx_scene = vfx_scene
	projectile.setup(data, owner.source.id if owner.source else -1)

	# Position at caster's position
	projectile.global_position = owner.global_position

	# Set velocity from caster's forward direction
	if owner.source:
		var forward: Vector3 = owner.source.skin.global_basis.z
		projectile.set_velocity_from_direction(forward)
		# Also set initial rotation to face forward
		projectile.global_rotation.y = owner.source.skin.global_rotation.y

	projectile.name = str(index)
	# Register with SpellManager so sync RPCs can find this projectile
	owner.register_projectile(index, projectile)
	print("[ProjectileSpell] Projectile %d spawned at %s, velocity=%s" % [index, str(projectile.global_position), str(projectile.velocity)])
