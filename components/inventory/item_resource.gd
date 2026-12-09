class_name ItemResource
extends Resource

enum Rarity {
	UNCOMMON,
	COMMON,
	RARE,
	EPIC,
	LEGENDARY
}

@export var icon: Texture = null
@export var rarity: Rarity = Rarity.UNCOMMON
@export var item_name: String = "Minor Healing Potion"
@export var item_level: int = 5
@export var description: String = "Use: Restores 70 to 90 health. (2 Min Cooldown)"
@export var cooldown: int = 120
@export var max_stack: int = 5
@export var sell_price: int = 10507
@export var actions: Array[ItemOnUse]

@export_group("Equipment")
## Non-empty = this item can be equipped into the named slot (see Equipment).
## Empty = bag-only consumable/material.
@export var equipment_slot: StringName = &""
## Buff applied while the item is equipped (server-authoritative via Buffs).
## Null for consumables — those grant buffs through their on-use actions.
@export var on_equip_buff: ItemBuffBonus = null
