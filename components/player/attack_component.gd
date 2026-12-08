extends ShapeCast3D

@onready var swing_timer: Timer = $SwingTimer
@onready var spell_manager: SpellManager = $SpellManager

@export var parent_node: NodePath = ""

var damage: int = 10

var _owner_id: int = -1
var _is_owner: bool = false

func _ready() -> void:
	swing_timer.timeout.connect(swing)
	if not parent_node.is_empty():
		var player_node: Node = get_node(parent_node)
		add_exception(player_node)
		spell_manager.source = player_node
		if player_node is Player:
			_owner_id = player_node.id
			_is_owner = _owner_id == multiplayer.get_unique_id()
		else:
			push_warning("attack_component: parent_node does not resolve to a Player; melee swings stay disabled")

func _physics_process(_delta: float) -> void:
	var hitting_enemy: bool = false
	if is_colliding():
		var collider: Node = get_collider(0)  # TODO: check if 1 collider is enough
		if collider is Enemy:
			spell_manager.target = collider
			hitting_enemy = true

	if not hitting_enemy:
		spell_manager.target = null
		swing_timer.paused = true
		return

	# Only the owner's peer swings (and requests melee damage). On the server,
	# remote player puppets keep target detection active so server-side spell
	# effects have a target, but they never trigger swings.
	if _is_owner:
		swing_timer.paused = false
		if swing_timer.is_stopped():
			swing_timer.start()

func swing() -> void:
	if spell_manager.target:
		spell_manager.target.combat.request_change.rpc_id(1, -damage)
