extends Node3D

@onready var animation_tree: AnimationTree = %AnimationTree
@onready var state_machine: AnimationNodeStateMachinePlayback = animation_tree.get(&"parameters/StateMachine/playback")

signal footstep(intensity: float)
signal waved

var tilt: float = 0.0: set = _set_tilt
var squash_and_stretch: float = 1.0: set = _set_squash_and_stretch

## Left-hand anchor for held items (fishing rod, tools). Mirrors dude_visual's
## left_hand so the player's fishing code works unchanged. godot_plush has no
## dedicated hand bone, so anchor to the left forearm; stays null if the bone
## is missing (the player guards access with `if skin.left_hand:`).
var left_hand: Node3D

func _ready() -> void:
	var skeleton := get_node_or_null("GodotPlushModel/Rig/Skeleton3D") as Skeleton3D
	if skeleton != null and skeleton.find_bone(&"DEF-forearm.L") >= 0:
		var attachment := BoneAttachment3D.new()
		attachment.name = &"LeftHandAnchor"
		attachment.bone_name = &"DEF-forearm.L"
		skeleton.add_child(attachment)
		left_hand = attachment

func _set_tilt(value: float) -> void:
	tilt = clamp(value, -1.0, 1.0)
	animation_tree.set(&"parameters/TiltAmount/blend_position", tilt)

func set_state(state_name: String) -> void:
	state_machine.travel(state_name)

func wave() -> void:
	waved.emit()
	animation_tree.set(&"parameters/WaveOneShot/request", true)

func is_waving() -> bool:
	return animation_tree.get(&"parameters/WaveOneShot/active")

## Fishing cast. godot_plush has no fishing one-shot animation yet; reuse the
## wave one-shot as a placeholder until a dedicated fishing animation is authored.
func fish() -> void:
	wave()

func _set_squash_and_stretch(value: float) -> void:
	squash_and_stretch = value
	var negative: float = 1.0 + (1.0 - squash_and_stretch)
	scale = Vector3(negative, squash_and_stretch, negative)

func emit_footstep(intensity: float = 1.0) -> void:
	footstep.emit(intensity)
