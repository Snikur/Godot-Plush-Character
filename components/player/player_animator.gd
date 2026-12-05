## PlayerAnimator
## Handles all animation state transitions for the player.
## Owns: current_state, movement_dust, skin references.
## Delegates: transition_to(), send_transition_to() RPC.

class_name PlayerAnimator
extends Node

enum AnimationState {
	IDLE,
	WALK,
	RUN,
	FALL,
	JUMP,
	FISH
}

var current_state: AnimationState = AnimationState.IDLE

var skin: Node3D
var movement_dust: GPUParticles3D

func _init() -> void:
	name = &"Animator"

func transition_to(state: AnimationState) -> void:
	if current_state == state:
		return
	send_transition_to.rpc(state)

@rpc("any_peer", "reliable", "call_local")
func send_transition_to(state: AnimationState) -> void:
	movement_dust.emitting = false
	skin.left_hand.visible = false
	current_state = state
	match current_state:
		AnimationState.IDLE:
			skin.set_state(&"idle")
		AnimationState.WALK:
			skin.set_state(&"walk")
			movement_dust.emitting = true
		AnimationState.RUN:
			skin.set_state(&"run")
			movement_dust.emitting = true
		AnimationState.FALL:
			skin.set_state(&"fall")
		AnimationState.JUMP:
			skin.set_state(&"jump")
		AnimationState.FISH:
			skin.left_hand.visible = true
			skin.fish()
		_:
			skin.set_state(&"idle")
