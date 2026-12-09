class_name ItemOnUse
extends Resource

## Returns true when the action did something, so the caller can consume the
## item; false when it bailed (missing metadata, no player) — a no-op must not
## consume a consumable unit.
func on_use(_inventory: Inventory, _item: ItemResource) -> bool:
	print("I used item!")
	return true
