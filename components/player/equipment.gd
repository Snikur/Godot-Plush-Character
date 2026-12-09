class_name Equipment
extends Node

## Rudimentary equipment: a slot -> item dictionary, owner-peer UI state
## mirrored by a server-side copy for authoritative buff application.
##
## Flow (owner peer): equip()/unequip() update the local dict + inventory UI
## immediately, then either apply the item's buff locally (host) or via
## ownership-validated RPCs to the server. The server's dict exists so
## equipment buffs survive death (the died handler calls reapply_buffs()
## after Buffs.clear_buffs()).
##
## Items cross the RPC boundary as resource paths: RPCs cannot carry
## Resources, and every peer has the same .tres files, so load() resolves to
## the same shared instance. Buffs themselves are server-authoritative —
## clients never mutate stat state.

signal equipment_changed

## All equipment slots. Adding a slot = adding an entry here; the Character
## panel and equip validation follow automatically.
const SLOTS: Array[StringName] = [&"gloves"]

var player: Player

## slot: StringName -> ItemResource. Owner peer: UI state. Server:
## authoritative (drives death re-application + buff removal).
var equipped: Dictionary = {}

func _ready() -> void:
	player = get_parent() as Player

# ------------------------------------------------------------- owner-side API

## Owner peer: equip an item from the bag into its slot. Returns false when
## the request is invalid (wrong slot, slot occupied, missing metadata).
func equip(slot: StringName, item: ItemResource) -> bool:
	if item == null or item.equipment_slot != slot or equipped.has(slot):
		return false
	var bonus := item.on_equip_buff
	if bonus == null or bonus.buff_type == &"":
		push_warning("Equipment: '%s' has no equip buff metadata" % item.item_name)
		return false
	var inv := player.inventory
	if inv != null and not inv.remove_item(item):
		push_warning("Equipment: could not remove %s from bag" % item.item_name)
		return false
	equipped[slot] = item
	equipment_changed.emit()
	if multiplayer.is_server():
		_apply_equip_buff(slot, item)
	else:
		equip_request.rpc_id(1, slot, item.resource_path)
	return true

## Owner peer: unequip a slot back into the bag (blocked when the bag is full).
func unequip(slot: StringName) -> bool:
	if not equipped.has(slot):
		return false
	var item: ItemResource = equipped[slot]
	var inv := player.inventory
	if inv != null and not inv.has_space():
		push_warning("Equipment: bag full — cannot unequip %s" % item.item_name)
		return false
	equipped.erase(slot)
	if inv != null:
		inv.add_item(item, 1)
	equipment_changed.emit()
	if multiplayer.is_server():
		_apply_unequip_buff(slot, item)
	else:
		unequip_request.rpc_id(1, slot)
	return true

## Owner peer: request use of a consumable item. The server is the source of
## truth for buff parameters — it loads the item from its resource path and
## reads the ItemBuffBonus from the item's own metadata, so a client can never
## send arbitrary magnitudes. Host applies directly; clients route through the
## ownership-validated RPC.
func request_item_use(item: ItemResource) -> void:
	if item == null:
		return
	if multiplayer.is_server():
		_apply_item_use(item)
	else:
		use_item_request.rpc_id(1, item.resource_path)

# ---------------------------------------------------------------- server side

## Server: a client owns this equipment and requests an equip. Ownership is
## validated against the player's network id; the item is resolved from its
## resource path (the same shared .tres every peer has).
@rpc("any_peer", "reliable")
func equip_request(slot: StringName, item_path: String) -> void:
	if not multiplayer.is_server():
		return
	if multiplayer.get_remote_sender_id() != player.id:
		return
	var item := load(item_path) as ItemResource
	if item == null or item.equipment_slot != slot or equipped.has(slot):
		return
	equipped[slot] = item
	_apply_equip_buff(slot, item)

@rpc("any_peer", "reliable")
func unequip_request(slot: StringName) -> void:
	if not multiplayer.is_server():
		return
	if multiplayer.get_remote_sender_id() != player.id:
		return
	if not equipped.has(slot):
		return
	var item: ItemResource = equipped[slot]
	equipped.erase(slot)
	_apply_unequip_buff(slot, item)

## Server: a client owns this equipment and requests use of a consumable item.
## The buff is read from the item resource's own action metadata (never from
## the request), so a modified client cannot grant itself arbitrary magnitudes.
@rpc("any_peer", "reliable")
func use_item_request(item_path: String) -> void:
	if not multiplayer.is_server():
		return
	if multiplayer.get_remote_sender_id() != player.id:
		return
	var item := load(item_path) as ItemResource
	if item == null:
		return
	_apply_item_use(item)

## Server: apply every ItemOnUseApplyBuff action's bonus on this item.
func _apply_item_use(item: ItemResource) -> void:
	for action in item.actions:
		var apply_action := action as ItemOnUseApplyBuff
		if apply_action != null and apply_action.buff != null:
			var bonus: ItemBuffBonus = apply_action.buff
			_apply_buff(bonus.buff_type, bonus.amount, bonus.duration, bonus.is_debuff, bonus.source, int(bonus.combine_mode))

## Server: re-apply every equipped item's buff. Called after death clears all
## buffs so gear passives survive respawn.
func reapply_buffs() -> void:
	if not multiplayer.is_server():
		return
	for slot in equipped:
		var item: ItemResource = equipped[slot]
		if item != null and item.on_equip_buff != null:
			_apply_equip_buff(slot, item)

func _apply_equip_buff(slot: StringName, item: ItemResource) -> void:
	var bonus := item.on_equip_buff
	if bonus != null:
		_apply_buff(bonus.buff_type, bonus.amount, bonus.duration, bonus.is_debuff, bonus.source, int(bonus.combine_mode))

func _apply_unequip_buff(slot: StringName, item: ItemResource) -> void:
	var bonus := item.on_equip_buff
	if bonus != null and bonus.buff_type != &"":
		Buffs.remove_buff(player, bonus.buff_type, bonus.source)

func _apply_buff(buff_type: StringName, amount: float, duration: float, is_debuff: bool, source: StringName, combine_mode: int) -> void:
	Buffs.apply_buff(player, buff_type, amount, duration, is_debuff, source, combine_mode)
