class_name SpellManager
extends Node3D

## Server-authoritative spell casting manager.
## Clients send cast requests; server validates, executes, and broadcasts.

var target: Enemy = null
var source: Player = null

var spell_index: int = -1

@onready var action_bar: HBoxContainer = $UI/ActionBar

## All owned spells (polymorphic — Spell, ProjectileSpell, BlinkSpell, etc.)
var spells: Array[Spell] = []

## Tracks spawned projectiles by index for RPC cleanup
var _active_projectiles: Dictionary = {}

## Global cooldown (GCD) — blocks all spell casts while active
var gcd: float = 1.0:
	set(value):
		gcd = value
		if _gcd_timer:
			_gcd_timer.wait_time = value
var _gcd_timer: Timer = null
var _gcd_active: bool = false

func _ready() -> void:
	_gcd_timer = Timer.new()
	_gcd_timer.name = "GCDTimer"
	_gcd_timer.wait_time = gcd
	_gcd_timer.one_shot = true
	_gcd_timer.timeout.connect(_on_gcd_timer_timeout)
	add_child(_gcd_timer)

func _on_gcd_timer_timeout() -> void:
	_gcd_active = false

func is_gcd_active() -> bool:
	return _gcd_active

func add_spell(new_spell: Spell) -> void:
	spells.append(new_spell)
	action_bar.add_spell(new_spell)

## Client calls this to request a cast. Server executes and broadcasts.
@rpc("any_peer", "reliable", "call_local")
func cast_spell(spell_idx: int, spell_data: Dictionary) -> void:
	print("[SpellManager] cast_spell RPC: idx=%d, is_server=%s, sender=%d" % [spell_idx, str(multiplayer.is_server()), multiplayer.get_remote_sender_id()])

	if multiplayer.is_server():
		# Server: validate and execute
		_execute_spell(spell_idx, spell_data)
	else:
		# Client: only process if this is a remote broadcast from the server
		# (skip when call_local fires on the client that initiated the cast)
		var sender_id: int = multiplayer.get_remote_sender_id()
		if sender_id > 0:
			print("[SpellManager] cast_spell RPC: remote cast received, idx=%d" % spell_idx)
			_on_spell_cast_remote(spell_idx, spell_data)

## Called locally by the player to start a cast request.
func request_cast(spell_idx: int) -> void:
	print("[SpellManager] request_cast(%d), spells.size=%d" % [spell_idx, spells.size()])
	if spell_idx < 0 or spell_idx >= spells.size():
		print("[SpellManager] Blocked: invalid index")
		return

	# Block if global cooldown is active
	if _gcd_active:
		print("[SpellManager] Blocked: GCD active")
		return

	var spell: Spell = spells[spell_idx]
	if spell == null:
		print("[SpellManager] Blocked: spell is null at index %d" % spell_idx)
		return

	# Check charges
	if spell.charges <= 0:
		print("[SpellManager] Blocked: no charges left (charges=%d)" % spell.charges)
		return

	print("[SpellManager] Casting %s, charges=%d" % [spell.name, spell.charges])
	# Decrement charges locally for immediate feedback
	if spell.max_charges > 1:
		spell.charges -= 1

	# Send cast request to server (broadcasts to all peers)
	var network_data: Dictionary = spell.get_network_data() if spell is Spell else {}
	network_data["spell_idx"] = spell_idx
	# Start local GCD immediately for responsiveness
	_start_gcd()
	cast_spell.rpc(spell_idx, network_data)

func _execute_spell(spell_idx: int, _spell_data: Dictionary) -> void:
	print("[SpellManager] _execute_spell: idx=%d, spells.size=%d" % [spell_idx, spells.size()])
	if spell_idx < 0 or spell_idx >= spells.size():
		print("[SpellManager] _execute_spell: blocked — invalid index")
		return

	# Enforce server-side GCD (skip when sender is local — client GCD already enforced)
	var _sender: int = multiplayer.get_remote_sender_id()
	if _gcd_active and _sender != multiplayer.get_unique_id():
		print("[SpellManager] _execute_spell: blocked — GCD active")
		return

	var spell: Spell = spells[spell_idx]
	if spell == null:
		print("[SpellManager] _execute_spell: blocked — spell is null")
		return

	print("[SpellManager] _execute_spell: executing %s (class=%s)" % [spell.name, spell.get_class()])
	# Increment spell_index BEFORE spawning so server projectile name matches sync RPC index
	var proj_index: int = get_next_spell_index()
	# Execute the spell's effects (server-authoritative)
	spell.cast(self, proj_index)

	# Start server-side GCD
	_start_gcd()

	# Broadcast result to all peers (excluding sender — sender already has the projectile)
	var network_data: Dictionary = _spell_data.duplicate()
	network_data["origin_position"] = source.global_position if source else Vector3.ZERO
	network_data["origin_rotation"] = source.skin.global_rotation.y if source else 0.0
	network_data["caster_id"] = source.id if source else -1
	network_data["spell_index"] = proj_index
	network_data["direction"] = source.skin.global_basis.z if source else Vector3.FORWARD
	# Broadcast to ALL peers (including sender). Client-side check (sender_id > 0)
	# ensures each peer only spawns once from the server's broadcast.
	var peer_ids: PackedInt32Array = multiplayer.get_peers()
	for peer_id in peer_ids:
		cast_spell.rpc_id(peer_id, spell_idx, network_data)

func _on_spell_cast_remote(spell_idx: int, spell_data: Dictionary) -> void:
	## Spawn projectile on client so sync RPCs have a target node.
	if spell_idx >= 0 and spell_idx < spells.size():
		var spell: Spell = spells[spell_idx]
		if spell is ProjectileSpell:
			var proj_spell: ProjectileSpell = spell
			if proj_spell.spell_scene:
				var projectile: Projectile = proj_spell.spell_scene.instantiate()
				add_child(projectile)
				projectile.top_level = true
				# Use the server's spell_index so projectile name matches sync RPC index
				var proj_index: int = spell_data.get("spell_index", spell_idx)
				projectile.name = str(proj_index)
				projectile.global_position = spell_data.get("origin_position", global_position)

				# Set up projectile data with VFX for client-side visuals
				var client_data: ProjectileData = ProjectileData.new()
				if proj_spell.projectile_data:
					client_data.vfx_scene = proj_spell.projectile_data.vfx_scene
					client_data.speed = proj_spell.projectile_data.speed
					client_data.arc_gravity = proj_spell.projectile_data.arc_gravity
				elif proj_spell.vfx_scene:
					client_data.vfx_scene = proj_spell.vfx_scene

				projectile.setup(client_data, spell_data.get("caster_id", -1))

				# Set initial rotation and velocity direction from server data
				if "origin_rotation" in spell_data:
					projectile.global_rotation.y = spell_data["origin_rotation"]
				var direction: Vector3 = spell_data.get("direction", Vector3.FORWARD)
				projectile.set_velocity_from_direction(direction)

				# Start client-side GCD
				_start_gcd()

## Get the next unique spell index for tracking projectiles.
func get_next_spell_index() -> int:
	spell_index += 1
	return spell_index

## Register a spawned projectile so SpellManager can manage its lifecycle via RPCs.
func register_projectile(index: int, projectile: Node3D) -> void:
	_active_projectiles[index] = projectile

## Called by a projectile to request deletion via RPC (stable path on SpellManager).
@rpc("authority", "reliable", "call_local")
func delete_projectile_rpc(index: int) -> void:
	if _active_projectiles.has(index):
		var proj: Node3D = _active_projectiles[index]
		if is_instance_valid(proj):
			var sync_node: SyncTransform = proj.get_node_or_null("SyncTransform") as SyncTransform
			if sync_node:
				sync_node.delete_projectile()
		_active_projectiles.erase(index)

func request_projectile_delete(index: int) -> void:
	if multiplayer.is_server():
		delete_projectile_rpc.rpc(index)

## Start the global cooldown timer.
func _start_gcd() -> void:
	_gcd_active = true
	if _gcd_timer:
		_gcd_timer.start()

## RPC: Server broadcasts projectile position to all peers.
## Defined here (SpellManager) so the node path is stable across all peers.
@rpc("authority", "unreliable_ordered", "call_remote")
func sync_projectile_state_rpc(index: int, new_position: Vector3) -> void:
	if _active_projectiles.has(index):
		var proj: Node3D = _active_projectiles[index]
		if is_instance_valid(proj):
			var sync_node: SyncTransform = proj.get_node_or_null("SyncTransform") as SyncTransform
			if sync_node:
				sync_node.update_position(new_position)
