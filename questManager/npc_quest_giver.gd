## NpcQuestGiver
## Attach to an NPC's root node. Detects player proximity and offers quests.
## Player interacts via the "interact" input action.

class_name NpcQuestGiver
extends Node3D

signal interaction_available(quest_giver: NpcQuestGiver)
signal interaction_hidden

@export var interaction_range: float = 2.0
@export var quests: Array[QuestData] = []

var _player: Player = null
var _in_range: bool = false
var _interaction_label: InteractionLabel = null

func _ready() -> void:
	_create_interaction_area()

func _create_interaction_area() -> void:
	var area: Area3D = Area3D.new()
	area.name = "QuestArea"
	area.monitorable = false
	area.monitoring = true

	var shape: CollisionShape3D = CollisionShape3D.new()
	var sphere: SphereShape3D = SphereShape3D.new()
	sphere.radius = interaction_range
	shape.shape = sphere
	area.add_child(shape)

	area.body_entered.connect(_on_body_entered)
	area.body_exited.connect(_on_body_exited)

	add_child(area)

func _on_body_entered(body: Node3D) -> void:
	if body is Player:
		_player = body
		_in_range = true
		interaction_available.emit(self)

func _on_body_exited(body: Node3D) -> void:
	if body is Player:
		_player = null
		_in_range = false
		interaction_hidden.emit()

func _unhandled_input(event: InputEvent) -> void:
	if not _in_range:
		return
	if event.is_action_pressed(&"interact"):
		_offer_quests()

func _offer_quests() -> void:
	if not _player:
		return
	# Emit available quests for UI to handle
	var available: Array[QuestData] = []
	for quest: QuestData in quests:
		if QuestManager.can_start_quest(_player.id, quest.quest_id):
			available.append(quest)
	# Also check if player has active quests from this NPC that are complete
	for quest: QuestData in quests:
		var active_quests: Array = QuestManager.get_active_quests(_player.id)
		for active: QuestData in active_quests:
			if active.quest_id == quest.quest_id:
				if _all_objectives_complete(active):
					# Quest is complete, offer turn-in
					QuestManager.rpc_request_complete_quest(quest.quest_id)
	# Signal UI to show available quests
	if available.size() > 0:
		# TODO: Show quest selection UI
		print("NpcQuestGiver: Offering ", available.size(), " quests to player ", _player.id)

func _all_objectives_complete(quest: QuestData) -> bool:
	for objective: QuestObjective in quest.objectives:
		if not objective.is_complete():
			return false
	return true
