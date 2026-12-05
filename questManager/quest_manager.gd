## QuestManager
## Server-authoritative quest state machine.
## Manages per-player quest state: available, active, completed.
## Clients hold a local UI cache synced via RPCs.

extends Node

signal quest_started(player_id: int, quest_data: QuestData)
signal quest_completed(player_id: int, quest_data: QuestData)
signal objective_updated(player_id: int, quest_data: QuestData)

## Registry of all loaded quest definitions, keyed by quest_id.
var _quest_registry: Dictionary = {}

## Active quests per player: { player_id: { quest_id: QuestData (duplicated) } }
var _active_quests: Dictionary = {}

## Completed quest IDs per player: { player_id: [quest_id, ...] }
var _completed_quests: Dictionary = {}

func _ready() -> void:
	_load_quest_registry()

func _load_quest_registry() -> void:
	var dir := DirAccess.open("res://questManager/resources")
	if not dir:
		push_warning("QuestManager: Could not open quest resources folder")
		return
	dir.list_dir_begin()
	var file_name: String = dir.get_next()
	while file_name != "":
		if not dir.current_is_dir() and file_name.ends_with(".tres"):
			var path: String = "res://questManager/resources/" + file_name
			var resource: QuestData = load(path)
			if resource:
				_quest_registry[resource.quest_id] = resource
				print("QuestManager: Registered quest ", resource.quest_id)
		file_name = dir.get_next()
	dir.list_dir_end()

## Get a quest definition by ID.
func get_quest(quest_id: String) -> QuestData:
	return _quest_registry.get(quest_id)

## Get all registered quests.
func get_all_quests() -> Array:
	return _quest_registry.values()

## Check if a player can start a quest (prerequisites met, not already active/completed).
func can_start_quest(player_id: int, quest_id: String) -> bool:
	var quest: QuestData = get_quest(quest_id)
	if not quest:
		return false
	# Already active?
	if _active_quests.get(player_id, {}).has(quest_id):
		return false
	# Already completed and not repeatable?
	if not quest.repeatable and _is_completed(player_id, quest_id):
		return false
	# Prerequisites met?
	for prereq_id: String in quest.prerequisites:
		if not _is_completed(player_id, prereq_id):
			return false
	return true

## Check if a player has completed a quest.
func _is_completed(player_id: int, quest_id: String) -> bool:
	var completed: Array = _completed_quests.get(player_id, [])
	return quest_id in completed

## Get active quests for a player.
func get_active_quests(player_id: int) -> Array:
	var active: Dictionary = _active_quests.get(player_id, {})
	return active.values()

## Get available quests for a player (not started, prerequisites met).
func get_available_quests(player_id: int) -> Array:
	var available: Array = []
	for quest: QuestData in get_all_quests():
		if can_start_quest(player_id, quest.quest_id):
			available.append(quest)
	return available

## Start a quest for a player (server-side).
func start_quest(player_id: int, quest_id: String) -> bool:
	if not can_start_quest(player_id, quest_id):
		return false
	var quest: QuestData = get_quest(quest_id)
	if not quest:
		return false
	# Duplicate so we can track progress without modifying the original resource.
	var quest_copy: QuestData = quest.duplicate()
	if not _active_quests.has(player_id):
		_active_quests[player_id] = {}
	_active_quests[player_id][quest_id] = quest_copy
	quest_started.emit(player_id, quest_copy)
	print("QuestManager: Player ", player_id, " started quest ", quest_id)
	return true

## Add progress to an objective (server-side).
func add_progress(player_id: int, quest_id: String, objective_index: int, amount: int) -> bool:
	var active: Dictionary = _active_quests.get(player_id, {})
	var quest: QuestData = active.get(quest_id)
	if not quest:
		return false
	if objective_index < 0 or objective_index >= quest.objectives.size():
		return false
	var objective: QuestObjective = quest.objectives[objective_index]
	objective.current_amount += amount
	objective.current_amount = min(objective.current_amount, objective.required_amount)
	objective_updated.emit(player_id, quest)
	# Check if all objectives are now complete — auto-complete.
	if _all_objectives_complete(quest):
		complete_quest(player_id, quest_id)
	return true

## Complete a quest and distribute rewards (server-side).
func complete_quest(player_id: int, quest_id: String) -> bool:
	var active: Dictionary = _active_quests.get(player_id, {})
	var quest: QuestData = active.get(quest_id)
	if not quest:
		return false
	if not _all_objectives_complete(quest):
		return false
	# Remove from active.
	active.erase(quest_id)
	# Mark as completed.
	if not _completed_quests.has(player_id):
		_completed_quests[player_id] = []
	_completed_quests[player_id].append(quest_id)
	# Distribute rewards.
	_distribute_rewards(player_id, quest)
	quest_completed.emit(player_id, quest)
	print("QuestManager: Player ", player_id, " completed quest ", quest_id)
	return true

## Check if all objectives of a quest are complete.
func _all_objectives_complete(quest: QuestData) -> bool:
	for objective: QuestObjective in quest.objectives:
		if not objective.is_complete():
			return false
	return true

## Distribute rewards to a player.
func _distribute_rewards(player_id: int, quest: QuestData) -> void:
	var player: Player = _get_player_by_id(player_id)
	if not player:
		push_warning("QuestManager: Could not find player ", player_id)
		return
	for reward: QuestReward in quest.rewards:
		match reward.type:
			QuestReward.Type.GOLD:
				player.gold += reward.amount
			QuestReward.Type.XP:
				player.combat.experience.add_experience_points(reward.amount)
			QuestReward.Type.ITEM:
				if reward.reward_item:
					player.inventory.add_item(reward.reward_item, reward.amount)

## Find a player node by multiplayer ID.
func _get_player_by_id(player_id: int) -> Player:
	var root: Node = get_tree().get_root()
	for child: Node in root.get_children():
		if child is Player and child.id == player_id:
			return child
	return null

## Report a kill to all active quests with matching kill objectives.
## Call from enemy death handlers (server-side).
func report_kill(enemy_class: String) -> void:
	for player_id: int in _active_quests:
		var quests: Dictionary = _active_quests[player_id]
		for quest_id: String in quests:
			var quest: QuestData = quests[quest_id]
			for i: int in quest.objectives.size():
				var obj: QuestObjective = quest.objectives[i]
				if obj.type == QuestObjective.Type.KILL and obj.target_enemy == enemy_class:
					add_progress(player_id, quest_id, i, 1)

## Report an item collected to all active quests with matching collect objectives.
## Call when items are added to inventory (server-side).
func report_item_collected(item: ItemResource) -> void:
	if not item:
		return
	for player_id: int in _active_quests:
		var quests: Dictionary = _active_quests[player_id]
		for quest_id: String in quests:
			var quest: QuestData = quests[quest_id]
			for i: int in quest.objectives.size():
				var obj: QuestObjective = quest.objectives[i]
				if obj.type == QuestObjective.Type.COLLECT and obj.target_item == item:
					add_progress(player_id, quest_id, i, 1)

## Report visiting a location to all active quests with matching visit objectives.
func report_visit(location_name: String) -> void:
	for player_id: int in _active_quests:
		var quests: Dictionary = _active_quests[player_id]
		for quest_id: String in quests:
			var quest: QuestData = quests[quest_id]
			for i: int in quest.objectives.size():
				var obj: QuestObjective = quest.objectives[i]
				if obj.type == QuestObjective.Type.VISIT and obj.target_location == location_name:
					add_progress(player_id, quest_id, i, 1)

# ---------------------------------------------------------------------------
# RPCs — Multiplayer synchronisation
# ---------------------------------------------------------------------------

## Client requests to start a quest.
@rpc("any_peer", "reliable", "call_remote")
func rpc_request_start_quest(quest_id: String) -> void:
	if not multiplayer.is_server():
		return
	var sender_id: int = multiplayer.get_remote_sender_id()
	if start_quest(sender_id, quest_id):
		rpc_sync_quest_state.rpc(sender_id)

## Client requests progress on an objective.
@rpc("any_peer", "reliable", "call_remote")
func rpc_request_progress(quest_id: String, objective_index: int, amount: int) -> void:
	if not multiplayer.is_server():
		return
	var sender_id: int = multiplayer.get_remote_sender_id()
	add_progress(sender_id, quest_id, objective_index, amount)
	rpc_sync_quest_state.rpc(sender_id)

## Client requests to complete a quest.
@rpc("any_peer", "reliable", "call_remote")
func rpc_request_complete_quest(quest_id: String) -> void:
	if not multiplayer.is_server():
		return
	var sender_id: int = multiplayer.get_remote_sender_id()
	if complete_quest(sender_id, quest_id):
		rpc_sync_quest_state.rpc(sender_id)

## Server syncs quest state to a specific client.
@rpc("authority", "reliable", "call_remote")
func rpc_sync_quest_state(player_id: int) -> void:
	# Only the target client processes this.
	if multiplayer.get_unique_id() != player_id:
		return
	# Rebuild local cache from server state.
	var active: Array = get_active_quests(player_id)
	for quest: QuestData in active:
		objective_updated.emit(player_id, quest)
