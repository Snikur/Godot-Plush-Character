class_name BuffInstance
extends RefCounted

## One active buff/debuff on an entity. Created and owned by the Buffs registry.

## How re-applying the same (buff_type, source) combines with the existing
## instance. Chosen by the applying source (item metadata), not by the registry.
enum CombineMode {
	## Reset duration; amount/stacks unchanged.
	REFRESH,
	## stacks +1 (capped); duration unchanged.
	STACK,
	## stacks +1 AND reset duration. Default — the registry's original behavior.
	REFRESH_AND_STACK,
}

var uid: int = 0
var buff_type: StringName = &""
## Instance identity within a target: (buff_type, source). Empty source falls
## back to buff_type at apply time, so distinct items (gear vs. consumable) can
## share a buff type and stack as separate instances.
var source: StringName = &""
var amount: float = 0.0
## duration <= 0 means permanent: never ticks down, never expires (equipment).
var duration: float = 0.0
var remaining: float = 0.0
var stacks: int = 1
var is_debuff: bool = false

## Client-side only: ms timestamp when this buff was received on the owner
## peer, used for smooth UI duration bars.
var started_at_ms: int = 0

func _init(uid: int = 0, buff_type: StringName = &"", amount: float = 0.0, duration: float = 0.0, is_debuff: bool = false, source: StringName = &"") -> void:
	self.uid = uid
	self.buff_type = buff_type
	self.source = source
	self.amount = amount
	self.duration = duration
	self.remaining = duration
	self.is_debuff = is_debuff
