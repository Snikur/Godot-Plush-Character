extends Node3D

@export var spell: Spell

func _ready() -> void:
	# Join a world group so the server can resolve this pickup's spell resource
	# by node name when the owner reports the pickup (SpellManager.report_pickup).
	add_to_group(&"spell_pickups")
	$Area3D.body_entered.connect(_on_body_entered)

func _on_body_entered(body: Node3D) -> void:
	if not (body is Player and body.id == multiplayer.get_unique_id()):
		return
	body.spell_manager.add_spell(spell)
	# The server validates casts against each player's puppet spell list, so
	# report the pickup to register the spell on the server-side puppet.
	if not multiplayer.is_server():
		body.spell_manager.report_pickup.rpc_id(1, name)
	Achievements.modify_achievement(&"first_spell", true)
	queue_free()