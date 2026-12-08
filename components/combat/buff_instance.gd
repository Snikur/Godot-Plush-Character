class_name BuffInstance
extends RefCounted

## One active buff/debuff on an entity. Created and owned by the Buffs registry.

var uid: int = 0
var buff_type: StringName = &""
var amount: float = 0.0
var duration: float = 0.0
var remaining: float = 0.0
var stacks: int = 1
var is_debuff: bool = false

## Client-side only: ms timestamp when this buff was received on the owner
## peer, used for smooth UI duration bars.
var started_at_ms: int = 0

func _init(uid: int = 0, buff_type: StringName = &"", amount: float = 0.0, duration: float = 0.0, is_debuff: bool = false) -> void:
	self.uid = uid
	self.buff_type = buff_type
	self.amount = amount
	self.duration = duration
	self.remaining = duration
	self.is_debuff = is_debuff
