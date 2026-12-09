class_name ItemOnUseApplyBuff
extends ItemOnUse

## Consumable action: grants the user an ItemBuffBonus through the Buffs
## registry. Buffs are server-authoritative: the item's own metadata is the
## source of truth — the client routes the item (by resource path) to
## Equipment, and the server reads the buff from the loaded resource, never
## from client-sent primitives.

@export var buff: ItemBuffBonus = null

func on_use(inventory: Inventory, item: ItemResource) -> bool:
	if buff == null or buff.buff_type == &"":
		push_warning("ItemOnUseApplyBuff: missing buff metadata")
		return false
	var player: Player = inventory.parent
	if player == null or player.equipment == null:
		return false
	player.equipment.request_item_use(item)
	return true
