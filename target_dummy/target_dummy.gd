class_name Enemy
extends CharacterBody3D

@onready var aggro_area: Area3D = $AggroArea
@onready var spawn_position: Vector3 = global_position
@onready var combat: CombatComponent = $CombatComponent
@onready var swing_timer: Timer = $SwingTimer
@onready var last_hit_timer: Timer = $LastHitTimer

var target: Player

## Multiplied into movement speed; modified by speed buffs/debuffs (Buffs registry).
var speed_modifier: float = 1.0

func _ready() -> void:
	await MM.connected
	if multiplayer.is_server():
		aggro_area.body_entered.connect(func(body: Node3D) -> void:
			if body is Player:
				if target == null:
					target = body
		)
		combat.died.connect(func() -> void:
			combat.health.evading = true
			combat.reset()
			# Report kill to QuestManager for kill objectives
			if multiplayer.is_server():
				_quest_report_kill()
		)
		last_hit_timer.timeout.connect(func() -> void:
			combat.health.evading = true
			combat.reset()
		)
		combat.health_changed.connect(func(_change: int) -> void:
			last_hit_timer.start()
		)
	else:
		set_physics_process(false)
		$AggroArea/CollisionShape3D.disabled = true

func _physics_process(delta: float) -> void:
	if is_queued_for_deletion():
		return

	if target and not combat.health.evading:
		var to_target: Vector3 = target.global_position - global_position
		# Containment: a corrupted (NaN/inf) position — degenerate collision or
		# bad network sync — makes this direction non-finite. Godot 4.7's
		# normalized() warns on non-finite input (falling back to zero), so the
		# explicit guard keeps that fallback intentional; the length check also
		# covers exact overlap, where normalized() returns zero without warning.
		velocity = (to_target.normalized() if to_target.is_finite() and to_target.length_squared() > 0.0 else Vector3.ZERO) * speed_modifier
		if target.global_position.distance_to(global_position) < 2.0:
			if swing_timer.is_paused():
				swing_timer.set_paused(false)
			if swing_timer.time_left == 0:
				# Direct call: enemy physics runs on the server only; the server
				# queues the change and replicates health via change_health.rpc.
				target.combat.request_change(-45)
				swing_timer.start()
		else:
			swing_timer.set_paused(true)
	elif combat.health.evading:
		var to_spawn: Vector3 = spawn_position - global_position
		velocity = (to_spawn.normalized() if to_spawn.is_finite() and to_spawn.length_squared() > 0.0 else Vector3.ZERO) * speed_modifier
		if spawn_position.distance_to(global_position) < 1.0:
			combat.health.evading = false
			combat.request_change(combat.health.max_health)
	else:
		rotate_y(delta * 0.5)
		velocity = global_basis.z * 2.0 * speed_modifier

	velocity.y = -9.1
	rotation.y = atan2(velocity.x, velocity.z)
	move_and_slide()

func _quest_report_kill() -> void:
	"""Report this enemy's death to QuestManager for kill objectives."""
	QuestManager.report_kill("Enemy")
