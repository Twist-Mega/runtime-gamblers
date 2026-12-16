extends Node

const CLICK_SFX: AudioStream = preload("res://assets/audio/sfx/ui_click.ogg")
const HOVER_SFX: AudioStream = preload("res://assets/audio/sfx/ui_hover.ogg")
const BACK_SFX: AudioStream = preload("res://assets/audio/sfx/ui_back.ogg")
const SAVE_SFX: AudioStream = preload("res://assets/audio/sfx/save_confirm.ogg")
const BUY_SFX: AudioStream = preload("res://assets/audio/sfx/bar_purchase.ogg")
const RANK_UP_SFX: AudioStream = preload("res://assets/audio/sfx/rank_up.ogg")
const RANK_UP_DELAY := 0.8
const MOVE_ACTIONS := ["ui_up", "ui_down", "ui_left", "ui_right"]

var click_sfx := AudioStreamPlayer.new()
var hover_sfx := AudioStreamPlayer.new()
var back_sfx := AudioStreamPlayer.new()
var save_sfx := AudioStreamPlayer.new()
var buy_sfx := AudioStreamPlayer.new()
var rank_up_sfx := AudioStreamPlayer.new()
var rank_up_pending := false

func _ready() -> void:
	#menus and tables pause the tree, so this has to keep running while paused
	process_mode = Node.PROCESS_MODE_ALWAYS
	click_sfx.stream = CLICK_SFX
	hover_sfx.stream = HOVER_SFX
	back_sfx.stream = BACK_SFX
	save_sfx.stream = SAVE_SFX
	buy_sfx.stream = BUY_SFX
	save_sfx.volume_db = -4.0
	rank_up_sfx.stream = RANK_UP_SFX
	rank_up_sfx.volume_db = -6.0
	for player in [click_sfx, hover_sfx, back_sfx, save_sfx, buy_sfx, rank_up_sfx]:
		add_child(player)
	Reputation.rank_unlocked.connect(_on_rank_unlocked)
	#every button added from now on gets its sounds, including ones built in code
	get_tree().node_added.connect(_on_node_added)

func _on_node_added(node: Node) -> void:
	if node is Button:
		node.pressed.connect(play_click)
		node.focus_entered.connect(_on_button_focused)

#only plays when the player moved the focus with the arrows, not when a menu grabs focus by itself as it opens
func _on_button_focused() -> void:
	for action in MOVE_ACTIONS:
		if Input.is_action_just_pressed(action):
			play_hover()
			return

func _input(event: InputEvent) -> void:
	var state := GameState.state
	if event.is_action_pressed("cancel") and state != GameState.State.EXPLORING and state != GameState.State.TABLE:
		play_back()

#waits a moment so it doesn't land on top of the win and chip sounds from the hand that earned it
func _on_rank_unlocked(_rank_name: String) -> void:
	if rank_up_pending:
		return
	rank_up_pending = true
	await get_tree().create_timer(RANK_UP_DELAY).timeout
	rank_up_sfx.play()
	rank_up_pending = false

func play_click() -> void:
	if GameState.state == GameState.State.TABLE:
		return
	click_sfx.pitch_scale = randf_range(0.96, 1.04)
	click_sfx.play()

func play_hover() -> void:
	if GameState.state == GameState.State.TABLE:
		return
	hover_sfx.pitch_scale = randf_range(0.96, 1.04)
	hover_sfx.play()

func play_back() -> void:
	back_sfx.play()

func play_save() -> void:
	save_sfx.play()

func play_buy() -> void:
	buy_sfx.play()
