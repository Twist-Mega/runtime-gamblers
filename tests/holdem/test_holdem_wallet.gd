extends SceneTree
## Exercise the saved scene against the real Wallet autoload in a test process.

const DebugScene := preload("res://tests/holdem/holdem_debug.tscn")
const Hand := preload("res://scripts/holdem/holdem_hand.gd")
const Profiles := preload("res://scripts/holdem/holdem_npc_profiles.gd")
const FRONT := preload("res://assets/cards/ui_card_front.png")
const BACK := preload("res://assets/cards/ui_card_back.png")

var _checks := 0
var _failures := 0
var _current_test := ""
var _views: Array[Node] = []
var _wallet: Node


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	_wallet = root.get_node("Wallet")
	var original_balance: int = _wallet.money
	var original_ledger: Dictionary = _wallet._applied_transactions.duplicate(true)
	var names: Array[String] = []
	for method in get_method_list():
		if String(method.name).begins_with("test_"):
			names.append(method.name)
	names.sort()
	for test_name in names:
		_current_test = test_name
		_wallet.money = 100
		_wallet._applied_transactions.clear()
		var before := _failures
		var completed: Variant = await call(test_name)
		_check(completed is bool and completed == true, "Test reached its end")
		for node in _views:
			if is_instance_valid(node):
				node.queue_free()
		_views.clear()
		await process_frame
		print("%s %s" % ["PASS" if before == _failures else "FAIL", test_name])
	_wallet.money = original_balance
	_wallet._applied_transactions = original_ledger
	print("Hold'em wallet/display: %d tests, %d checks, %d failures." % [names.size(), _checks, _failures])
	quit(0 if _failures == 0 else 1)


func _check(condition: bool, message: String) -> void:
	_checks += 1
	if not condition:
		_failures += 1
		push_error("%s: %s" % [_current_test, message])


func _equal(actual: Variant, expected: Variant, message: String) -> void:
	_check(actual == expected, "%s (expected %s, got %s)" % [message, str(expected), str(actual)])


func _cards(labels: String) -> Array[int]:
	var cards: Array[int] = []
	for label in labels.split(" ", false):
		cards.append("cdhs".find(label[1]) * 13 + "23456789TJQKA".find(label[0]))
	return cards


func _view(index: int = 0, balance: int = 100, seats: Array[int] = [1]) -> Control:
	_wallet.money = balance
	var view: Control = DebugScene.instantiate()
	# Use the scene's real-wallet and concealment defaults, not test overrides.
	view.ai_action_delay = 0.0
	view.deal_delay = 0.0
	view.occupied_ai_seats.assign(seats)
	_views.append(view)
	root.add_child(view)
	await process_frame
	view._table_picker.select(index)
	view._table_picker.item_selected.emit(index)
	return view


func _dispose(view: Node) -> void:
	_views.erase(view)
	view.queue_free()
	await process_frame


func _backs(view: Control, seat: int) -> void:
	for slot in view._seats[seat].cards:
		_equal(slot.face.texture, BACK, "NPC card shows a back")
		_check(not slot.rank.visible and not slot.suit.visible, "NPC rank and suit hidden")


func test_saved_scene_defaults_to_wallet_and_hidden_cards() -> bool:
	var view := await _view()
	_check(view.use_game_wallet, "Real wallet enabled in saved scene")
	_check(not view.debug_reveal_npc_cards, "NPC reveal disabled in saved scene")
	_check(view._wallet == _wallet, "Display uses the official Wallet instance")
	_equal(_wallet.money, 100, "Opening table costs nothing")
	_check(view._buy_in.visible and not view._start.visible, "Must buy in before playing")
	_equal(view._buy_in.text, "Buy In (25)", "Low buy-in is displayed")
	_equal(view._seats[0].chips.text, "Table chips 0", "No player table chips before purchase")
	await view._start_hand()
	_equal(view._hand.get_view().actor, -1, "Direct start cannot bypass buy-in")
	return true


func test_all_stakes_purchase_correct_player_and_npc_stacks() -> bool:
	var prices := [25, 50, 100]
	for index in range(3):
		var view := await _view(index)
		_equal(view._buy_in.text, "Buy In (%d)" % prices[index], "Selected price shown")
		_check(view._stakes_label.text.contains("%d buy-in" % prices[index]), "Stakes label includes price")
		view._buy_in.pressed.emit()
		_check(view._seated, "Buy-in succeeds")
		_equal(_wallet.money, 100 - prices[index], "Actual wallet debited by selected amount")
		for seat in [0, 1]:
			_equal(view._hand.get_seat_stack(seat), prices[index], "Both seats receive selected starting stack")
		_equal(view._cash_out.text, "Cash Out (%d)" % prices[index], "Cash-out amount shown")
		view._leave_table()
		_equal(_wallet.money, 100, "Unplayed buy-in returned exactly")
		await _dispose(view)
	return true


func test_insufficient_funds_and_wallet_balance_updates() -> bool:
	var view := await _view(2, 99)
	_check(view._buy_in.disabled, "High stakes unavailable below 100")
	view._sit_down()
	_check(not view._seated, "Failed debit cannot seat player")
	_equal(_wallet.money, 99, "Failed buy-in does not alter balance")
	_equal(_wallet._applied_transactions.size(), 0, "Failed transfer not recorded as successful")
	_check(view._wallet_status.visible, "Buy-in failure displayed")
	_check(_wallet.apply_transaction("test:earn-one", 1), "Another activity credits actual wallet")
	_check(not view._buy_in.disabled, "Wallet signal enables buy-in at exactly 100")
	_equal(view._wallet_label.text, "Wallet 100", "Wallet label follows shared balance")
	view._sit_down()
	_equal(_wallet.money, 0, "Buying in with exact balance succeeds")
	_check(view._seated, "Zero wallet balance does not prevent playing bought chips")
	return true


func test_table_changes_and_rebuys_cannot_duplicate_money() -> bool:
	var view := await _view()
	view._sit_down()
	var transaction_count: int = _wallet._applied_transactions.size()
	view._sit_down()
	_equal(_wallet.money, 75, "Repeated buy-in does not charge again")
	_equal(_wallet._applied_transactions.size(), transaction_count, "Repeated buy-in adds no transaction")
	view._table_picker.select(2)
	view._table_picker.item_selected.emit(2)
	_equal(view._table_index, 0, "Seated table remains low stakes")
	_equal(view._table_picker.selected, 0, "Rejected selector change is restored")
	_check(view._table_picker.disabled, "Table selector disabled while seated")
	view._leave_table()
	view._leave_table()
	_equal(_wallet.money, 100, "Repeated cash-out cannot duplicate return")
	view._change_table(1)
	view._sit_down()
	_equal(_wallet.money, 50, "Next visit can purchase mid stakes")
	view._leave_table()
	_equal(_wallet.money, 100, "New visit has distinct transaction IDs")
	return true


func test_winnings_and_losses_return_through_actual_wallet() -> bool:
	for index in range(3):
		for win in [false, true]:
			var view := await _view(index)
			var table: Dictionary = view.TABLES[index]
			view._sit_down()
			await view._start_hand()
			_equal(view._hand.get_view().actor, 0, "Player acts first heads-up preflop")
			_equal(view._hand.get_view().pot, table.small_blind + table.big_blind, "Selected blinds unchanged")
			_equal(_wallet.money, 100 - table.buy_in, "Dealing does not charge the wallet again")
			if win:
				view._hand._seats[0].cards = _cards("As Ad")
				view._hand._seats[1].cards = _cards("7s 2d")
				view._amount.value = 2 * table.big_blind
				await view._player_action("wager") # Every generated type folds this weak offsuit hand.
			else:
				await view._player_action("fold")
			_equal(view._hand.get_view().street, Hand.Street.COMPLETE, "Hand settles before cash-out")
			var net: int = table.big_blind if win else -int(table.small_blind)
			_equal(view._hand.get_seat_stack(0), table.buy_in + net, "Settled stack reflects actual hand result")
			_equal(_wallet.money, 100 - table.buy_in, "Chips stay at table until cash-out")
			view._cash_out.pressed.emit()
			_equal(_wallet.money, 100 + net, "Cash-out credits remaining chips including net winnings/losses")
			await _dispose(view)
	return true


func test_no_cashout_mid_hand_and_no_additional_hand_charge() -> bool:
	var view := await _view()
	view._sit_down()
	await view._start_hand()
	view._leave_table()
	_check(view._seated, "Cash-out refused mid-hand")
	_check(not view._cash_out.visible, "Cash-out control hidden mid-hand")
	_equal(_wallet.money, 75, "Mid-hand request does not credit or debit wallet")
	await view._player_action("fold")
	var carried: int = view._hand.get_seat_stack(0)
	_equal(carried, 24, "First loss remains in table stack")
	await view._start_hand()
	_equal(view._hand.get_view().hand_number, 2, "Next hand starts in same visit")
	_equal(_wallet.money, 75, "Next hand does not charge a new buy-in")
	_equal(_wallet._applied_transactions.size(), 1, "Only one buy-in transaction for multiple hands")
	return true


func test_cashout_retry_preserves_stack_and_transaction_id() -> bool:
	var view := await _view()
	view._sit_down()
	var transaction_id := "holdem:%d:0:cash-out" % view.get_instance_id()
	_wallet.money = _wallet.MAX_MONEY # A real credit rejection, without a fake wallet.
	view._leave_table()
	_check(view._seated, "Failed cash-out keeps visit seated")
	_equal(view._hand.get_seat_stack(0), 25, "Failed credit preserves table chips")
	_check(not _wallet._applied_transactions.has(transaction_id), "Rejected credit remains retryable")
	_check(view._wallet_status.text.contains("retry"), "Retry instructions displayed")
	_wallet.money = 75
	view._leave_table()
	_equal(_wallet.money, 100, "Retry returns chips once")
	_check(not view._seated, "Successful retry ends visit")
	_check(_wallet.apply_transaction(transaction_id, 25), "Wallet accepts same-ID retry idempotently")
	_equal(_wallet.money, 100, "Wallet ledger prevents a second credit")
	return true


func test_busted_stack_cashout_and_rebuy_do_not_create_free_chips() -> bool:
	var view := await _view()
	view._npc_style_rng.seed = 713
	view._sit_down()
	var roster: Dictionary = view._npc_styles.duplicate()
	var roster_rng_state: int = view._npc_style_rng.state
	await view._start_hand()
	var engine: RefCounted = view._hand
	engine._seats[0].cards = _cards("7s 2d")
	engine._seats[1].cards = _cards("As Ad")
	# The last five cards consumed are the fixed board, with burns between streets.
	# Force an ace-high winner while funding real all-in pots across capped streets.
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
		_check(engine.act(actor, "wager", legal.max_raise_to) if legal.can_wager else engine.act(actor, "call" if legal.to_call > 0 else "check"), "Play funded all-in hand")
	_equal(engine.get_seat_stack(0), 0, "Player loses its complete stack")
	view._refresh(engine.get_view())
	_check(not view._seated, "Settled zero chips automatically ends game even with money in wallet")
	_equal(view._visit_number, 1, "Bust advances visit number once")
	_equal(view._npc_styles, roster, "Final hand keeps its roster until a new purchase")
	view._refresh(engine.get_view())
	_equal(view._visit_number, 1, "Repeated refresh cannot end the visit twice")
	_equal(view._npc_style_rng.state, roster_rng_state, "Busting does not roll the next roster early")
	_check(view._buy_in.visible and not view._cash_out.visible, "Busted player can buy in directly")
	_check(view._start.disabled, "Busted player cannot start another hand")
	view._leave_table()
	_equal(_wallet.money, 75, "Zero-stack cash-out credits nothing")
	_check(not view._seated, "Zero-stack visit can be closed")
	await view._start_hand()
	_equal(view._hand.get_view().actor, -1, "Reset stack cannot be played without another buy-in")
	view._sit_down()
	_check(view._npc_style_rng.state != roster_rng_state, "Successful rebuy rolls a new roster")
	_equal(_wallet.money, 50, "Rebuy requires another 25 from wallet")
	_equal(view._hand.get_seat_stack(0), 25, "Paid rebuy funds a new stack")
	return true


func test_random_rosters_use_four_types_independently_at_every_seat() -> bool:
	var view := await _view(0, 100, [1, 2, 3, 4, 5])
	view._npc_style_rng.seed = 31415
	_equal(Profiles.PLAYER_TYPES.size(), 4, "Exactly four uniformly indexed choices")
	var unique: Dictionary = {}
	for style in Profiles.PLAYER_TYPES:
		unique[style] = true
	_equal(unique.size(), 4, "Choices are distinct")
	_check(not unique.has(Profiles.Style.STANDARD), "Standard excluded from live rosters")
	var observed: Dictionary = {}
	for seat in range(1, 6):
		observed[seat] = {}
	var missing_type_visit := false
	for visit in range(64):
		view._sit_down()
		_equal(view._npc_styles.size(), 5, "Every NPC slot receives a type")
		var types_this_visit: Dictionary = {}
		for seat in range(1, 6):
			var style: int = view.get_npc_style(seat)
			_check(unique.has(style), "Seat uses one of the four actual player types")
			observed[seat][style] = true
			types_this_visit[style] = true
			_equal(view._seats[seat].title.text, "NPC %d" % seat, "Generated type remains hidden in seat label")
		missing_type_visit = missing_type_visit or types_this_visit.size() < 4
		view._leave_table()
	_equal(_wallet.money, 100, "Unplayed visits return full buy-in")
	for seat in range(1, 6):
		_equal(observed[seat].size(), 4, "Every seat can receive every type")
	_check(missing_type_visit, "Independent rolls do not force all four types to appear each game")
	return true


func test_roster_only_rolls_after_successful_payment_and_stays_between_hands() -> bool:
	var view := await _view(2, 99)
	view._npc_style_rng.seed = 205
	var initial_state: int = view._npc_style_rng.state
	_equal(view._npc_styles, {}, "No assigned types before buying in")
	view._sit_down()
	_equal(view._npc_style_rng.state, initial_state, "Failed payment does not roll")
	_equal(view._npc_styles, {}, "Failed payment creates no roster")
	view._change_table(0)
	_equal(view._npc_style_rng.state, initial_state, "Choosing stakes before purchase does not roll")
	view._sit_down()
	var roster: Dictionary = view._npc_styles.duplicate()
	var paid_state: int = view._npc_style_rng.state
	_check(paid_state != initial_state, "Successful payment consumes roster rolls")
	view._sit_down()
	view._refresh(view._hand.get_view())
	view._wallet_changed(_wallet.money)
	view._change_table(2)
	_equal(view._npc_styles, roster, "Duplicate clicks, wallet signals, and rejected changes keep roster")
	_equal(view._npc_style_rng.state, paid_state, "No extra roll from UI updates")
	await view._start_hand()
	view._leave_table()
	_equal(view._npc_styles, roster, "Rejected mid-hand cash-out keeps roster")
	await view._player_action("fold")
	await view._start_hand()
	_equal(view._hand.get_view().hand_number, 2, "Next hand starts in same visit")
	_equal(view._npc_styles, roster, "Same identities across dealt hands and actions")
	_equal(view._npc_style_rng.state, paid_state, "Dealing does not consume roster randomness")
	return true


func test_cashout_retry_keeps_roster_and_new_buyin_rerolls_independently_of_deck() -> bool:
	var view := await _view()
	view._npc_style_rng.seed = 482
	seed(1907)
	var expected_deck_random := randi()
	seed(1907)
	view._sit_down()
	_equal(randi(), expected_deck_random, "Roster rolls do not consume deck's random stream")
	var roster: Dictionary = view._npc_styles.duplicate()
	var state: int = view._npc_style_rng.state
	var old_bluff_rng: RandomNumberGenerator = view.get_npc_rng(1)
	old_bluff_rng.randf()
	_equal(view._npc_style_rng.state, state, "Bluff sampling does not consume roster randomness")
	_wallet.money = _wallet.MAX_MONEY
	view._leave_table()
	_equal(view._npc_styles, roster, "Failed cash-out retains current NPC identities")
	_equal(view._npc_style_rng.state, state, "Failed cash-out does not roll")
	_wallet.money = 75
	view._leave_table()
	_equal(view._npc_styles, {}, "Successful cash-out clears active roster")
	_equal(view._npc_style_rng.state, state, "Cash-out does not pre-roll a future roster")
	view._sit_down()
	_check(view._npc_style_rng.state != state, "Next funded game rolls all NPC slots again")
	_check(view.get_npc_rng(1) != old_bluff_rng, "New game starts fresh bluff streams")
	for seat in range(1, 6):
		_check(Profiles.PLAYER_TYPES.has(view.get_npc_style(seat)), "Rebuy never assigns Standard")
	return true


func test_other_wallet_activity_and_hud_share_the_same_balance() -> bool:
	var view := await _view()
	var hud := Label.new()
	# Autoload globals are registered after the command-line runner is parsed.
	hud.set_script(load("res://scripts/UI_scripts/wallet_hud.gd"))
	_views.append(hud)
	root.add_child(hud)
	await process_frame
	_equal(hud.text, "100", "Game HUD starts with actual balance")
	view._sit_down()
	_equal(hud.text, "75", "Hold'em debit updates game HUD")
	_check(_wallet.apply_transaction("test:other-game", -10), "Another game spends from same wallet")
	_equal(view._wallet_label.text, "Wallet 65", "Hold'em follows shared wallet updates")
	_equal(view._hand.get_seat_stack(0), 25, "Wallet activity does not change committed table chips")
	view._leave_table()
	_equal(_wallet.money, 90, "Cash-out adds to current wallet, not a saved balance")
	_equal(hud.text, "90", "Game HUD reflects cash-out")
	return true


func test_npc_cards_stay_hidden_until_showdown_and_folded_cards_stay_hidden() -> bool:
	var view := await _view(0, 100, [1, 2])
	view._sit_down()
	await view._start_hand()
	_backs(view, 1)
	_backs(view, 2)
	for slot in view._seats[0].cards:
		_equal(slot.face.texture, FRONT, "Player sees their own card front")
		_check(slot.rank.visible and slot.suit.visible, "Player rank/suit visible")
	var engine: RefCounted = view._hand
	while engine.get_view().actor >= 0:
		var actor: int = engine.get_view().actor
		var legal: Dictionary = engine.legal_actions()
		var action := "fold" if actor == 1 and legal.to_call > 0 else ("call" if legal.to_call > 0 else "check")
		_check(engine.act(actor, action), "Advance hand for concealment test")
		view._refresh(engine.get_view())
		if engine.get_view().street != Hand.Street.COMPLETE:
			_equal(engine.get_view().seats[2].cards, [], "Engine does not expose live NPC cards during play")
			_backs(view, 2)
	_check(not engine.get_view().winning_rank.is_empty(), "Hand reaches showdown")
	for slot in view._seats[2].cards:
		_equal(slot.face.texture, FRONT, "Live NPC cards revealed at showdown")
		_check(slot.rank.visible and slot.suit.visible, "Showdown rank/suit visible")
	for slot in view._seats[1].cards:
		_check(slot.face.texture == null and not slot.rank.visible and not slot.suit.visible, "Folded NPC cards never revealed")
	return true


func test_uncontested_winner_does_not_reveal_cards() -> bool:
	var view := await _view()
	view._sit_down()
	await view._start_hand()
	await view._player_action("fold")
	_equal(view._hand.get_view().winning_rank, "", "No showdown after everyone else folds")
	_backs(view, 1)
	return true


func test_all_in_animation_hides_npc_until_board_runout_finishes() -> bool:
	var view := await _view()
	view._sit_down()
	var engine := Hand.new(2)
	view._hand = engine
	_check(engine.start([0, 1], 1, 2, 10), "Start short-stack all-in fixture")
	_check(engine.act(0, "call"), "Call runs board to showdown")
	_equal(engine.get_view().street, Hand.Street.COMPLETE, "Engine has settled all-in")
	view.deal_delay = 0.02
	view.call_deferred("_present_turn", engine.get_view(), 0)
	await process_frame
	_backs(view, 1)
	await create_timer(0.2).timeout
	for slot in view._seats[1].cards:
		_equal(slot.face.texture, FRONT, "Cards revealed after complete board playback")
	return true


func test_table_engine_uses_selected_starting_stack_and_conserves_chips() -> bool:
	for index in range(3):
		var price: int = [25, 50, 100][index]
		var bb: int = [2, 4, 8][index]
		var engine := Hand.new(price)
		_check(engine.start([0, 1, 2], bb / 2, bb, bb * 5), "Custom starting-stack hand starts")
		while engine.get_view().actor >= 0:
			_check(engine.act(engine.get_view().actor, "call" if engine.legal_actions().to_call > 0 else "check"), "Settle custom-stack hand")
		var total := 0
		for seat in [0, 1, 2]:
			total += engine.get_seat_stack(seat)
		_equal(total, 3 * price, "Custom buy-in conserves total table chips")
	return true
