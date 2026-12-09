class_name GroundState
extends Node3D

@export var state_path: NodePath

var target_angle: float = 0.0
var movement_input: Vector2 = Vector2.ZERO
var auto_run_input: Vector2 = Vector2.ZERO
var is_running: bool = true
var is_autorunning: bool = false
## One-shot guard so the NaN velocity containment in state_physics_process()
## warns once per player instead of spamming every physics frame while the
## corruption persists.
var _nan_containment_warned: bool = false

@onready var parent: Player = get_parent()
@onready var coyote_timer: Timer = $CoyoteJump
@onready var state: AtomicState = get_node(state_path)
@onready var current_max_speed: float = parent.run_speed

func _ready() -> void:
	state.state_physics_processing.connect(state_physics_process)

func state_physics_process(delta: float) -> void:
	movement_input = Input.get_vector(&"left", &"right", &"up", &"down").rotated(-parent.camera.global_rotation.y)

	if Input.is_action_just_pressed(&"auto_run"):
		is_autorunning = not is_autorunning
		if movement_input == Vector2.ZERO:
			auto_run_input = Vector2(0.0, -1.0).rotated(-parent.camera.global_rotation.y)
		else:
			auto_run_input = movement_input

	if is_autorunning:
		if movement_input == Vector2.ZERO:
			movement_input = auto_run_input
		else:
			is_autorunning = false

	if Input.is_action_just_pressed(&"run"):
		is_running = not is_running

	var vel_2d: Vector2 = Vector2(parent.velocity.x, parent.velocity.z)
	if movement_input != Vector2.ZERO:
		if parent.is_on_floor():
			parent.transition_to(Player.AnimationState.RUN if is_running else Player.AnimationState.WALK)
		vel_2d += movement_input * parent.acceleration * delta
		var desired_max_speed: float = ((parent.run_speed if is_running else parent.base_speed) * parent.speed_modifier)
		current_max_speed = desired_max_speed  # TODO: do some magic here
		vel_2d = vel_2d.limit_length(current_max_speed)
		parent.velocity.x = vel_2d.x
		parent.velocity.z = vel_2d.y
		target_angle = -movement_input.orthogonal().angle()  # TODO: fix 0.15 radians off center
	else:
		if parent.is_on_floor():
			parent.velocity.x = 0.0
			parent.velocity.z = 0.0
		else:
			parent.velocity.x = vel_2d.x
			parent.velocity.z = vel_2d.y

	if Input.is_action_pressed(&"aim"):
		target_angle = parent.camera.global_rotation.y + PI

	if parent.is_on_floor() or coyote_timer.time_left > 0.0:
		if Input.is_action_just_pressed(&"jump"):
			coyote_timer.stop()
			parent.transition_to(Player.AnimationState.JUMP)
			parent.velocity.y = -parent.jump_velocity

			var jump_particles: GPUParticles3D = parent.JumpParticlesScene.instantiate()
			add_sibling(jump_particles)
			jump_particles.global_transform = global_transform

			do_squash_and_stretch(1.2, 0.1)

	var gravity: float = parent.jump_gravity if parent.velocity.y > 0.0 else parent.fall_gravity
	parent.velocity.y -= gravity * delta

	var in_the_air: bool = not parent.is_on_floor()
	var was_on_floor: bool = parent.is_on_floor()

	var previous_y_vel: float = parent.velocity.y

	parent.velocity = parent.velocity.limit_length(parent.fall_gravity)
	# Containment: a NaN velocity — from a NaN speed_modifier, camera yaw, or
	# movement input upstream — would corrupt global_position through
	# move_and_slide and cascade into every normalize() that reads it (e.g. the
	# enemy chase direction). Drop it instead of integrating it, and sanitize
	# the captured landing sample so _on_hit_floor() never integrates NaN into
	# the impact audio.
	if not parent.velocity.is_finite():
		if not _nan_containment_warned:
			_nan_containment_warned = true
			push_warning("GroundState: contained non-finite velocity — check speed_modifier, camera yaw, or movement input sources")
		parent.velocity = Vector3.ZERO
		previous_y_vel = 0.0
	parent.move_and_slide()

	if not parent.is_on_floor() and was_on_floor and not Input.is_action_just_pressed(&"jump"):
		parent.transition_to(Player.AnimationState.FALL)
		coyote_timer.start()

	if parent.is_on_floor() and in_the_air:
		_on_hit_floor(previous_y_vel)

	if parent.velocity.is_equal_approx(Vector3.ZERO) and parent.is_on_floor():
		parent.transition_to(Player.AnimationState.IDLE)

	parent.visual_root.rotation.y = rotate_toward(parent.visual_root.rotation.y, target_angle, 6.0 * delta)

func _on_hit_floor(y_vel: float) -> void:
	y_vel = clamp(abs(y_vel), 0.0, parent.fall_gravity)
	var floor_impact_percent: float = y_vel / parent.fall_gravity
	parent.impact_audio.volume_db = linear_to_db(remap(floor_impact_percent, 0.0, 1.0, 0.5, 2.0))
	parent.impact_audio.play()
	var land_particles: GPUParticles3D = parent.LandParticlesScene.instantiate()
	add_sibling(land_particles)
	land_particles.global_transform = global_transform
	do_squash_and_stretch(0.7, 0.08)

func do_squash_and_stretch(value: float, timing: float = 0.1) -> void:
	var t: Tween = create_tween()
	t.set_ease(Tween.EASE_OUT)
	t.tween_property(parent.skin, "squash_and_stretch", value, timing)
	t.tween_property(parent.skin, "squash_and_stretch", 1.0, timing * 1.8)
