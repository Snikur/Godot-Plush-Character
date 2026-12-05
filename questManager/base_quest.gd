class_name Quest
extends Node

enum QuestStatus {
	AVAILABLE,
	STARTED,
	REACHED_GOAL,
	FINISHED,
}

var quest_name: String
var quest_description: String
var reached_goal_text: String
var quest_status: QuestStatus = QuestStatus.AVAILABLE

func start_quest() -> void:
	if quest_status == QuestStatus.AVAILABLE:
		quest_status = QuestStatus.STARTED
		QuestManager.show_quest(quest_name, quest_description)

func update_quest() -> void:
	if quest_status == QuestStatus.STARTED:
		quest_status = QuestStatus.REACHED_GOAL
		QuestManager.update_description(reached_goal_text)

func finish_quest() -> void:
	if quest_status == QuestStatus.REACHED_GOAL:
		quest_status = QuestStatus.FINISHED
		QuestManager.hide_quest()
