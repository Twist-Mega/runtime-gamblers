extends SceneTree
## Exercises the real world, autoloads, overlays, and save format. Saves use an
## isolated .godot file, never the player's user:// slots.

const Hand := preload("res://scripts/holdem/holdem_hand.gd")
const BACK := preload("res://assets/cards/ui_card_back.png")
const LEFT_PATHS := ["BlackjackTables", "BlackjackTables/21MiddleLeft", "BlackjackTables/21TopLeft"]
const RIGHT_PATHS := ["BlackjackTables/21BottomRight", "BlackjackTables/21MiddleRight", "BlackjackTables/21TopRight"]

class TestSaveManager extends "res://scripts/save_manager.gd":
	func slot_path(slot: int) -> String:
		return "res://.godot/holdem-world-test-%d-%d.json" % [get_instance_id(), slot]

var _wallet: Node
var _game: Node
var _rep: Node
var _dialogue: Node
var _world: Node2D
var _failures := 0
var _checks := 0
var _current_test := ""


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	_wallet = root.get_node("Wallet")
	_game = root.get_node("GameState")
	_rep = root.get_node("Reputation")
	_dialogue = root.get_node("DialogueBox")
	var original_wallet: Dictionary = _wallet.get_save_data()
	var original_rep: Dictionary = _rep.get_save_data()
	var names: Array[String] = []
	for method in get_method_list():
		if String(method.name).begins_with("test_"):
			names.append(method.name)
	names.sort()
	for test_name in names:
		_current_test = test_name
		_game.force_state(_game.State.EXPLORING)
		_wallet.load_save_data({"money": 100})
		_wallet._applied_transactions.clear()
		_rep.reset_to_defaults()
		_reset_dialogue()
		var before := _failures
		var completed: Variant = await call(test_name)
		_check(completed is bool and completed == true, "Test reached its end")
		if is_instance_valid(_world):
			_world.free()
		_world = null
		_game.force_state(_game.State.EXPLORING)
		_reset_dialogue()
		await process_frame
		print("%s %s" % ["PASS" if before == _failures else "FAIL", test_name])
	_wallet.load_save_data(original_wallet)
	_rep.load_save_data(original_rep)
	print("Hold'em world: %d tests, %d checks, %d failures." % [names.size(), _checks, _failures])
	quit(0 if _failures == 0 else 1)


func _check(condition: bool, message: String) -> void:
	_checks += 1
	if not condition:
		_failures += 1
		push_error("%s: %s" % [_current_test, message])


func _equal(actual: Variant, expected: Variant, message: String) -> void:
	_check(actual == expected, "%s (expected %s, got %s)" % [message, str(expected), str(actual)])


func _reset_dialogue() -> void:
	if is_instance_valid(_dialogue.tween):
		_dialogue.tween.kill()
	_dialogue.dialogue_queue.clear()
	_dialogue.in_dialogue = false
	_dialogue.current_state = _dialogue.State.READY
	_dialogue.hide_dialogue()


func _load_world() -> void:
	# World scripts use autoload names, registered after this runner is parsed.
	_world = load("res://scenes/gameworld.tscn").instantiate()
	root.add_child(_world)
	await process_frame


func _event(action: String) -> InputEventAction:
	var event := InputEventAction.new()
	event.action = action
	event.pressed = true
	return event


func _interact(table: Node) -> void:
	table._on_body_entered(_world.get_node("Characters/Main_Char"))
	table._unhandled_input(_event("interact"))


func _open(index: int = 0) -> Control:
	_interact(_world.get_node(LEFT_PATHS[index]))
	await process_frame
	var view: Control = _world.get_node("UI_layer/holdem_table_UI")._holdem_view
	_check(is_instance_valid(view), "World table opens Hold'em")
	if is_instance_valid(view):
		view.ai_action_delay = 0.0
		view.deal_delay = 0.0
	return view


func _cards(labels: String) -> Array[int]:
	var cards: Array[int] = []
	for label in labels.split(" ", false):
		cards.append("cdhs".find(label[1]) * 13 + "23456789TJQKA".find(label[0]))
	return cards


func _win_hand(view: Control) -> void:
	# Pin only the fixture's turn order/cards; decisions and settlement stay real.
	view._hand._button = 5
	await view._start_hand()
	_equal(view._hand.get_view().actor, 0, "Fixture starts with player acting")
	view._hand._seats[0].cards = _cards("As Ad")
	view._hand._seats[1].cards = _cards("7s 2d")
	view._amount.value = 4
	await view._player_action("wager")
	_equal(view._hand.get_view().street, Hand.Street.COMPLETE, "NPC folds and hand settles")


func test_all_left_tables_open_fixed_stakes_and_restore_the_world() -> bool:
	await _load_world()
	_rep.load_save_data({"reputation": 40})
	var original_size := root.content_scale_size
	var original_mode := root.content_scale_mode
	var original_stretch := root.content_scale_stretch
	for index in range(3):
		var view := await _open(index)
		_equal(_game.table_game, _game.HOLDEM, "Hold'em owns TABLE state")
		_check(paused, "World is paused")
		_check(not _world.get_node("UI_layer/blackjack_table_UI").visible, "Blackjack popup stays hidden")
		_equal(view._table_index, index, "Physical table selects the correct stakes")
		_equal(view._table_buy_in(), [25, 50, 100][index], "World buy-in matches tier")
		_equal(view._lineup, [0, 1, 2, 3, 4, 5], "All NPC seats remain occupied")
		_check(not view._table_picker.visible, "World stakes picker is hidden")
		view._change_table((index + 1) % 3)
		_equal(view._table_index, index, "Direct stakes changes are also rejected")
		_equal(root.content_scale_size, Vector2i(1280, 720), "Hosted screen uses its UI resolution")
		_equal(_wallet.money, 100, "Opening a world table takes no money")
		view._sit_down()
		_equal(_wallet.money, 100 - [25, 50, 100][index], "Actual wallet pays selected buy-in")
		view._leave_table()
		view._leave_table()
		await process_frame
		_check(not is_instance_valid(view), "Confirmed cash-out closes the overlay")
		_equal(_wallet.money, 100, "Repeated cash-out returns unplayed chips once")
		_equal(_game.state, _game.State.EXPLORING, "Cash-out resumes exploration")
		_check(not paused, "World controls resume")
		_equal(_game.table_game, &"", "Table ownership is cleared")
		_equal(root.content_scale_size, original_size, "World resolution restored")
		_equal(root.content_scale_mode, original_mode, "World scaling mode restored")
		_equal(root.content_scale_stretch, original_stretch, "Pixel scaling restored")
	return true


func test_rank_locks_dialogue_guards_and_table_range() -> bool:
	await _load_world()
	var player := _world.get_node("Characters/Main_Char")
	for index in [1, 2]:
		var table := _world.get_node(LEFT_PATHS[index])
		_rep.load_save_data({"reputation": index * 20 - 1})
		_interact(table)
		_equal(_game.state, _game.State.EXPLORING, "Locked tier does not open TABLE")
		_check(_dialogue.is_busy(), "Rank requirement uses existing dialogue")
		_check(str(_dialogue.dialogue_queue.back()).contains("Rep: %d" % (index * 20)), "Correct tier threshold, independent of buy-in")
		_reset_dialogue()
		_rep.load_save_data({"reputation": index * 20})
		var view := await _open(index)
		view._request_close()
		await process_frame
	var low := _world.get_node(LEFT_PATHS[0])
	low._on_body_exited(player)
	low._unhandled_input(_event("interact"))
	_equal(_game.state, _game.State.EXPLORING, "Out-of-range input is ignored")
	low._on_body_entered(player)
	_dialogue.in_dialogue = true
	low._unhandled_input(_event("interact"))
	_equal(_game.state, _game.State.EXPLORING, "Dealer conversation blocks table entry")
	_reset_dialogue()
	return true


func test_cancel_before_buyin_and_insufficient_funds_are_free() -> bool:
	await _load_world()
	_wallet.load_save_data({"money": 24})
	var view := await _open()
	_check(view._buy_in.disabled, "Insufficient wallet disables buy-in")
	view._sit_down()
	_check(not view._seated, "Direct button callback cannot bypass wallet rejection")
	view._unhandled_input(_event("cancel"))
	await process_frame
	_equal(_wallet.money, 24, "Leaving before buy-in costs nothing")
	_equal(_game.state, _game.State.EXPLORING, "C returns to the world")
	_equal(_wallet._applied_transactions.size(), 0, "No successful transactions recorded")
	return true


func test_active_hand_cannot_exit_and_settled_loss_reaches_wallet_hud() -> bool:
	await _load_world()
	var view := await _open()
	view._lineup.assign([0, 1])
	view._sit_down()
	await view._start_hand()
	view._request_close()
	view._unhandled_input(_event("cancel"))
	view._leave_table()
	_check(not _game.request_state(_game.State.MENU), "Cannot save through menu during poker")
	_equal(_game.state, _game.State.TABLE, "Active hand stays at the table")
	_check(view._seated and view._leave.disabled, "Leave control disabled during hand")
	_equal(_wallet.money, 75, "Active chips cannot be returned early")
	for slot in view._seats[1].cards:
		_equal(slot.face.texture, BACK, "NPC fronts remain concealed")
	await view._player_action("fold")
	_equal(view._hand.get_seat_stack(0), 24, "Fold costs posted small blind")
	_equal(_rep.get_reputation(), 0, "Losing a hand gives no win reputation")
	view._unhandled_input(_event("cancel"))
	await process_frame
	_equal(_wallet.money, 99, "C cashes out the settled remaining stack")
	_check(_game.request_state(_game.State.MENU), "Pause menu works after leaving")
	_equal(_world.get_node("UI_layer/PauseMenu").money_label.text, "$99", "Existing menu displays actual balance")
	return true


func test_failed_cashout_keeps_world_paused_and_allows_retry() -> bool:
	await _load_world()
	var view := await _open()
	view._sit_down()
	_wallet.load_save_data({"money": _wallet.MAX_MONEY})
	view._request_close()
	await process_frame
	_check(is_instance_valid(view) and view._seated, "Failed credit keeps table chips and overlay")
	_equal(view._hand.get_seat_stack(0), 25, "Rejected credit preserves full stack")
	_check(paused and _game.state == _game.State.TABLE, "Failure does not unpause world")
	_check(view._wallet_status.text.contains("retry"), "Player sees retry instruction")
	_wallet.load_save_data({"money": 75})
	view._request_close()
	view._request_close()
	await process_frame
	_equal(_wallet.money, 100, "Retry credits exactly once")
	_equal(_game.state, _game.State.EXPLORING, "Successful retry leaves table")
	return true


func test_poker_reputation_counts_settled_wins_once_and_caps_each_buyin() -> bool:
	await _load_world()
	_rep.load_save_data({"reputation": 0, "blackjack_rep_since_poker": 20})
	var view := await _open()
	view._lineup.assign([0, 1])
	view._sit_down()
	_check(_rep.needs_poker_for_blackjack_rep(), "Buy-in alone does not reset blackjack gate")
	for hand in range(5):
		await _win_hand(view)
		view._report_settled_hand()
		view._refresh(view._hand.get_view())
		_equal(_rep.get_reputation(), mini((hand + 1) * 5, 20), "Five rep per win, capped at twenty per sitting")
	_check(not _rep.needs_poker_for_blackjack_rep(), "Completed poker unlocks blackjack rep")
	view._request_close()
	await process_frame
	view = await _open()
	view._lineup.assign([0, 1])
	view._sit_down()
	_equal(_rep.remaining_rep_this_game(), 20, "Next paid sitting resets poker cap")
	await _win_hand(view)
	_equal(_rep.get_reputation(), 25, "New sitting can earn rep after previous cap")
	view._request_close()
	await process_frame
	return true


func test_bust_ends_sitting_without_closing_world_table_and_rebuy_is_paid() -> bool:
	await _load_world()
	var view := await _open()
	view._lineup.assign([0, 1])
	view._sit_down()
	await view._start_hand()
	var engine: RefCounted = view._hand
	engine._seats[0].cards = _cards("7s 2d")
	engine._seats[1].cards = _cards("As Ad")
	var known := _cards("7s 2d As Ad Kc Qh 9d 5s 3c 4c 6c 8c")
	var deck: Array[int] = []
	for card in range(52):
		if not known.has(card):
			deck.append(card)
	deck.append_array(_cards("3c 8c 5s 6c 9d Qh Kc 4c"))
	engine._deck = deck
	while engine.get_view().actor >= 0:
		var actor: int = engine.get_view().actor
		var legal: Dictionary = engine.legal_actions()
		_check(engine.act(actor, "wager", legal.max_raise_to) if legal.can_wager else engine.act(actor, "call" if legal.to_call > 0 else "check"), "Play funded all-in fixture")
	view._report_settled_hand()
	view._refresh(engine.get_view())
	_equal(engine.get_seat_stack(0), 0, "Player loses table stack")
	_check(not view._seated and paused, "Bust ends paid sitting while retaining final table screen")
	_equal(_wallet.money, 75, "Bust does not spend another buy-in automatically")
	_check(view._buy_in.visible and not view._leave.disabled, "Player can choose rebuy or leave")
	view._sit_down()
	_equal(_wallet.money, 50, "Rebuy pays a fresh twenty-five")
	_check(view._seated and view._npc_styles.size() == 5, "Rebuy funds a fresh NPC roster")
	view._request_close()
	await process_frame
	_equal(_wallet.money, 75, "Leaving returns only the unplayed rebuy")
	_equal(_game.state, _game.State.EXPLORING, "Leaving after rebuy restores world")
	return true


func test_blackjack_tables_keep_their_stakes_prompt_and_summary_flow() -> bool:
	await _load_world()
	_rep.load_save_data({"reputation": 40})
	var host := _world.get_node("UI_layer/blackjack_table_UI")
	for index in range(3):
		var original_size := root.content_scale_size
		_interact(_world.get_node(RIGHT_PATHS[index]))
		_equal(_game.table_game, _game.BLACKJACK, "Right table owns blackjack UI")
		_check(host.visible, "Existing blackjack prompt appears")
		_equal(host.selected_stake, [5, 10, 20][index], "Right-side stakes preserved")
		_check(not is_instance_valid(_world.get_node("UI_layer/holdem_table_UI")._holdem_view), "Right table does not open poker")
		host._on_play_pressed()
		var view: Control = host._blackjack_view
		_check(is_instance_valid(view), "Blackjack still opens playable display")
		await view._request("leave_table")
		await process_frame
		_check(host.visible and host.get_node("Label").text.contains("Hands: 0"), "Existing zero-hand summary appears")
		_equal(_wallet.money, 100, "Unplayed blackjack does not charge wallet")
		_equal(root.content_scale_size, original_size, "Blackjack still restores world resolution")
		host._unhandled_input(_event("cancel"))
		_equal(_game.state, _game.State.EXPLORING, "C still exits blackjack summary")
	return true


func test_existing_save_system_preserves_cashed_out_wallet_and_reputation() -> bool:
	await _load_world()
	var view := await _open()
	view._lineup.assign([0, 1])
	view._sit_down()
	await _win_hand(view)
	view._request_close()
	await process_frame
	var saves := TestSaveManager.new()
	root.add_child(saves)
	var saved_money: int = _wallet.money
	var saved_rep: int = _rep.get_reputation()
	_check(saves.save_to_slot(1), "Existing serializer saves post-poker world")
	_wallet.load_save_data({"money": 1})
	_rep.reset_to_defaults()
	_check(saves.load_game(1), "Existing loader reads isolated test slot")
	_equal(_wallet.money, saved_money, "Cashed-out money survives save/load")
	_equal(_rep.get_reputation(), saved_rep, "Poker reputation survives save/load")
	_equal(saves.get_slot_data(1, "wallet").money, saved_money, "Save uses existing wallet schema")
	saves.delete_slot(1)
	_check(not saves.has_save(1), "Isolated test save is removed")
	saves.free()
	return true
