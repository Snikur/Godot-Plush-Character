## QuestChainController
## Orchestrates the Threepwood quest chain state machine.
## Delegates UI to QuestChainUI (scene child).

extends Node3D

@onready var state_chart: StateChart = $SC
@onready var quest_marker: Label3D = $QuestMarker
@onready var pickup_zone: Area3D = $PickupZone
@onready var quest_ui: QuestChainUI = $CanvasLayer/QuestChainUI

@export var kill_target: Enemy
@export var pickup_coin: GoldCoin

var player: Player = null
var quest_reward_experience: int = 1399

var quest_start_text: String = "Target Dummy, the scourge of the seven seas, was known for his cunning and his love of gold.\n\nLegend has it that he buried his most prized possession, a golden coin imbued with mystical powers, inside this forest.\n\nThis coin, they say, could grant its holder untold riches and eternal youth. For centuries, treasure hunters have searched high and low for this elusive prize, but none have ever found it. Some believe the coin is still out there, waiting to be claimed by a worthy adventurer. Others doubt its existence, dismissing it as a pirate's tale.\n\nBut one thing is certain: the mystery of Target Dummy's Secret Golden Coin continues to captivate imaginations and drive explorers to the ends of the earth.\n\nWill you help me find his Legendary Coin and return it here?"
var quest_end_text: String = "You beat the dummy AND found his coin?\n\nAMAZING!"

func _ready() -> void:
	quest_ui.set_text(quest_start_text)
	quest_ui.accept_pressed.connect(_on_accept)
	quest_ui.close_pressed.connect(_on_close)
	quest_ui.complete_pressed.connect(_on_complete)

	await MM.connected
	quest_marker.text = "!"
	quest_marker.modulate = Color.YELLOW
	pickup_coin.set_visibility.call_deferred(false)

	## State chart connections
	$SC/CS/P/KillTargetDummy.state_entered.connect(_on_kill_target_entered)
	$SC/CS/P/PickUpPirateCoin.state_entered.connect(_on_pickup_coin_entered)
	$SC/CS/CollectReward.state_entered.connect(_on_completed_objectives)
	$SC/CS/Completed.state_entered.connect(_on_reward_collected)

	pickup_zone.body_entered.connect(_on_entered_pickup_zone)
	pickup_zone.body_exited.connect(_on_exited_pickup_zone)

## --- UI callbacks ---

func _on_complete() -> void:
	state_chart.send_event(&"reward_collected")
	pickup_zone.body_entered.disconnect(_on_finished_quest)
	quest_ui.hide_panel()
	if is_instance_valid(player):
		var tween: Tween = create_tween()
		tween.tween_method(player.combat.add_experience_points, 0, quest_reward_experience / 10.0, 10.0)

func _on_accept() -> void:
	quest_ui.hide_panel()
	print("started quest")
	QuestManager.show_quest(&"WANTED: Target Dummy and the secret Coin", &"Kill the terrifying Target Dummy out in the open field and collect his hidden pirate coin.")
	quest_marker.text = "?"
	quest_marker.modulate = Color.GRAY
	state_chart.send_event(&"pickup_quest")
	pickup_zone.body_entered.disconnect(_on_entered_pickup_zone)
	state_chart.set_expression_property(&"target_killed", false)
	state_chart.set_expression_property(&"item_picked_up", false)
	quest_ui.set_accept_visible(false)

func _on_close() -> void:
	quest_ui.hide_panel()

## --- Zone events ---

func _on_exited_pickup_zone(body: Node3D) -> void:
	if body is Player and body.id == multiplayer.get_unique_id():
		quest_ui.hide_panel()

func _on_entered_pickup_zone(body: Node3D) -> void:
	if body is Player and body.id == multiplayer.get_unique_id():
		quest_ui.show_panel()
		player = body

func _on_finished_quest(body: Node3D) -> void:
	if body is Player and body.id == multiplayer.get_unique_id():
		quest_ui.show_panel()

## --- State chart callbacks ---

func _on_kill_target_entered() -> void:
	print("kill target dummy")
	kill_target.combat.died.connect(func() -> void:
		QuestManager.update_description(&"You killed the Target Dummy! Now find his coin.")
		print("killed target dummy")
		state_chart.set_expression_property(&"target_killed", true)
		state_chart.send_event(&"to_reward")
	)

func _on_pickup_coin_entered() -> void:
	print("pick up coin")
	pickup_coin.set_visibility.call_deferred(true)
	pickup_coin.picked_up.connect(func(body: Node3D) -> void:
		if body is Player and body.id == multiplayer.get_unique_id():
			QuestManager.update_description(&"You found the coin! Now go and kill the Target Dummy.")
			print("picked up coin")
			state_chart.set_expression_property(&"item_picked_up", true)
			state_chart.send_event(&"to_reward")
	)

func _on_completed_objectives() -> void:
	quest_marker.text = "?"
	quest_marker.modulate = Color.YELLOW
	QuestManager.update_description(&"You found the coin and killed the Target Dummy, go collect your reward!")
	print("objectives completed, go collect reward")
	pickup_zone.body_entered.connect(_on_finished_quest)
	quest_ui.set_complete_visible(true)
	quest_ui.set_text(quest_end_text)

func _on_reward_collected() -> void:
	QuestManager.hide_quest()
	quest_marker.visible = false
	print("thanks for helping Threepwood the Second")
