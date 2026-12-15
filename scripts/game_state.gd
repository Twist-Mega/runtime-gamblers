extends Node

#EXPLORING: 0
#MENU: 1
#TABLE: 2
#BAR: 3
enum State { EXPLORING, MENU, TABLE, BAR}

signal state_changed(new_state: int)

#starts as exploring
var state: State = State.EXPLORING
const BLACKJACK: StringName = &"blackjack"
const HOLDEM: StringName = &"holdem"
var table_game: StringName = &""

#Allowed state changes -- can't go to menu from inside a minigame to prevent save-scumming, like we talked about
const ALLOWED = {
	State.EXPLORING: [State.MENU, State.TABLE, State.BAR],
	State.MENU: [State.EXPLORING],
	State.TABLE: [State.EXPLORING],
	State.BAR: [State.EXPLORING]
}

func request_state(new_state: State) -> bool:
	#won't change state if it's the same as current or the requested state isn't an allowed transition from the current state
	if new_state == state or not ALLOWED[state].has(new_state):
		return false
	_apply_state(new_state)
	return true


## Set the owner before state_changed fires, so only that game's UI opens.
func request_table(game: StringName) -> bool:
	if state != State.EXPLORING or game not in [BLACKJACK, HOLDEM]:
		return false
	table_game = game
	return request_state(State.TABLE)


## Unconditional state set (new game / return to title). Bypasses transition rules.
func force_state(new_state: State) -> void:
	if new_state == state:
		get_tree().paused = (state != State.EXPLORING)
		return
	_apply_state(new_state)


func _apply_state(new_state: State) -> void:
	state = new_state
	if state != State.TABLE:
		table_game = &""
	elif table_game.is_empty():
		# Preserve existing callers that request TABLE directly.
		table_game = BLACKJACK
	#paused when state is anything but exploring
	get_tree().paused = (state != State.EXPLORING)
	state_changed.emit(state)
