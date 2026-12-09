class_name Projectile
extends Area3D

@onready var vfx: Node3D = $vfx
@onready var sync: SyncTransform = $SyncTransform
@onready var collision_shape: CollisionShape3D = $CollisionShape3D

var data: ProjectileData = null
var velocity: Vector3 = Vector3.ZERO
var hit_count: int = 0
var hit_bodies: Array[Node3D] = []
var ticks: int = 0
var _caster_id: int = -1

## Called by SpawnProjectileEffect or ProjectileSpell to configure this projectile.
func setup(projectile_data: ProjectileData, caster_id: int = -1) -> void:
	data = projectile_data
	_caster_id = caster_id
	if data:
		if data.vfx_scene:
			var vfx_node: Node3D = data.vfx_scene.instantiate()
			vfx.add_child(vfx_node)

## Set velocity from a direction (called after spawn to orient the projectile).
func set_velocity_from_direction(direction: Vector3) -> void:
	if data:
		velocity = direction.normalized() * data.speed

func _ready() -> void:
	# Register this projectile with SpellManager so RPCs can target it.
	var manager: SpellManager = _find_spell_manager()
	if manager:
		var index: int = int(name)
		manager.register_projectile(index, self)

	if multiplayer.is_server():
		sync.tick.connect(func(amount: int) -> void:
			if amount > 50:
				request_delete()
		)
		body_entered.connect(_on_body_entered)
		set_physics_process(true)
	else:
		# Client: disable physics/collision, rely on sync RPCs for movement
		set_physics_process(false)
		collision_shape.disabled = true

func _physics_process(delta: float) -> void:
	if data == null:
		return

	# Apply arc gravity if configured
	if data.arc_gravity > 0:
		velocity.y -= data.arc_gravity * delta

	# Move projectile
	global_position += velocity * delta

	# Face movement direction
	if velocity.length() > 0.1:
		var look_target: Vector3 = global_position + velocity
		vfx.look_at(look_target, Vector3.UP)

	# Destroy if fallen too far below ground
	if global_position.y < -50:
		_destroy(global_position)

func _on_body_entered(body: Node3D) -> void:
	# Guard: ignore if already queued for deletion (can happen if multiple bodies
	# are entered in the same frame or after _destroy was called from _physics_process)
	if is_queued_for_deletion():
		return

	if body is Enemy and not hit_bodies.has(body):
		hit_bodies.append(body)
		var damage_dealt: float = data.damage if data else 10.0
		# Direct call: projectile collisions only process on the server (client
		# copies have physics disabled). The server queues the change and
		# replicates health via change_health.rpc.
		body.combat.request_change(-int(damage_dealt))
		hit_count += 1

		# Spawn hit VFX
		_spawn_hit_vfx(body.global_position)

		# Check pierce: 0 = stop on first hit, N = allow N additional hits
		if data.pierce_count <= 0 or hit_count >= data.pierce_count:
			_destroy()

func _destroy(at_position: Vector3 = Vector3.ZERO) -> void:
	# Guard: prevent double-destruction
	if is_queued_for_deletion():
		return

	# AoE damage on impact (scaffolding)
	if data and data.aoe_radius > 0:
		_apply_aoe_damage()

	# Spawn impact VFX at current position (use passed position to avoid
	# accessing global_position after queue_free in request_delete)
	var spawn_pos: Vector3 = at_position if at_position != Vector3.ZERO else global_position
	_spawn_hit_vfx(spawn_pos)

	request_delete()

func _spawn_hit_vfx(at_position: Vector3) -> void:
	# Guard: do not spawn VFX if the projectile has left the scene tree
	if not is_inside_tree():
		return

	# Simple impact particles using the existing VFX as a burst
	if data and data.vfx_scene:
		var impact_vfx: Node3D = data.vfx_scene.instantiate()
		# add_child BEFORE global_position: the global-transform setter requires
		# tree membership, else the engine rejects it and the VFX lands at origin.
		get_parent().add_child(impact_vfx)
		impact_vfx.global_position = at_position
		# Auto-remove after 1 second
		var timer: Timer = Timer.new()
		timer.wait_time = 1.0
		timer.one_shot = true
		timer.timeout.connect(func() -> void:
			if is_instance_valid(impact_vfx):
				impact_vfx.queue_free()
			timer.queue_free()
		)
		get_parent().add_child(timer)
		timer.start()

func request_delete() -> void:
	var manager: SpellManager = _find_spell_manager()
	if manager:
		manager.request_projectile_delete(int(name))

func _apply_aoe_damage() -> void:
	if data == null:
		return

	var space_state: PhysicsDirectSpaceState3D = get_world_3d().direct_space_state
	var params: PhysicsShapeQueryParameters3D = PhysicsShapeQueryParameters3D.new()
	var shape: SphereShape3D = SphereShape3D.new()
	shape.radius = data.aoe_radius
	params.shape = shape
	params.position = global_position
	params.collision_mask = 1  # Adjust to match enemy layer

	var results: Array = space_state.intersect_shape(params)
	for result in results:
		var collider: Node3D = result.collider as Node3D
		if collider is Enemy and not hit_bodies.has(collider):
			hit_bodies.append(collider)
			collider.combat.request_change(-int(data.damage))

## Walk up to find the SpellManager ancestor.
func _find_spell_manager() -> SpellManager:
	var node: Node = self
	while node:
		if node is SpellManager:
			return node
		node = node.get_parent()
	return null
