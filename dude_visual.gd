extends Node3D

@onready var animation_tree: AnimationTree = %AnimationTree
@onready var state_machine: AnimationNodeStateMachinePlayback = animation_tree.get(&"parameters/StateMachine/playback")
var left_hand: Node3D
var left_mesh: MeshInstance3D

signal fishing

var squash_and_stretch: float = 1.0: set = _set_squash_and_stretch

func _enter_tree() -> void:
	# The FBX importer wraps the skeleton in an extra "Armature" node, which
	# breaks the "Skeleton3D:bone" animation track paths. _unwrap_skeleton()
	# reparents Skeleton3D to the scene root. It must run before the active
	# AnimationTree / AnimationPlayer resolve those tracks in their _ready — and
	# those are CHILDREN of this node, so their bottom-up _ready fires BEFORE this
	# node's _ready (where the unwrap used to live). _enter_tree for the whole
	# subtree completes before any _ready, so unwrapping here puts Skeleton3D at
	# the root in time. _unwrap_skeleton is idempotent; the _ready call is kept.
	_unwrap_skeleton()

func _ready() -> void:
	_unwrap_skeleton()
	left_hand = get_node_or_null("Skeleton3D/BoneAttachment3D/LeftAnchorPoint")
	left_mesh = get_node_or_null("Skeleton3D/BoneAttachment3D/LeftAnchorPoint/Mesh")

## Godot's FBX importer wraps the Blender re-export's skeleton in an extra
## "Armature" Node3D (Dude/Armature/Skeleton3D); the original Mixamo FBX did not.
## Animation track paths ("Skeleton3D:bone") and the hand-anchor instance edits
## target "Skeleton3D" directly, so unwrap at startup: reparent Skeleton3D to the
## scene root and free the empty wrapper. Every node is identity-scaled (FBX
## scales are baked at import), so this is transform-safe.
func _unwrap_skeleton() -> void:
	var arm := get_node_or_null("Armature")
	if arm == null:
		return
	var sk := arm.get_node_or_null("Skeleton3D")
	if sk == null:
		return
	arm.remove_child(sk)
	add_child(sk)
	if arm.get_child_count() == 0:
		arm.free()

func set_state(state_name: String) -> void:
	state_machine.travel(state_name)

func _set_squash_and_stretch(value: float) -> void:
	squash_and_stretch = value
	var negative: float = 1.0 + (1.0 - squash_and_stretch)
	scale = Vector3(negative, squash_and_stretch, negative)

func fish() -> void:
	fishing.emit()
	animation_tree.set(&"parameters/FishingOneShot/request", true)

func is_fishing() -> bool:
	return animation_tree.get(&"parameters/FishingOneShot/active")
