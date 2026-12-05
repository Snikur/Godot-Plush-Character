## QuestTracker
## HUD element showing current active quest objectives.
## Top-left corner, auto-updates from QuestManager signals.

extends CanvasLayer

@onready var vbox: VBoxContainer = $Panel/Margin/VBox
@onready var title_label: Label = $Panel/Margin/VBox/TitleLabel
@onready var objectives_container: VBoxContainer = $Panel/Margin/VBox/ObjectivesContainer

var _player_id: int = 1
var _current_quest: Resource = null

func _ready() -> void:
	visible = false
	QuestManager.quest_started.connect(_on_quest_started)
	QuestManager.quest_completed.connect(_on_quest_completed)
	QuestManager.objective_updated.connect(_on_objective_updated)

func _on_quest_started(player_id: int, quest_data: Resource) -> void:
	_current_quest = quest_data
	_refresh()

func _on_quest_completed(player_id: int, quest_data: Resource) -> void:
	if _current_quest and _current_quest.quest_id == quest_data.quest_id:
		# Check if there are other active quests
		var active: Array = QuestManager.get_active_quests(_player_id)
		if active.is_empty():
			visible = false
			_current_quest = null
		else:
			_current_quest = active[0]
			_refresh()

func _on_objective_updated(player_id: int, quest_data: Resource) -> void:
	if _current_quest and _current_quest.quest_id == quest_data.quest_id:
		_current_quest = quest_data
		_refresh()

func _refresh() -> void:
	if not _current_quest:
		visible = false
		return

	visible = true
	title_label.text = _current_quest.title

	# Clear old objectives
	for child: Node in objectives_container.get_children():
		child.queue_free()

	# Add objective labels
	for obj: Resource in _current_quest.objectives:
		var label: Label = Label.new()
		var progress: String = str(obj.current_amount) + "/" + str(obj.required_amount)
		label.text = obj.description + " (" + progress + ")"
		objectives_container.add_child(label)
