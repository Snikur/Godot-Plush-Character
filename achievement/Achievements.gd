class_name AchievementsScript
extends CanvasLayer

const ACHIEVEMENTS_PATH := "res://achievement/achievements.json"

var _achievements: Dictionary = {}

@onready var title_label: Label = $Panel/VBoxContainer/Title
@onready var description_label: Label = $Panel/VBoxContainer/Description
@onready var timer: Timer = $Timer

func _ready() -> void:
	visible = false
	_load_achievements()
	timer.timeout.connect(_on_timer_timeout)


func modify_achievement(achievement_name: StringName, increment: bool = true) -> void:
	if not _achievements.has(achievement_name):
		push_warning("Achievement '%s' not found." % achievement_name)
		return

	var achievement: Dictionary = _achievements[achievement_name]
	if achievement.get("completed", false):
		return

	if increment:
		achievement["currentAmount"] += 1

	if achievement["currentAmount"] >= achievement["neededAmount"]:
		achievement["completed"] = true
		_show_notification(achievement)
		_save_achievements()


func _load_achievements() -> void:
	var file := FileAccess.open(ACHIEVEMENTS_PATH, FileAccess.READ)
	if file:
		var data: Variant = JSON.parse_string(file.get_as_text())
		if data is Dictionary:
			_achievements = data
		file.close()


func _save_achievements() -> void:
	var file := FileAccess.open(ACHIEVEMENTS_PATH, FileAccess.WRITE)
	if file:
		file.store_string(JSON.stringify(_achievements, "\t"))
		file.close()


func _show_notification(achievement: Dictionary) -> void:
	title_label.text = achievement.get("name", "Achievement Unlocked!")
	description_label.text = achievement.get("description", "")
	visible = true
	timer.start()


func _on_timer_timeout() -> void:
	visible = false
