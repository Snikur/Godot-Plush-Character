## QuestEntry
## Single quest row in the quest log. Shows title, objectives, and action button.

class_name QuestEntry
extends VBoxContainer

signal start_requested(quest_id: String)
signal complete_requested(quest_id: String)

enum Mode { ACTIVE, AVAILABLE, COMPLETED }

@onready var title_label: Label = %TitleLabel
@onready var desc_label: Label = %DescLabel
@onready var objectives_label: Label = %ObjectivesLabel
@onready var action_button: Button = %ActionButton

var _quest: Resource
var _mode: Mode

func set_quest(quest: Resource, mode: Mode) -> void:
	_quest = quest
	_mode = mode
	title_label.text = quest.title
	desc_label.text = quest.description
	_update_objectives()
	_update_button()

func _update_objectives() -> void:
	var lines: PackedStringArray = []
	for i: int in _quest.objectives.size():
		var obj: Resource = _quest.objectives[i]
		var progress: String = str(obj.current_amount) + "/" + str(obj.required_amount)
		lines.append(obj.description + " (" + progress + ")")
	objectives_label.text = "\n".join(lines)

func _update_button() -> void:
	match _mode:
		Mode.AVAILABLE:
			action_button.text = "Accept Quest"
			action_button.pressed.connect(func() -> void: start_requested.emit(_quest.quest_id))
		Mode.ACTIVE:
			if _all_complete():
				action_button.text = "Turn In"
				action_button.pressed.connect(func() -> void: complete_requested.emit(_quest.quest_id))
			else:
				action_button.text = "In Progress"
				action_button.disabled = true
		Mode.COMPLETED:
			action_button.text = "Completed"
			action_button.disabled = true

func _all_complete() -> bool:
	for obj: Resource in _quest.objectives:
		if not obj.is_complete():
			return false
	return true
