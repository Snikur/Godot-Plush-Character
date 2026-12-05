## ExperienceComponent
## Manages XP, leveling, and character stats.
## Pure logic — no scene nodes.

class_name ExperienceComponent
extends RefCounted

signal leveled_up(level: int)

var level: int = 1
var experience: int = 0
var required_experience: int = 100

## Character stats
var strength: int = 10
var agility: int = 10
var intelligence: int = 10
var mp5: int = 10
var hp5: int = 10
var stamina: int = 13
var magic_resistance: int = 10
var poison_resistance: int = 10

func _init() -> void:
	pass

func add_experience_points(points: int) -> int:
	experience += points
	if experience >= required_experience:
		required_experience = floori(required_experience * 1.23)
		level += 1
		var rest: int = experience - required_experience
		experience = 0
		calculate_stats()
		add_experience_points(rest)
		leveled_up.emit(level)
	return experience

func calculate_stats() -> void:
	# Override in subclasses for custom stat calculations
	pass

func get_health_from_stats() -> int:
	return floori(stamina * 10)
