## QuestLog
## Toggleable quest log panel (press J).
## Shows active, available, and completed quests.

extends CanvasLayer

signal quest_started_request(quest_id: String)
signal quest_complete_request(quest_id: String)

@onready var vbox: VBoxContainer = $Panel/Margin/VBox
@onready var tab_container: TabContainer = $Panel/Margin/VBox/TabContainer
@onready var active_list: VBoxContainer = $Panel/Margin/VBox/TabContainer/Active
@onready var available_list: VBoxContainer = $Panel/Margin/VBox/TabContainer/Available
@onready var completed_list: VBoxContainer = $Panel/Margin/VBox/TabContainer/Completed

const QuestEntryScene = preload("res://questManager/ui/quest_entry.tscn")
const QuestEntry = preload("res://questManager/ui/quest_entry.gd")

var _player_id: int = 1
var _is_visible: bool = false

func _ready() -> void:
	visible = false
	QuestManager.quest_started.connect(_on_quest_started)
	QuestManager.quest_completed.connect(_on_quest_completed)
	QuestManager.objective_updated.connect(_on_objective_updated)

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(&"quest_log"):
		toggle()

func toggle() -> void:
	_is_visible = !_is_visible
	visible = _is_visible
	if _is_visible:
		_refresh()

func _refresh() -> void:
	_clear_lists()
	_populate_active()
	_populate_available()
	_populate_completed()

func _clear_lists() -> void:
	for child: Node in active_list.get_children():
		child.queue_free()
	for child: Node in available_list.get_children():
		child.queue_free()
	for child: Node in completed_list.get_children():
		child.queue_free()

func _populate_active() -> void:
	var active: Array = QuestManager.get_active_quests(_player_id)
	if active.is_empty():
		_add_placeholder(active_list, "No active quests")
		return
	for quest: Resource in active:
		var entry = QuestEntryScene.instantiate()
		entry.set_quest(quest, QuestEntry.Mode.ACTIVE)
		entry.start_requested.connect(func(qid: String) -> void: quest_started_request.emit(qid))
		entry.complete_requested.connect(func(qid: String) -> void: quest_complete_request.emit(qid))
		active_list.add_child(entry)

func _populate_available() -> void:
	var available: Array = QuestManager.get_available_quests(_player_id)
	if available.is_empty():
		_add_placeholder(available_list, "No available quests")
		return
	for quest: Resource in available:
		var entry = QuestEntryScene.instantiate()
		entry.set_quest(quest, QuestEntry.Mode.AVAILABLE)
		entry.start_requested.connect(func(qid: String) -> void: quest_started_request.emit(qid))
		available_list.add_child(entry)

func _populate_completed() -> void:
	# For now, show a placeholder until we track completed quests properly
	_add_placeholder(completed_list, "Completed quests will appear here")

func _add_placeholder(container: VBoxContainer, text: String) -> void:
	var label: Label = Label.new()
	label.text = text
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.modulate = Color(0.5, 0.5, 0.5, 1.0)
	container.add_child(label)

func _on_quest_started(player_id: int, quest_data: Resource) -> void:
	if _is_visible:
		_refresh()

func _on_quest_completed(player_id: int, quest_data: Resource) -> void:
	if _is_visible:
		_refresh()

func _on_objective_updated(player_id: int, quest_data: Resource) -> void:
	if _is_visible:
		_refresh()
