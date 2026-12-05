## QuestReward
## Defines a single reward granted on quest completion.
## Stored as a sub-resource inside a QuestData resource.

class_name QuestReward
extends Resource

enum Type {
	GOLD,
	XP,
	ITEM
}

## The kind of reward
@export var type: Type = Type.GOLD
## Amount of gold, XP, or item count
@export var amount: int = 100

## Item resource to grant when type is ITEM
@export var reward_item: ItemResource = null
