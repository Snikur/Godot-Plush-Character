extends Node

## Server-authoritative buff registry (autoload "Buffs").
## - The server tracks active buffs on players and enemies, ticks them down on
##   MM.slow_tick, and replicates player buffs to their owner peer.
## - The owner peer keeps a mirror of the local player's buffs, applies stat
##   modifiers there (player movement is owner-simulated), and feeds the UI.
## - Enemy buffs/debuffs apply directly on the server (enemy physics is
##   server-only).
##
## Stat application rule: player stats are ONLY mutated on the owner peer (via
## the mirror); enemy stats are ONLY mutated on the server. Never do both.
##
## Instance identity is (buff_type, source): distinct sources (e.g. gear vs.
## consumable) sharing a buff type coexist as separate instances and their
## effects sum — see get_buff_stat(). Re-application of the same
## (type, source) follows the incoming BuffInstance.CombineMode (refresh /
## stack / both). duration <= 0 marks a permanent buff: it never ticks down
## (equipment passives).
##
## Query-based buff types (cast_speed, channel_ticks) mutate no node stats:
## their effects are read server-side through get_buff_stat() at the point of
## use (e.g. SpellManager channel setup). _apply_stat() knows them as no-ops.

signal buffs_changed(player_id: int, buffs: Array[BuffInstance])

const MAX_STACKS: int = 5

var _next_uid: int = 1

## Server-side: entity node -> Array[BuffInstance]. Server only.
var _server_buffs: Dictionary = {}

## Owner-peer mirror of the local player's buffs (UI + stat bookkeeping).
var _client_player: Player = null
var _client_buffs: Array[BuffInstance] = []

func _ready() -> void:
	MM.slow_tick.connect(_on_slow_tick)

## Called by Player._ready() for the locally-owned player.
func register_local_player(player: Player) -> void:
	if player.id == multiplayer.get_unique_id():
		_client_player = player

# ---------------------------------------------------------------- server API

## Apply (or refresh/stack) a buff or debuff on target. Server-callable only.
## source == &"" falls back to buff_type (instance identity = type + source).
## duration <= 0 applies a permanent buff (never expires — equipment passive).
## combine_mode governs same-(type, source) re-application; the instance's
## amount stays fixed at first application (stacks grow instead).
func apply_buff(target: Node, buff_type: StringName, amount: float, duration: float, is_debuff: bool = false, source: StringName = &"", combine_mode: int = BuffInstance.CombineMode.REFRESH_AND_STACK) -> void:
	if not multiplayer.is_server():
		push_warning("Buffs.apply_buff called on a client peer — buffs are applied server-side")
		return
	if target == null or not is_instance_valid(target):
		return
	if source == &"":
		source = buff_type
	if not _server_buffs.has(target):
		_server_buffs[target] = []
	var buffs: Array = _server_buffs[target]
	var inst: BuffInstance = _find_instance(buffs, buff_type, source)
	if inst != null:
		# Refresh/stack: the instance's amount is fixed at first application —
		# stacks grow instead. Enemy stats live on the server, so swap out the
		# previously applied effect before mutating stacks/duration — otherwise
		# the old amount × old_stacks leaks into the modifier permanently (the
		# owner-peer mirror does its own swap in _handle_apply).
		if not (target is Player):
			_apply_stat(target, inst, -1.0)
		match combine_mode:
			BuffInstance.CombineMode.REFRESH:
				inst.remaining = duration
			BuffInstance.CombineMode.STACK:
				inst.stacks = mini(inst.stacks + 1, MAX_STACKS)
			BuffInstance.CombineMode.REFRESH_AND_STACK:
				inst.remaining = duration
				inst.stacks = mini(inst.stacks + 1, MAX_STACKS)
	else:
		inst = BuffInstance.new(_next_uid, buff_type, amount, duration, is_debuff, source)
		_next_uid += 1
		buffs.append(inst)
	_replicate_apply(target, inst)

## Remove one buff instance by (buff_type, source). source == &"" falls back to
## buff_type. Used by equipment unequip so removing gear never touches
## consumable instances of the same type. Server-callable only.
func remove_buff(target: Node, buff_type: StringName, source: StringName = &"") -> void:
	if not multiplayer.is_server():
		push_warning("Buffs.remove_buff called on a client peer — buffs are removed server-side")
		return
	if source == &"":
		source = buff_type
	if not _server_buffs.has(target):
		return
	var buffs: Array = _server_buffs[target]
	var inst: BuffInstance = _find_instance(buffs, buff_type, source)
	if inst == null:
		return
	_replicate_remove(target, inst)
	buffs.erase(inst)
	if buffs.is_empty():
		_server_buffs.erase(target)

## Read-only server query: total effect of a buff type on target = sum of
## amount × stacks across every active instance of that type (any source).
## This is the convergence point for query-based buffs (channel_ticks,
## cast_speed): their effects are read here at the point of use instead of
## being mutated onto node stats. Client peers get 0.0 — query server-side only.
func get_buff_stat(target: Node, buff_type: StringName) -> float:
	if not multiplayer.is_server():
		return 0.0
	if target == null or not is_instance_valid(target):
		return 0.0
	if not _server_buffs.has(target):
		return 0.0
	var total: float = 0.0
	for inst in _server_buffs[target]:
		if inst.buff_type == buff_type:
			total += inst.amount * float(inst.stacks)
	return total

## Remove all buffs from target (e.g. on death). Server-callable only.
func clear_buffs(target: Node) -> void:
	if not multiplayer.is_server():
		return
	if not _server_buffs.has(target):
		return
	var buffs: Array = _server_buffs[target]
	for inst in buffs.duplicate():
		_replicate_remove(target, inst)
	_server_buffs.erase(target)

func _on_slow_tick() -> void:
	if not multiplayer.is_server():
		return
	var step: float = MM.slow_tick_timer.wait_time
	# Rebuild with only live targets. A player that left leaves a freed node key
	# behind; re-assigning such a reference to a typed var is a hard error
	# ("assign invalid previously freed instance"), so freed keys are dropped by
	# not copying them rather than erased/typed. Expired buffs are collected and
	# processed afterwards against the rebuilt registry.
	var live := {}
	var expired: Array = []
	for target in _server_buffs.keys():
		if not is_instance_valid(target):
			continue
		for inst in _server_buffs[target]:
			# Permanent buffs (duration <= 0) never tick down.
			if inst.duration > 0.0:
				inst.remaining -= step
				if inst.remaining <= 0.0:
					expired.append([target, inst])
		live[target] = _server_buffs[target]
	_server_buffs = live
	for entry in expired:
		var target: Node = entry[0]  # always live — freed keys were skipped above
		var inst: BuffInstance = entry[1]
		_expire(target, inst)

func _expire(target: Node, inst: BuffInstance) -> void:
	if not is_instance_valid(target):
		return
	# Enemy stats are server-side; player stats are removed on the owner peer
	# via the mirror (never double-remove here).
	if not (target is Player):
		_apply_stat(target, inst, -1.0)
	if target is Player:
		_replicate_remove(target, inst)
	if _server_buffs.has(target):
		var buffs: Array = _server_buffs[target]
		buffs.erase(inst)
		if buffs.is_empty():
			_server_buffs.erase(target)

# -------------------------------------------------------------- replication

func _replicate_apply(target: Node, inst: BuffInstance) -> void:
	if target is Player:
		if target.id == multiplayer.get_unique_id():
			_handle_apply(target.id, inst.uid, inst.buff_type, inst.source, inst.amount, inst.stacks, inst.duration, inst.remaining, inst.is_debuff)
		else:
			_apply_buff_rpc.rpc_id(target.id, inst.uid, inst.buff_type, inst.source, inst.amount, inst.stacks, inst.duration, inst.remaining, inst.is_debuff)
	else:
		_apply_stat(target, inst, 1.0)

func _replicate_remove(target: Node, inst: BuffInstance) -> void:
	if target is Player:
		if target.id == multiplayer.get_unique_id():
			_handle_remove(target.id, inst.uid)
		else:
			_remove_buff_rpc.rpc_id(target.id, inst.uid)
	else:
		_apply_stat(target, inst, -1.0)

## Owner-peer RPC: a buff was applied to your player.
@rpc("authority", "reliable", "call_remote")
func _apply_buff_rpc(uid: int, buff_type: StringName, source: StringName, amount: float, stacks: int, duration: float, remaining: float, is_debuff: bool) -> void:
	_handle_apply(multiplayer.get_unique_id(), uid, buff_type, source, amount, stacks, duration, remaining, is_debuff)

## Owner-peer RPC: a buff was removed from your player (expired or cleared).
@rpc("authority", "reliable", "call_remote")
func _remove_buff_rpc(uid: int) -> void:
	_handle_remove(multiplayer.get_unique_id(), uid)

# -------------------------------------------------------- owner-peer mirror

## Reconcile the mirror to the server's combined state. The server owns all
## combine logic; the mirror just applies the resulting fields. started_at_ms
## is derived from (duration - remaining) so UI bars position correctly for
## every combine mode (full bar on refresh/new, partial bar when a STACK
## re-application left time on the clock).
func _handle_apply(player_id: int, uid: int, buff_type: StringName, source: StringName, amount: float, stacks: int, duration: float, remaining: float, is_debuff: bool) -> void:
	if _client_player == null or not is_instance_valid(_client_player) or _client_player.id != player_id:
		return
	var bar_anchor_ms: int = Time.get_ticks_msec() - int(maxf(duration - remaining, 0.0) * 1000.0)
	var existing: BuffInstance = _find_by_uid(_client_buffs, uid)
	if existing != null:
		# Swap out the old effective amount for the new one
		_apply_stat(_client_player, existing, -1.0)
		existing.buff_type = buff_type
		existing.source = source
		existing.amount = amount
		existing.stacks = stacks
		existing.duration = duration
		existing.remaining = remaining
		existing.is_debuff = is_debuff
		existing.started_at_ms = bar_anchor_ms
		_apply_stat(_client_player, existing, 1.0)
	else:
		var inst := BuffInstance.new(uid, buff_type, amount, duration, is_debuff, source)
		inst.stacks = stacks
		inst.remaining = remaining
		inst.started_at_ms = bar_anchor_ms
		_client_buffs.append(inst)
		_apply_stat(_client_player, inst, 1.0)
	buffs_changed.emit(player_id, _client_buffs)

func _handle_remove(player_id: int, uid: int) -> void:
	if _client_player == null or not is_instance_valid(_client_player) or _client_player.id != player_id:
		return
	var inst: BuffInstance = _find_by_uid(_client_buffs, uid)
	if inst == null:
		return
	_apply_stat(_client_player, inst, -1.0)
	_client_buffs.erase(inst)
	buffs_changed.emit(player_id, _client_buffs)

# -------------------------------------------------------------------- stats

## Apply (direction 1.0) or remove (direction -1.0) a buff's stat effect.
## Extend here for new stat-backed buff types. Query-based types
## (cast_speed, channel_ticks) are deliberate no-ops: their effects are read
## server-side via get_buff_stat() instead of mutating node stats.
func _apply_stat(target: Node, inst: BuffInstance, direction: float) -> void:
	match inst.buff_type:
		&"speed":
			if "speed_modifier" in target:
				target.speed_modifier += direction * inst.amount * inst.stacks
		&"cast_speed":
			pass  # Query-based: read via get_buff_stat() server-side.
		&"channel_ticks":
			pass  # Query-based: read via get_buff_stat() server-side.
		_:
			push_warning("Buffs: unknown buff type '%s' — no stat effect applied" % inst.buff_type)

func _find_instance(buffs: Array, buff_type: StringName, source: StringName) -> BuffInstance:
	for b in buffs:
		if b.buff_type == buff_type and b.source == source:
			return b
	return null

func _find_by_uid(buffs: Array, uid: int) -> BuffInstance:
	for b in buffs:
		if b.uid == uid:
			return b
	return null
