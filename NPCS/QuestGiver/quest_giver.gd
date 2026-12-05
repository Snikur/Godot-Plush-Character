class_name QuestGiver
extends Node3D

@onready var quest: Quest = $Quest
@onready var trigger_area: Area3D = $Area3D

func _ready() -> void:
	trigger_area.body_entered.connect(_on_body_entered)

func _on_body_entered(body: Node3D) -> void:
	if body is Player and body.id == multiplayer.get_unique_id():
		if quest.quest_status == quest.QuestStatus.AVAILABLE:
			quest.start_quest()
		elif quest.quest_status == quest.QuestStatus.REACHED_GOAL:
			quest.finish_quest()
