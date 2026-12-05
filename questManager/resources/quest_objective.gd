## QuestObjective
## Defines a single objective within a quest.
## Stored as a sub-resource inside a QuestData resource.

class_name QuestObjective
extends Resource

enum Type {
	KILL,
	COLLECT,
	VISIT
}

## The kind of objective this is
@export var type: Type = Type.KILL
## Human-readable description shown in the quest log
@export var description: String = "Kill 5 wolves"

## Target enemy class_name for KILL objectives (e.g. "Enemy")
@export var target_enemy: String = ""
## Item resource to collect for COLLECT objectives
@export var target_item: ItemResource = null
## Location name for VISIT objectives (matched by QuestLocation.name)
@export var target_location: String = ""

## How many are needed to complete this objective
@export var required_amount: int = 1

## Runtime progress — not saved to .tres
var current_amount: int = 0

## Returns true when current_amount >= required_amount
func is_complete() -> bool:
	return current_amount >= required_amount
