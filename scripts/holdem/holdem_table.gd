extends Node2D
## Interaction for the three left tables. Artwork and collisions stay in the
## existing shared table scene; the world instance chooses its stakes tier.

signal table_selected(table_index: int)

@export_range(0, 2) var table_index := 0

var player_in_range := false


func _ready() -> void:
	$interact_zone.body_entered.connect(_on_body_entered)
	$interact_zone.body_exited.connect(_on_body_exited)


func _on_body_entered(body: Node) -> void:
	if body.is_in_group("player"):
		player_in_range = true


func _on_body_exited(body: Node) -> void:
	if body.is_in_group("player"):
		player_in_range = false


func _unhandled_input(event: InputEvent) -> void:
	if not player_in_range or not event.is_action_pressed("interact"):
		return
	if DialogueBox.is_busy() or GameState.state != GameState.State.EXPLORING:
		return
	# Tier indexes match Tourist, Regular, and High Roller. Buy-in amounts
	# must not go through blackjack's per-hand stake-to-rank mapping.
	if not Reputation.has_rank(table_index):
		DialogueBox.queue_dialogue("You need to be a %s (Rep: %d) for this table. (You have %d.)" % [
			Reputation.rank_name(table_index), Reputation.RANK_MIN_REP[table_index],
			Reputation.get_reputation(),
		])
	elif GameState.request_table(GameState.HOLDEM):
		table_selected.emit(table_index)
	get_viewport().set_input_as_handled()
