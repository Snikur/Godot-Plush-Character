class_name ItemBuffBonus
extends Resource

## Metadata describing a buff granted by an item — the shared shape used by
## equipment (ItemResource.on_equip_buff) and consumables
## (ItemOnUseApplyBuff.buff). The Buffs registry owns all application logic;
## this resource only carries the parameters.

## Buff effect key (see BuffRegistry._apply_stat / get_buff_stat).
@export var buff_type: StringName = &""
## Effect magnitude per stack (e.g. 2.0 = +2 channel ticks).
@export var amount: float = 0.0
## Duration in seconds; <= 0 = permanent (equipment passive).
@export var duration: float = 10.0
@export var is_debuff: bool = false
## Instance identity within the target: (buff_type, source). &"" falls back to
## buff_type. Distinct sources sharing a type stack as separate instances.
@export var source: StringName = &""
## How re-application of the same (type, source) combines with the existing
## instance. The channeling potion uses REFRESH: drinking again resets the
## 10s window instead of adding a stack.
@export var combine_mode: BuffInstance.CombineMode = BuffInstance.CombineMode.REFRESH_AND_STACK
