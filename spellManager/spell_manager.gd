class_name SpellManager
extends Node3D

## Server-authoritative spell casting manager.
## Clients send cast requests; the server validates (ownership, GCD, cooldown,
## charges), executes, and broadcasts. Spells marked run_on_owner execute their
## cast() on the caster's owner peer instead — required for effects that mutate
## owner-simulated player state (teleports, movement), because the server only
## relays positions and does not simulate remote players.

var target: Enemy = null
var source: Player = null

## Multiplayer id of the player who owns this SpellManager. Set by Player._ready().
## Cast requests from any other peer are rejected.
var owner_id: int = -1

var spell_index: int = -1

@onready var action_bar: HBoxContainer = $UI/ActionBar

## All owned spells (polymorphic — Spell, ProjectileSpell, BlinkSpell, etc.)
var spells: Array[Spell] = []

## Default spells, registered deterministically in _ready() on every peer
## (including server-side puppets that free their UI), so cast validation never
## depends on UI nodes being alive. The action bar reads `spells` to fill slots.
@export var default_spells: Array[Spell]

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

## Server-authoritative per-spell validation state, keyed by spell index.
## Multi-charge counts are seeded from the pristine `max_charges` — never from
## the mutable `spell.charges`, which request_cast and the action bar mutate
## for UI feedback (and which .tres sharing makes unreliable across peers).
## Spells with max_charges <= 1 have no charge tracking; cooldown gates them.
var _spell_charges: Dictionary = {}
var _cooldown_timers: Dictionary = {}
var _charge_regen_timers: Dictionary = {}

func _ready() -> void:
	_gcd_timer = Timer.new()
	_gcd_timer.name = "GCDTimer"
	_gcd_timer.wait_time = gcd
	_gcd_timer.one_shot = true
	_gcd_timer.timeout.connect(_on_gcd_timer_timeout)
	add_child(_gcd_timer)
	# Register defaults synchronously so every peer — including UI-less puppets —
	# has the same base spell list for server-side cast validation.
	for spell in default_spells:
		if spell != null:
			spells.append(spell)

func _on_gcd_timer_timeout() -> void:
	_gcd_active = false

func is_gcd_active() -> bool:
	return _gcd_active

## Single registration path: append once, then refresh the action bar UI only if
## it is alive (remote puppets free their UI, so the UI update is best-effort).
func add_spell(new_spell: Spell) -> void:
	if new_spell == null:
		return
	spells.append(new_spell)
	if is_instance_valid(action_bar):
		action_bar.add_spell(new_spell)

## Client -> server: the owner reports picking up the world pickup named
## `pickup_name`. The RPC lands on this player's server-side puppet (same node
## path), which resolves the spell from the shared map scene and registers it,
## so the server can validate the owner's casts by spell index.
@rpc("any_peer", "reliable")
func report_pickup(pickup_name: String) -> void:
	if not multiplayer.is_server():
		return
	# Only the SpellManager's owner may report their own pickups.
	if multiplayer.get_remote_sender_id() != owner_id:
		return
	var spell_res: Spell = _find_world_spell_by_pickup(pickup_name)
	if spell_res == null:
		push_warning("SpellManager: could not resolve pickup '%s' for owner %d" % [pickup_name, owner_id])
		return
	add_spell(spell_res)

## Resolve a spell resource by the node name of a world pickup. Every peer loads
## the same map scene, so the server holds the same pickup SubResource.
func _find_world_spell_by_pickup(pickup_name: String) -> Spell:
	for pickup in get_tree().get_nodes_in_group(&"spell_pickups"):
		if pickup.name == pickup_name:
			var s: Variant = pickup.get(&"spell")
			if s is Spell:
				return s
	return null

## Called locally by the player to request a cast. Runs optimistic client-side
## checks for responsiveness, then asks the server to validate + execute.
## Returns true when a cast was actually requested (passed the local gates) so
## the caller can start its cooldown UI; false when locally blocked (GCD/charges).
func request_cast(spell_idx: int) -> bool:
	if spell_idx < 0 or spell_idx >= spells.size():
		return false

	# Block if global cooldown is active
	if _gcd_active:
		return false

	var spell: Spell = spells[spell_idx]
	if spell == null:
		return false

	# Charge gate reads the server-synced mirror (spell.charges). The server is
	# the sole authority: it validates in _validate_cast, consumes in
	# _consume_cast and pushes the authoritative count back via _sync_charges.
	# Never mutate the mirror here — independent local mutation desynced it from
	# _spell_charges (client showed full charges while the server had zero).
	if spell.charges <= 0:
		return false

	# Start local GCD immediately for responsiveness
	_start_gcd()

	var network_data: Dictionary = spell.get_network_data()
	network_data["spell_idx"] = spell_idx
	if multiplayer.is_server():
		# Host: run the server pipeline directly (sender_id 0 == local call)
		_on_cast_request(0, spell_idx, network_data)
	else:
		request_cast_rpc.rpc_id(1, spell_idx, network_data)
	return true

## Client -> server cast request entry point. Server-only.
@rpc("any_peer", "reliable")
func request_cast_rpc(spell_idx: int, spell_data: Dictionary) -> void:
	if not multiplayer.is_server():
		return
	_on_cast_request(multiplayer.get_remote_sender_id(), spell_idx, spell_data)

## Server cast pipeline: ownership, GCD, cooldown and charge validation,
## execution, broadcast.
func _on_cast_request(sender_id: int, spell_idx: int, spell_data: Dictionary) -> void:
	# Ownership: only the owner of this SpellManager (or a local server call,
	# sender_id == 0) may cast through it.
	if sender_id != 0 and sender_id != owner_id:
		return

	# Server-side GCD for remote senders. The host's local call already passed
	# the GCD check in request_cast() on this same peer.
	if sender_id != 0 and _gcd_active:
		return

	if not _validate_cast(spell_idx):
		return

	# Owner-executed casts run on the owner peer: without a live source nobody
	# would execute them, so reject before consuming cooldown/charges/GCD.
	if source == null and _is_owner_executed(spells[spell_idx]):
		return

	_consume_cast(spell_idx)
	_execute_spell(spell_idx, spell_data)

func _validate_cast(spell_idx: int) -> bool:
	if spell_idx < 0 or spell_idx >= spells.size():
		return false
	var spell: Spell = spells[spell_idx]
	if spell == null:
		return false

	# Per-spell cooldown
	if _cooldown_timers.has(spell_idx):
		var cd_timer: Timer = _cooldown_timers[spell_idx]
		if not cd_timer.is_stopped():
			return false

	# Charges: single-charge spells (max_charges <= 1) have no charge tracking —
	# the per-spell cooldown above is their only gate. Multi-charge counts fall
	# back to the pristine max_charges until _consume_cast seeds the pool.
	if spell.max_charges <= 1:
		return true
	var charges: int = _spell_charges.get(spell_idx, spell.max_charges)
	return charges > 0

func _consume_cast(spell_idx: int) -> void:
	var spell: Spell = spells[spell_idx]
	if spell == null:
		return

	var effective_cooldown: float = maxf(spell.cooldown, gcd)

	# Cooldown timer (lazily created per spell)
	if not _cooldown_timers.has(spell_idx):
		var cd_timer: Timer = Timer.new()
		cd_timer.one_shot = true
		cd_timer.name = "Cooldown%d" % spell_idx
		add_child(cd_timer)
		_cooldown_timers[spell_idx] = cd_timer
	var cd_timer: Timer = _cooldown_timers[spell_idx]
	cd_timer.wait_time = effective_cooldown
	cd_timer.start()

	# Charges + regeneration: tracked only for multi-charge spells (single-charge
	# spells are gated purely by the cooldown timer above). Seeded from the
	# pristine max_charges — never from the UI-mutated spell.charges.
	if spell.max_charges <= 1:
		return
	if not _spell_charges.has(spell_idx):
		_spell_charges[spell_idx] = spell.max_charges
	var charges: int = _spell_charges[spell_idx] - 1
	_spell_charges[spell_idx] = charges
	# Push the authoritative count to the owner so their UI mirror stays exact.
	_sync_charges(spell_idx)
	if charges <= 0 and not _charge_regen_timers.has(spell_idx):
		var regen: Timer = Timer.new()
		regen.one_shot = true
		regen.name = "ChargeRegen%d" % spell_idx
		regen.wait_time = effective_cooldown
		regen.timeout.connect(_on_charge_regen.bind(spell_idx))
		add_child(regen)
		_charge_regen_timers[spell_idx] = regen
		regen.start()

func _on_charge_regen(spell_idx: int) -> void:
	if spell_idx < 0 or spell_idx >= spells.size() or spells[spell_idx] == null:
		_charge_regen_timers.erase(spell_idx)
		return
	var spell: Spell = spells[spell_idx]
	var charges: int = _spell_charges.get(spell_idx, 0) + 1
	_spell_charges[spell_idx] = charges
	# Push the regenerated count to the owner so their UI mirror stays exact.
	_sync_charges(spell_idx)
	if charges < spell.max_charges:
		var regen: Timer = _charge_regen_timers.get(spell_idx)
		if regen:
			regen.wait_time = maxf(spell.cooldown, gcd)
			regen.start()
	else:
		_charge_regen_timers.erase(spell_idx)

## Push the authoritative charge count for a multi-charge spell to its owner.
## The owner's spell.charges is a UI mirror; only the server (which owns
## _spell_charges) may drive it, so every consume/regen syncs the real count.
## The host's own casts apply locally; remote owners receive an RPC.
func _sync_charges(spell_idx: int) -> void:
	if spell_idx < 0 or spell_idx >= spells.size():
		return
	var spell: Spell = spells[spell_idx]
	if spell == null or spell.max_charges <= 1:
		return
	var charges: int = _spell_charges.get(spell_idx, spell.max_charges)
	if owner_id == multiplayer.get_unique_id():
		# This peer is the owner (host's own manager): apply mirror + UI directly.
		_apply_charges(spell_idx, charges)
	elif owner_id > 0:
		# Owner is a remote peer: push the authoritative count to them.
		sync_charges_rpc.rpc_id(owner_id, spell_idx, charges)

## Apply a server-authoritative charge count to the local mirror + action bar.
func _apply_charges(spell_idx: int, charges: int) -> void:
	if spell_idx < 0 or spell_idx >= spells.size():
		return
	var spell: Spell = spells[spell_idx]
	if spell != null:
		spell.charges = charges
	if is_instance_valid(action_bar):
		action_bar.update_charge_display(spell_idx, charges)

## Owner-side handler: the server pushed an authoritative charge count.
@rpc("authority", "reliable", "call_remote")
func sync_charges_rpc(spell_idx: int, charges: int) -> void:
	_apply_charges(spell_idx, charges)

## Owner-executed spells run their cast() on the caster's peer. Projectile
## spells always execute on the server (they need server-side physics/collision).
func _is_owner_executed(spell: Spell) -> bool:
	return spell.run_on_owner and not spell is ProjectileSpell

## Execute a validated cast on the server and broadcast the result.
func _execute_spell(spell_idx: int, spell_data: Dictionary) -> void:
	if spell_idx < 0 or spell_idx >= spells.size():
		return

	var spell: Spell = spells[spell_idx]
	if spell == null:
		return

	# Increment spell_index BEFORE spawning so projectile names match sync RPC indices
	var proj_index: int = get_next_spell_index()

	# Execute server-side effects (damage, projectiles, buff application)
	if not _is_owner_executed(spell):
		spell.cast(self, proj_index)

	# Start server-side GCD
	_start_gcd()

	# Broadcast result to all peers (the server itself is not in get_peers())
	var network_data: Dictionary = spell_data.duplicate()
	network_data["origin_position"] = source.global_position if source else Vector3.ZERO
	network_data["origin_rotation"] = source.skin.global_rotation.y if source else 0.0
	network_data["caster_id"] = source.id if source else -1
	network_data["spell_index"] = proj_index
	network_data["direction"] = source.skin.global_basis.z if source else Vector3.FORWARD
	for peer_id in multiplayer.get_peers():
		cast_spell.rpc_id(peer_id, spell_idx, network_data)

	# Owner-executed spells: if the owner IS the host, handle the cast locally
	# (get_peers() excludes the server's own id).
	if _is_owner_executed(spell) and source != null and source.id == multiplayer.get_unique_id():
		_on_spell_cast_remote(spell_idx, network_data)

## Broadcast handler (server -> peers).
@rpc("authority", "reliable", "call_remote")
func cast_spell(spell_idx: int, spell_data: Dictionary) -> void:
	_on_spell_cast_remote(spell_idx, spell_data)

func _on_spell_cast_remote(spell_idx: int, spell_data: Dictionary) -> void:
	if spell_idx < 0 or spell_idx >= spells.size():
		return
	var spell: Spell = spells[spell_idx]
	if spell == null:
		return

	var caster_id: int = spell_data.get("caster_id", -1)

	if _is_owner_executed(spell) and caster_id == multiplayer.get_unique_id():
		# This peer owns the caster: execute the spell locally (teleports, etc.)
		spell.cast(self, spell_data.get("spell_index", spell_idx))
	elif spell is ProjectileSpell:
		# Spawn the projectile visual so sync RPCs have a target node
		_spawn_projectile_visual(spell, spell_idx, spell_data)

	# Client-side GCD feedback
	_start_gcd()

## Spawn a client-side projectile visual from server broadcast data.
## The name MUST be set before add_child: Projectile._ready() self-registers
## with this manager using int(name) as the sync index.
func _spawn_projectile_visual(spell: ProjectileSpell, spell_idx: int, spell_data: Dictionary) -> void:
	if spell.spell_scene == null:
		return
	var proj_index: int = spell_data.get("spell_index", spell_idx)
	var projectile: Projectile = spell.spell_scene.instantiate()
	projectile.name = str(proj_index)
	add_child(projectile)
	projectile.top_level = true
	projectile.global_position = spell_data.get("origin_position", global_position)

	# Set up projectile data with VFX for client-side visuals
	var client_data: ProjectileData = ProjectileData.new()
	if spell.projectile_data:
		client_data.vfx_scene = spell.projectile_data.vfx_scene
		client_data.speed = spell.projectile_data.speed
		client_data.arc_gravity = spell.projectile_data.arc_gravity
	elif spell.vfx_scene:
		client_data.vfx_scene = spell.vfx_scene

	projectile.setup(client_data, spell_data.get("caster_id", -1))

	# Set initial rotation and velocity direction from server data
	if "origin_rotation" in spell_data:
		projectile.global_rotation.y = spell_data["origin_rotation"]
	var direction: Vector3 = spell_data.get("direction", Vector3.FORWARD)
	projectile.set_velocity_from_direction(direction)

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
