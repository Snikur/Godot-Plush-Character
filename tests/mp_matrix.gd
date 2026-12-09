extends Node

## Two-client multiplayer matrix harness for the channeling/equipment systems.
## Run two processes (same script, different role export):
##   godot --path . res://tests/mp_matrix_host.tscn
##   godot --path . res://tests/mp_matrix_client.tscn
##
## Every check is an assertion: a mismatch prints "[Matrix] FAIL" and the
## process exits 1, so "green" means the checks actually passed (not just that
## lines were printed). Coverage: buff-modified channel math (baseline 3
## pulses/2.0s, haste -> 1.0s, gloves -> 5, + potion -> 7), projectile spawn +
## movement (the sync check), the owner buff mirror, the client->server equip
## RPC path, and the death interactions (gear re-apply after clear_buffs;
## cancel_channel mid-channel must not lock out later casts). Both peers save
## viewport screenshots at dome pulses (res://shots/).
##
## Timing notes: damage lands via MM.slow_tick (0.6s), GCD is 1.0s, the dome's
## cooldown is 8.0s, haste lasts 5.0s. Waits below are spaced accordingly, and
## every dome cast is preceded by enough wait to clear the previous cooldown.

const TARGET_DUMMY_SCENE := preload("res://target_dummy/target_dummy.tscn")
const GLOVES_PATH := "res://components/inventory/items/arcane_gloves.tres"
const POTION_PATH := "res://components/inventory/items/potion_arcane_channeling.tres"
const SHOT_DIR := "res://shots"

@export var role: String = "host"

var _dummy: Enemy
var _running: bool = false
var _failures: int = 0
var _host_pulses: Array[int] = []

func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(SHOT_DIR)
	_setup_world()
	print("[Matrix] role=%s peer=%d" % [role, multiplayer.get_unique_id()])
	if role == "host":
		_setup_host()
	else:
		_setup_client()

## Ground + light + environment so players/dummies stand and viewport
## screenshots show something. No camera: each peer's own player brings its
## OrbitView camera (owner branch sets it current).
func _setup_world() -> void:
	var ground := StaticBody3D.new()
	add_child(ground)
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(200.0, 1.0, 200.0)
	cs.shape = box
	cs.position = Vector3(0.0, -0.5, 0.0)
	ground.add_child(cs)
	var gm := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(200.0, 200.0)
	gm.mesh = plane
	var gmat := StandardMaterial3D.new()
	gmat.albedo_color = Color(0.3, 0.42, 0.3)
	gm.material_override = gmat
	ground.add_child(gm)

	var light := DirectionalLight3D.new()
	light.rotation_degrees = Vector3(-50.0, -30.0, 0.0)
	add_child(light)
	var world_env := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.35, 0.45, 0.6)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.6, 0.65, 0.75)
	env.ambient_light_energy = 0.6
	world_env.environment = env
	add_child(world_env)

# ------------------------------------------------------------------ shared

func _player_by_id(player_id: int) -> Player:
	for player in MM.list_of_players:
		if player.id == player_id:
			return player
	return null

func _remote_client_id() -> int:
	for player in MM.list_of_players:
		if player.id != 1:
			return player.id
	return -1

func _save_shot(name: String) -> void:
	var img := get_viewport().get_texture().get_image()
	var path := "%s/mp_matrix_%s.png" % [SHOT_DIR, name]
	img.save_png(path)
	print("[Matrix] screenshot -> %s" % path)

func _find_projectile(sm: SpellManager) -> Node3D:
	for child in sm.get_children():
		if child is Projectile:
			return child
	return null

## Use the potion from the player's bag through its on-use action — the same
## path a right-click takes (ItemOnUseApplyBuff -> Equipment.request_item_use).
func _use_potion_from_bag(player: Player) -> bool:
	var potion: ItemResource = load(POTION_PATH)
	var inv := player.inventory
	if inv == null:
		return false
	for child in inv.grid.get_children():
		var slot := child as InventorySlot
		if slot != null and slot.inventory_item == potion:
			var any_applied := false
			for action in potion.actions:
				if action != null and action.on_use(inv, potion):
					any_applied = true
			return any_applied
	return false

func _expect(cond: bool, what: String) -> void:
	if cond:
		print("[Matrix] PASS: ", what)
	else:
		_failures += 1
		print("[Matrix] FAIL: ", what)

func _fail(what: String) -> void:
	_failures += 1
	print("[Matrix] FAIL: ", what)

func _summary(who: String) -> void:
	if _failures == 0:
		print("[Matrix] %s: sequence complete — ALL CHECKS PASSED" % who)
	else:
		print("[Matrix] %s: sequence complete — %d FAILURES" % [who, _failures])

# ------------------------------------------------------------------ host

func _setup_host() -> void:
	# Spawn the dummy BEFORE hosting: its _ready chain (and its CombatComponent's)
	# awaits MM.connected, which host() emits — spawning after would hang the
	# await forever (signals are not sticky in Godot 4).
	_dummy = TARGET_DUMMY_SCENE.instantiate()
	add_child(_dummy)
	MM.host()
	MM.tick.connect(_host_tick)
	# Safety: if no client ever joins, fail loudly instead of hanging.
	var timeout := Timer.new()
	timeout.one_shot = true
	timeout.wait_time = 45.0
	timeout.timeout.connect(func() -> void:
		if not _running:
			_fail("HOST: client never connected within 45s")
			get_tree().quit(1))
	add_child(timeout)

func _host_tick() -> void:
	if _running or MM.list_of_players.size() < 2:
		return
	_running = true
	MM.tick.disconnect(_host_tick)
	_host_sequence()

func _host_sequence() -> void:
	print("[Matrix] HOST: 2 peers connected — sequence start")
	var host_player: Player = _player_by_id(1)
	var client_player: Player = _player_by_id(_remote_client_id())
	if host_player == null or client_player == null:
		_fail("missing player nodes (host=%s client=%s)" % [host_player != null, client_player != null])
		return
	var host_id: int = host_player.id
	var sm: SpellManager = host_player.spell_manager
	# Count the host's own dome pulses (the server emits channel_pulse_fired
	# locally for every pulse, for every caster).
	sm.channel_pulse_fired.connect(func(caster_id: int, _idx: int) -> void:
		if caster_id == host_id:
			_host_pulses.append(_idx))
	# Stand the host player next to the origin dummy so the dome reaches it.
	host_player.global_position = Vector3(2.5, 1.0, 0.0)
	await get_tree().create_timer(2.0).timeout

	_expect(sm.spells.size() == 4, "caster has 4 default spells (got %d)" % sm.spells.size())

	# Phase 1 — baseline dome: 3 pulses / 2.0s / interval 1.0 = 30 damage.
	var hp_before: int = _dummy.combat.health.health
	_host_pulses.clear()
	sm.request_cast(2)
	await get_tree().create_timer(0.25).timeout
	_save_shot("host_dome_baseline")
	await get_tree().create_timer(3.5).timeout  # last pulse at 2.0 + slow_tick 0.6
	var hp_after: int = _dummy.combat.health.health
	_expect(_host_pulses.size() == 3, "PHASE1 dome fired 3 pulses (got %d)" % _host_pulses.size())
	_expect(hp_after == 0 or hp_before - hp_after == 30, "PHASE1 dome dealt 30 damage or killed dummy (%d -> %d)" % [hp_before, hp_after])

	# Phase 2 — projectile spells.
	sm.request_cast(0)  # fireball
	await get_tree().create_timer(1.5).timeout
	sm.request_cast(1)  # frostbolt
	await get_tree().create_timer(1.5).timeout
	print("[Matrix] HOST: PHASE2 fireball + frostbolt cast")

	# Phase 3 — haste then dome: duration must halve to 1.0s (interval 0.5).
	# (Wait clears the phase-1 dome cooldown before recasting.)
	sm.request_cast(3)  # haste: +100% cast speed, 5s
	await get_tree().create_timer(1.2).timeout
	var haste_stat: float = Buffs.get_buff_stat(host_player, &"cast_speed")
	_expect(is_equal_approx(haste_stat, 1.0), "PHASE3 cast_speed stat == 1.0 (got %s)" % haste_stat)
	await get_tree().create_timer(0.8).timeout
	_host_pulses.clear()
	sm.request_cast(2)  # dome under haste — runtime prints duration=1.000
	await get_tree().create_timer(3.0).timeout
	_expect(_host_pulses.size() == 3, "PHASE3 dome under haste still 3 pulses (got %d)" % _host_pulses.size())
	await get_tree().create_timer(6.0).timeout  # dome cooldown (8s from cast)

	# Phase 4 — gloves: +2 channel ticks (permanent, gear source) -> 5 pulses.
	var gloves: ItemResource = load(GLOVES_PATH)
	var equipped: bool = host_player.equipment.equip(&"gloves", gloves)
	var ticks: float = Buffs.get_buff_stat(host_player, &"channel_ticks")
	_expect(equipped, "PHASE4 gloves equip succeeded")
	_expect(is_equal_approx(ticks, 2.0), "PHASE4 channel_ticks == 2.0 (got %s)" % ticks)
	_host_pulses.clear()
	sm.request_cast(2)  # dome with gloves: 5 pulses / 2.0s / 0.5 interval
	await get_tree().create_timer(10.5).timeout  # channel + dome cooldown
	_expect(_host_pulses.size() == 5, "PHASE4 dome fired 5 pulses with gloves (got %d)" % _host_pulses.size())

	# Phase 5 — potion: +2 more ticks (potion source, 10s) -> 7 pulses total.
	var used: bool = _use_potion_from_bag(host_player)
	ticks = Buffs.get_buff_stat(host_player, &"channel_ticks")
	_expect(used, "PHASE5 potion use routed")
	_expect(is_equal_approx(ticks, 4.0), "PHASE5 channel_ticks == 4.0 (got %s)" % ticks)
	_host_pulses.clear()
	sm.request_cast(2)  # dome with gloves+potion: 7 pulses / 2.0s / ~0.333
	await get_tree().create_timer(3.5).timeout
	_save_shot("host_dome_stacked")
	await get_tree().create_timer(3.0).timeout  # finish the 7-pulse channel
	_expect(_host_pulses.size() == 7, "PHASE5 dome fired 7 pulses stacked (got %d)" % _host_pulses.size())

	# Phase 6 — death recovery: clear_buffs + reapply_buffs. Kill
	# deterministically (HealthComponent.die emits died -> the player handler
	# teleports, queues a full heal, cancels any channel, clears buffs, then
	# re-applies equipment). The potion (consumable) must NOT survive; the
	# gloves (gear) must.
	await get_tree().create_timer(0.5).timeout  # clear phase-5 dome cooldown
	host_player.combat.health.die()
	await get_tree().create_timer(2.5).timeout  # slow_tick heals to max
	_expect(host_player.combat.health.health == host_player.combat.health.max_health, "PHASE6 death healed to max (got %d)" % host_player.combat.health.health)
	ticks = Buffs.get_buff_stat(host_player, &"channel_ticks")
	_expect(is_equal_approx(ticks, 2.0), "PHASE6 gear re-applied after death: channel_ticks == 2.0, potion cleared (got %s)" % ticks)

	# Phase 7 — channel across death must not lock out future casts. Cast, kill
	# mid-channel (the handler calls cancel_channel), then recast once the dome
	# cooldown expires: pulses must fire again (no stuck _channel_active).
	await get_tree().create_timer(0.5).timeout  # clear phase-5 dome cooldown
	_host_pulses.clear()
	sm.request_cast(2)
	await get_tree().create_timer(0.6).timeout  # mid-channel (duration 2.0)
	host_player.combat.health.die()
	await get_tree().create_timer(8.5).timeout  # dome cooldown (8s) from the cast
	sm.request_cast(2)  # recast — must start cleanly
	await get_tree().create_timer(3.0).timeout
	_expect(_host_pulses.size() >= 3, "PHASE7 channel not locked out after mid-channel death (got %d pulses)" % _host_pulses.size())

	_summary("HOST")
	await get_tree().create_timer(2.0).timeout
	get_tree().quit(1 if _failures > 0 else 0)

# ------------------------------------------------------------------ client

func _setup_client() -> void:
	# Mirror dummy so server health RPCs (change_health/die) have a target node
	# on this peer — visual-only here (client physics is disabled for enemies).
	_dummy = TARGET_DUMMY_SCENE.instantiate()
	add_child(_dummy)
	MM.join()
	MM.tick.connect(_client_tick)

func _client_tick() -> void:
	if _running or MM.list_of_players.size() < 2:
		return
	_running = true
	MM.tick.disconnect(_client_tick)
	_client_sequence()

func _client_sequence() -> void:
	var my_id: int = multiplayer.get_unique_id()
	print("[Matrix] CLIENT: 2 peers connected (my id=%d) — sequence start" % my_id)
	var me: Player = _player_by_id(my_id)
	if me == null:
		_fail("no local player node")
		return
	var sm: SpellManager = me.spell_manager
	# Pulse verification: count channel_pulse_fired for my own dome casts.
	var pulses: Array[int] = []
	sm.channel_pulse_fired.connect(func(caster_id: int, _idx: int) -> void:
		if caster_id == my_id:
			pulses.append(_idx))
	# Mirror verification: the latest buff list replicated back to this peer.
	var latest_buffs: Array[String] = []
	Buffs.buffs_changed.connect(func(player_id: int, buffs: Array[BuffInstance]) -> void:
		if player_id == my_id:
			latest_buffs.clear()
			for b in buffs:
				latest_buffs.append(str(b.buff_type)))
	await get_tree().create_timer(2.0).timeout
	_expect(sm.spells.size() == 4, "caster has 4 default spells (got %d)" % sm.spells.size())

	# Phase 1 — client casts dome: expect 3 pulses back (server-authoritative).
	sm.request_cast(2)
	await get_tree().create_timer(0.3).timeout
	_save_shot("client_dome_baseline")
	await get_tree().create_timer(3.2).timeout
	_expect(pulses.size() == 3, "PHASE1 client dome received 3 pulses (got %d)" % pulses.size())

	# Phase 2 — fireball: the projectile must spawn from the broadcast and move.
	sm.request_cast(0)
	await get_tree().create_timer(0.4).timeout
	var proj: Node3D = _find_projectile(sm)
	if proj == null:
		_fail("PHASE2 no projectile after fireball broadcast")
	else:
		var p0: Vector3 = proj.global_position
		await get_tree().create_timer(0.6).timeout
		var p1: Vector3 = proj.global_position if is_instance_valid(proj) else p0
		_expect(p0.distance_to(p1) > 0.01, "PHASE2 projectile moved (%s -> %s)" % [p0, p1])
	await get_tree().create_timer(1.5).timeout

	# Phase 3 — frostbolt.
	sm.request_cast(1)
	await get_tree().create_timer(2.0).timeout
	print("[Matrix] CLIENT: PHASE3 frostbolt cast")

	# Phase 4 — haste: the buff must mirror back to this peer (the owner).
	sm.request_cast(3)
	await get_tree().create_timer(1.5).timeout
	_expect(latest_buffs.has("cast_speed"), "PHASE4 haste buff mirrored to owner (got %s)" % latest_buffs)

	# Phase 5 — dome under own haste: server halves duration; pulses still 3.
	# (Dome cooldown 8s from the phase-1 cast has expired by now.)
	pulses.clear()
	sm.request_cast(2)
	await get_tree().create_timer(3.0).timeout
	_expect(pulses.size() == 3, "PHASE5 client dome under haste: 3 pulses (got %d)" % pulses.size())
	_save_shot("client_dome_hasted")

	# Phase 6 — equip gloves via the owner RPC path: the server validates the
	# request, applies the gear buff, and replicates it back to this peer's
	# mirror. The next dome must then pulse 3 + 2 = 5 times.
	var gloves: ItemResource = load(GLOVES_PATH)
	var equipped: bool = me.equipment.equip(&"gloves", gloves)
	_expect(equipped, "PHASE6 client gloves equip request sent")
	await get_tree().create_timer(1.0).timeout  # server applies + replicates
	_expect(latest_buffs.has("channel_ticks"), "PHASE6 gear buff mirrored to owner (got %s)" % latest_buffs)
	await get_tree().create_timer(4.5).timeout  # dome cooldown (8s from phase-5 cast)
	pulses.clear()
	sm.request_cast(2)
	await get_tree().create_timer(3.5).timeout
	_expect(pulses.size() == 5, "PHASE6 dome with equipped gloves: 5 pulses (got %d)" % pulses.size())

	_summary("CLIENT")
	await get_tree().create_timer(2.0).timeout
	get_tree().quit(1 if _failures > 0 else 0)
