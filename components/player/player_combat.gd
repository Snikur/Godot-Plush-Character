extends CombatComponent

@onready var health_bar: ProgressBar = %HealthBar
@onready var mana_bar: ProgressBar = %ManaBar
@onready var experience_bar: ProgressBar = $CanvasLayer/HBoxContainer/ExperienceBar
@onready var level_label: Label = $CanvasLayer/HBoxContainer/Level

func update_label() -> void:
	super.update_label()
	health_bar.max_value = health.max_health
	health_bar.value = health.health
	mana_bar.max_value = mana.max_mana
	mana_bar.value = mana.mana

	level_label.text = "Level " + str(experience.level)
	experience_bar.value = experience.experience
	experience_bar.max_value = experience.required_experience
