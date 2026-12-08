class_name SpawnProjectileEffect
extends SpellEffect

## Spawns a projectile at the caster's position, aimed in the caster's forward direction.
## The projectile scene is expected to have a ProjectileData resource or accept one.

@export var effect_target: TargetType = TargetType.TARGET
@export var projectile_scene: PackedScene = null
@export var vfx_scene: PackedScene = null

func apply(params: Dictionary) -> void:
	var caster: Node3D = params.get("caster", null)
	var owner: Node = params.get("owner", null)
	var index: int = params.get("index", 0)
	var projectile_data: Resource = params.get("projectile_data", null)
	var direction: Vector3 = params.get("direction", Vector3.FORWARD)

	if caster == null or owner == null or projectile_scene == null:
		return

	var projectile: Projectile = projectile_scene.instantiate()
	# Name BEFORE add_child: Projectile._ready() self-registers with the
	# SpellManager using int(name) as the sync index.
	projectile.name = str(index)
	owner.add_child(projectile)
	projectile.top_level = true

	# Set up projectile data
	var data: ProjectileData = projectile_data as ProjectileData
	if data == null:
		data = ProjectileData.new()
		data.speed = 25.0
		data.damage = 10.0
		if vfx_scene:
			data.vfx_scene = vfx_scene
	projectile.setup(data, caster.id if caster.has_method("get_id") else -1)

	# Position and direction
	projectile.global_rotation.y = caster.global_rotation.y
	projectile.global_position = caster.global_position
	projectile.set_velocity_from_direction(direction)

func get_network_data() -> Dictionary:
	var data: Dictionary = super.get_network_data()
	data["projectile_scene_path"] = str(projectile_scene.resource_path) if projectile_scene else ""
	data["vfx_scene_path"] = str(vfx_scene.resource_path) if vfx_scene else ""
	data["target_type"] = effect_target
	return data
