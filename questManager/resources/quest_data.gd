## QuestData
## Data-driven quest definition. All quest content lives in .tres files.
## No code changes needed to add new quests.

class_name QuestData
extends Resource

## Unique identifier for this quest (e.g. "kill_5_wolves")
@export var quest_id: String = ""
## Shown as the quest title in UI
@export var title: String = "New Quest"
## Shown when accepting or viewing the quest
@export var description: String = "Quest description goes here."

## Objectives the player must complete
@export var objectives: Array[QuestObjective] = []
## Rewards granted on completion
@export var rewards: Array[QuestReward] = []

## Quest IDs that must be completed before this one can start
@export var prerequisites: Array[String] = []
## Whether the quest can be accepted again after completion
@export var repeatable: bool = false
