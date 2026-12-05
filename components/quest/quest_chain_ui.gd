## QuestChainUI
## Manages quest panel UI for any quest chain.
## Drop this scene into your quest controller's CanvasLayer.
## All node references are resolved via @onready — no constructor arguments needed.
##
## Scene tree structure:
## QuestChainUI (Control)
## └─ PanelContainer
##    └─ MarginContainer
##       └─ VBoxContainer
##          ├─ QuestText (RichTextLabel)
##          └─ HBoxContainer
##             ├─ AcceptButton (Button)
##             ├─ CloseButton (Button)
##             └─ CompleteButton (Button)

class_name QuestChainUI
extends Control

signal accept_pressed
signal close_pressed
signal complete_pressed

@onready var quest_panel: PanelContainer = $PanelContainer
@onready var accept_button: Button = $PanelContainer/MarginContainer/VBoxContainer/HBoxContainer/AcceptButton
@onready var close_button: Button = $PanelContainer/MarginContainer/VBoxContainer/HBoxContainer/CloseButton
@onready var complete_button: Button = $PanelContainer/MarginContainer/VBoxContainer/HBoxContainer/CompleteButton
@onready var quest_text: RichTextLabel = $PanelContainer/MarginContainer/VBoxContainer/QuestText

func _ready() -> void:
	quest_panel.visible = false
	complete_button.visible = false

	accept_button.pressed.connect(func() -> void: accept_pressed.emit())
	close_button.pressed.connect(func() -> void: close_pressed.emit())
	complete_button.pressed.connect(func() -> void: complete_pressed.emit())

func show_panel() -> void:
	quest_panel.visible = true

func hide_panel() -> void:
	quest_panel.visible = false

func set_text(new_text: String) -> void:
	quest_text.text = new_text

func set_complete_visible(visible: bool) -> void:
	complete_button.visible = visible

func set_accept_visible(visible: bool) -> void:
	accept_button.visible = visible
