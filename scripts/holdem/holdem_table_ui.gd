extends Node
## Hosts the existing playable screen while the world is paused.

const HoldemScene := preload("res://tests/holdem/holdem_debug.tscn")

var _holdem_view: Control
var _holdem_layer: CanvasLayer


func select_table(table_index: int) -> void:
	if GameState.state != GameState.State.TABLE or GameState.table_game != GameState.HOLDEM or is_instance_valid(_holdem_view):
		return
	var view: Control = HoldemScene.instantiate()
	if not view.configure_world_table(table_index):
		view.free()
		GameState.request_state(GameState.State.EXPLORING)
		return
	_holdem_view = view
	view.process_mode = Node.PROCESS_MODE_ALWAYS
	view.closed.connect(_on_holdem_closed, CONNECT_DEFERRED)
	view.visit_started.connect(_on_visit_started)
	view.hand_settled.connect(_on_hand_settled)
	_holdem_layer = CanvasLayer.new()
	_holdem_layer.layer = 10
	_holdem_layer.add_child(view)
	get_tree().root.add_child(_holdem_layer)


func _on_visit_started() -> void:
	Reputation.begin_poker_sitting()


func _on_hand_settled(net_change: int) -> void:
	if net_change > 0:
		Reputation.on_poker_win()
	else:
		Reputation.on_poker_played()


func _on_holdem_closed() -> void:
	_close_view()
	GameState.request_state(GameState.State.EXPLORING)


func _close_view() -> void:
	if is_instance_valid(_holdem_layer):
		_holdem_layer.free()
	_holdem_layer = null
	_holdem_view = null


func _exit_tree() -> void:
	_close_view()
