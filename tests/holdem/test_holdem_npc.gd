extends SceneTree
## Run with --headless --path . --script res://tests/holdem/test_holdem_npc.gd.

const Rank := preload("res://scripts/holdem/holdem_hand_rank.gd")
const Hand := preload("res://scripts/holdem/holdem_hand.gd")
const Preflop := preload("res://scripts/holdem/holdem_preflop.gd")
const Postflop := preload("res://scripts/holdem/holdem_postflop.gd")
const Profiles := preload("res://scripts/holdem/holdem_npc_profiles.gd")
const DebugScene := preload("res://tests/holdem/holdem_debug.tscn")

var _checks := 0
var _failures := 0
var _current_test := ""


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var names: Array[String] = []
	for method in get_method_list():
		if String(method.name).begins_with("test_"):
			names.append(method.name)
	names.sort()
	for test_name in names:
		_current_test = test_name
		var before := _failures
		var completed: Variant = await call(test_name)
		_check(completed is bool and completed == true, "Test reached its end")
		print("%s %s" % ["PASS" if before == _failures else "FAIL", test_name])
	print("Hold'em NPC: %d tests, %d checks, %d failures." % [names.size(), _checks, _failures])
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


func _turn(hole: String, board: String, match_bb: int = 0, min_bb: int = -1, raised: bool = false, stack_bb: int = 25, invested_bb: int = 0, bb: int = 2) -> Dictionary:
	var current := match_bb * bb
	var invested := invested_bb * bb
	var stack := stack_bb * bb
	var all_in := invested + stack
	var maximum := mini(5 * bb, all_in)
	var minimum := (maxi(1, match_bb * 2) if min_bb < 0 else min_bb) * bb
	if maximum == all_in:
		minimum = mini(minimum, maximum)
	var call_cost := mini(maxi(0, current - invested), stack)
	return {
		"cards": _cards(hole), "board": _cards(board), "big_blind": bb,
		"bet": invested, "bet_to_match": current, "stack": stack,
		"facing_raise": raised,
		"opponent_count": 1,
		"legal": {
			"to_call": call_cost, "min_raise_to": minimum, "max_raise_to": maximum,
			"can_wager": maximum > current and minimum <= maximum,
			"all_in_to": all_in, "all_in_call": call_cost > 0 and call_cost == stack,
			"opening_bet": current == 0,
		},
	}


func _action(turn: Dictionary, expected: String, raise_bb: int = -1, style: int = Profiles.Style.STANDARD, bluff_roll: float = 1.0) -> void:
	var decision := Postflop.decide(turn, style, bluff_roll)
	_equal(decision.action, expected, "Selected action")
	if raise_bb >= 0:
		_equal(decision.get("raise_to"), raise_bb * turn.big_blind, "Exact total wager")


func test_five_six_seven_card_evaluation() -> bool:
	var wheel := Rank.best_of(_cards("Ac 2d 3h 4s 5c"))
	_equal(Rank.category(wheel), 4, "Ace-low straight on flop")
	_equal(Rank.tiebreakers(wheel)[0], 5, "Wheel high card")
	_equal(Rank.best_of(_cards("Ac Ad Ah Ks Kd 2c")), Rank.best_of(_cards("Ac Ad Ah Ks Kd")), "Turn selects best five")
	var seven := _cards("Ac Ad Ah As Kd 2c 3c")
	_equal(Rank.category(Rank.best_of(seven)), 7, "River quads")
	_equal(Rank.tiebreakers(Rank.best_of(seven)).slice(0, 2), [14, 13], "Best quad kicker")
	_equal(Rank.best_of_seven(seven), Rank.best_of(seven), "Showdown entry point preserved")
	return true


func test_hand_tiers_and_board_contribution() -> bool:
	var cases := [
		["As Ad", "Ac 7h 2d", Postflop.Tier.STRONG],
		["Ks Qd", "Kc Qh 7s", Postflop.Tier.TWO_PAIR],
		["As Ad", "Kc 7h 2d", Postflop.Tier.OVERPAIR],
		["As Kd", "Kc 7h 2d", Postflop.Tier.TOP_PAIR_TOP_KICKER],
		["Ks Jd", "Kc 7h 2d", Postflop.Tier.TOP_PAIR],
		["As 7d", "Kc 7h 2d", Postflop.Tier.LOWER_PAIR],
		["As 2d", "Kc 7h 2s", Postflop.Tier.LOWER_PAIR],
		["9s 9d", "Kc 7h 2d", Postflop.Tier.LOWER_PAIR],
		["8s 8d", "Kc Kh 2d", Postflop.Tier.LOWER_PAIR],
		["As Qd", "Kc Kh 2d", Postflop.Tier.MISSED],
		["As Qd", "7c 7h 7d", Postflop.Tier.MISSED],
		["As Ad", "Ac 7h 7d", Postflop.Tier.STRONG],
		["7s 7d", "7c 7h 2d", Postflop.Tier.STRONG],
		["Kc Qd", "Kh Qs Ac Ad 2s", Postflop.Tier.LOWER_PAIR],
		["2s 2d", "Kc Kh Qc Qh 7d", Postflop.Tier.MISSED],
	]
	for item in cases:
		_equal(Postflop.assess(_cards(item[0]), _cards(item[1])).tier, item[2], "Tier: %s / %s" % [item[0], item[1]])
	return true


func test_opening_amounts_across_streets_and_stakes() -> bool:
	var cases := [
		["As Ad", "Ac 7h 2d", 3], ["Ks Qd", "Kc Qh 7s", 2],
		["As Ad", "Kc 7h 2d", 1], ["As Kd", "Kc 7h 2d", 2],
		["Ks Jd", "Kc 7h 2d", 1], ["As 7d", "Kc 7h 2d", 0],
		["9s 9d", "Kc 7h 2d", 0], ["As Qd", "Kc 7h 2d", 0],
	]
	for bb in [2, 4, 8]:
		for suffix in ["", " 6s", " 6s Th"]:
			for item in cases:
				var turn := _turn(item[0], item[1] + suffix, 0, -1, false, 25, 0, bb)
				_action(turn, "wager" if item[2] > 0 else "check", item[2] if item[2] > 0 else -1)
	return true


func test_new_board_cards_reclassify_a_pocket_pair() -> bool:
	_action(_turn("9s 9d", "Kc 7h 2d"), "check")
	_action(_turn("9s 9d", "Kc 7h 2d 4s 9h"), "wager", 3)
	return true


func test_exact_raise_targets_and_unlimited_first_calls() -> bool:
	_action(_turn("As Ad", "Ac 7h 2d", 1), "wager", 3)
	_action(_turn("As Ad", "Ac 7h 2d", 2), "call")
	_action(_turn("As Ad", "Ac 7h 2d", 5), "call")
	_action(_turn("As Kd", "Kc 7h 2d", 1), "wager", 2)
	_action(_turn("As Kd", "Kc 7h 2d", 2), "call")
	_action(_turn("As Kd", "Kc 7h 2d", 5), "call")
	_action(_turn("Ks Jd", "Kc 7h 2d", 5), "call")
	_action(_turn("As Ad", "Kc 7h 2d", 5), "call")
	_action(_turn("Ks Qd", "Kc Qh 7s", 5), "call")
	var closed := _turn("As Ad", "Ac 7h 2d", 1)
	closed.legal.can_wager = false
	_action(closed, "call")
	return true


func test_lower_pair_call_boundary() -> bool:
	for hole in ["As 7d", "As 2s", "9s 9d"]:
		_action(_turn(hole, "Kc 7h 2d", 1), "call")
		_action(_turn(hole, "Kc 7h 2d", 2), "fold")
	return true


func test_calls_against_raises_and_additional_cost() -> bool:
	# Each fixture has already invested 2 BB, so a 4 BB total costs 2 BB to call.
	_action(_turn("As Ad", "Ac 7h 2d", 5, -1, true, 25, 2), "call")
	_action(_turn("Ks Qd", "Kc Qh 7s", 5, -1, true, 25, 2), "call")
	_action(_turn("Ks Qd", "Kc Qh 7s", 5, -1, true, 25, 1), "fold")
	for hole in ["As Ad", "As Kd"]:
		_action(_turn(hole, "Kc 7h 2d", 4, -1, true, 25, 2), "call")
		_action(_turn(hole, "Kc 7h 2d", 5, -1, true, 25, 2), "fold")
	_action(_turn("Ks Jd", "Kc 7h 2d", 3, -1, true, 25, 2), "call")
	_action(_turn("Ks Jd", "Kc 7h 2d", 4, -1, true, 25, 2), "fold")
	_action(_turn("As 7d", "Kc 7h 2d", 3, -1, true, 25, 2), "fold")
	# Even a legal 3 BB re-raise is declined once a raise has occurred.
	_action(_turn("As Ad", "Ac 7h 2d", 2, 3, true), "call")
	return true


func test_draw_detection_and_street_limits() -> bool:
	var hole := "8h 9h"
	var flop := "Th 7c 2h"
	var hand := Postflop.assess(_cards(hole), _cards(flop))
	_check(hand.flush_draw and hand.straight_draw, "Both strong draws detected")
	_action(_turn(hole, flop), "check")
	_action(_turn(hole, flop, 2), "call")
	_action(_turn(hole, flop, 3), "fold")
	_action(_turn(hole, flop, 2, 3, true, 25, 1), "fold")
	_action(_turn(hole, flop + " 2s", 1), "call")
	_action(_turn(hole, flop + " 2s", 2), "fold")
	_action(_turn(hole, flop + " 2s Kc", 1), "fold")
	_action(_turn("Ah 7h", "Kh 7c 2h", 2), "call")
	_action(_turn("8h 9h", "Th 7c 2h 6s"), "wager", 3)
	for item in [["As 2d", "3c 4h 9s"], ["As Kd", "Qc Jh 2d"], ["Js 9d", "Qh 8c 2s"]]:
		_check(not Postflop.assess(_cards(item[0]), _cards(item[1])).straight_draw, "Gutshot is not open-ended")
		_action(_turn(item[0], item[1], 1), "fold")
	_check(Postflop.assess(_cards("3c 4d"), _cards("2h 5s 9c")).straight_draw, "2345 has ace and six outs")
	return true


func test_shared_draws_and_board_hands_are_not_private_strength() -> bool:
	var shared := Postflop.assess(_cards("Kc Qd"), _cards("7c 8d 9h Ts"))
	_check(not shared.straight_draw, "Shared four-card straight is not a private draw")
	_check(not Postflop.assess(_cards("Qc Jd"), _cards("Ah Kh 7h 2h")).flush_draw, "Shared four-card flush is not a private draw")
	_action(_turn("As Qd", "7c 7h 7d"), "check")
	_action(_turn("As Qd", "7c 7h 7d", 1), "fold")
	_action(_turn("2c 3d", "Th Jh Qh Kh Ah"), "check")
	_action(_turn("2c 3d", "Th Jh Qh Kh Ah", 5), "call")
	_action(_turn("2c 3d", "Tc Jd Qh Ks Ac", 5), "call")
	_action(_turn("2c 3d", "Kc Kd Kh Ks Ah", 5), "call")
	_action(_turn("Kc 2d", "Ac Ad Ah As 7h", 5), "call")
	_action(_turn("2c 3d", "Kc Kd Kh 7s 7h", 1), "fold")
	return true


func test_danger_overrides_and_unbeatable_hands() -> bool:
	# First-bet flop behavior stays intact; later streets become cautious.
	_action(_turn("As Ad", "Kh 7h 2h", 5), "call")
	_action(_turn("As Ad", "Kh 7h 2h 4h"), "check")
	_action(_turn("As Ad", "Kh 7h 2h 4h", 1), "call")
	_action(_turn("As Ad", "Kh 7h 2h 4h", 2), "fold")
	_action(_turn("As Ad", "Kh 7h 2h", 2, 3, true), "fold")
	_action(_turn("As Ad", "Ac 7h 2d 3s 4c", 2), "call")
	_action(_turn("As Ad", "Ac 7h 2d 3s 4c", 3), "fold")
	_action(_turn("Ks Qd", "Kc Qh 7s 8d 9c", 3, 4, true), "fold")
	_action(_turn("As Ad", "Ac 7h 7d 4h", 5, -1, true), "call")
	# Nut flush survives four-suited-board caution; a lower flush does not.
	_action(_turn("Ah Qc", "Kh 8h 4h 2h"), "wager", 3)
	_action(_turn("9h Qc", "Kh 8h 4h 2h"), "check")
	_action(_turn("9h Qc", "Kh 8h 4h 2h", 3), "fold")
	# Ace-high flush is vulnerable when a straight flush is possible.
	_action(_turn("Ah 2c", "9h Th Jh Qh"), "check")
	return true


func test_all_ins_caps_and_legal_fallbacks() -> bool:
	_action(_turn("As Ad", "Ac 7h 2d", 0, -1, false, 1), "wager", 1)
	_action(_turn("As Ad", "Ac 7h 2d", 1, -1, false, 3), "wager", 3)
	_action(_turn("As Ad", "Ac 7h 2d", 1, -1, false, 2), "call")
	_action(_turn("Ks Jd", "Kc 7h 2d", 5, -1, false, 1), "call")
	_action(_turn("As 7d", "Kc 7h 2d", 5, -1, false, 1), "call")
	var capped := _turn("As Ad", "Ac 7h 2d")
	capped.legal.max_raise_to = 4
	_action(capped, "check")
	var closed := _turn("As Ad", "Ac 7h 2d")
	closed.legal.can_wager = false
	_action(closed, "check")
	return true


func test_preflop_policy_is_preserved() -> bool:
	for hole in ["As Ad", "As Kd", "Js Jd"]:
		var turn := _turn(hole, "Kc 7h 2d", 1)
		var decision := Preflop.decide(turn)
		_equal(decision.action, "wager", "Strong/premium preflop raise")
		_equal(decision.raise_to, 4, "Preflop stays at 2 BB")
	var playable := Preflop.decide(_turn("Ks Js", "Ac 7h 2d", 1))
	_equal(playable.action, "call", "KJs remains playable, not a raising tier")
	return true


func test_public_context_raise_tracking_and_reset() -> bool:
	var engine := Hand.new()
	_check(engine.start([0, 1], 1, 2, 10), "Start heads-up hand")
	_equal(engine.get_postflop_turn(1), {}, "No postflop context preflop")
	while engine.get_view().street == Hand.Street.PREFLOP:
		var actor: int = engine.get_view().actor
		_check(engine.act(actor, "call" if engine.legal_actions().to_call > 0 else "check"), "Advance preflop")
	var context := engine.get_postflop_turn(1)
	_equal(context.cards, engine.get_debug_hole_cards(1), "Only acting NPC cards supplied")
	_equal(engine.get_postflop_turn(0), {}, "Player cannot request NPC context")
	_check(not context.has("seats") and not context.has("deck"), "Context has no other hole cards or deck")
	context.cards.clear()
	context.board.clear()
	_equal(engine.get_postflop_turn(1).cards.size(), 2, "Hole cards are copied")
	_equal(engine.get_postflop_turn(1).board.size(), 3, "Board is copied")
	_check(engine.act(1, "check"), "NPC checks")
	_check(engine.act(0, "wager", 2), "Player opens")
	_check(not engine.get_postflop_turn(1).facing_raise, "Opening bet is not a raise")
	_equal(engine.get_postflop_turn(1).raise_count, 0, "Opening bet does not increase raise count")
	_check(not engine.act(1, "wager", 3), "Illegal short raise rejected")
	_check(not engine.get_postflop_turn(1).facing_raise, "Rejected raise does not alter history")
	_check(engine.act(1, "wager", 4), "NPC raises")
	_check(engine.act(0, "wager", 6), "Player re-raises")
	_check(engine.get_postflop_turn(1).facing_raise, "Raise visible to responding NPC")
	_equal(engine.get_postflop_turn(1).raise_count, 2, "Public re-raise count is accurate")
	_check(engine.act(1, "call"), "Finish flop betting")
	_equal(engine.get_view().street, Hand.Street.TURN, "Reached turn")
	_check(not engine.get_postflop_turn(1).facing_raise, "Raise history resets each street")
	_equal(engine.get_postflop_turn(1).raise_count, 0, "Raise count resets each street")
	return true


func test_complete_hands_accept_npc_actions_and_conserve_chips() -> bool:
	seed(7841)
	var streets: Dictionary = {}
	for bb in [2, 4, 8]:
		for scenario in range(12):
			var engine := Hand.new()
			var seats: Array[int] = [0, 1, 2, 3, 4, 5]
			_check(engine.start(seats, bb / 2, bb, bb * 5), "Start full-table hand")
			var player_bet: Dictionary = {}
			var npc_rng := RandomNumberGenerator.new()
			npc_rng.seed = 913 + scenario
			var actions := 0
			while engine.get_view().actor >= 0 and actions < 300:
				var view := engine.get_view()
				streets[view.street] = true
				var actor: int = view.actor
				var legal := engine.legal_actions()
				var decision: Dictionary
				if actor == 0:
					decision = {"action": "call" if legal.to_call > 0 else "check"}
					if scenario % 4 == 3 and legal.to_call > 0:
						decision = {"action": "fold"}
					elif scenario % 4 in [1, 2] and legal.can_wager and not player_bet.has(view.street):
						decision = {"action": "wager", "raise_to": legal.min_raise_to if scenario % 4 == 1 else legal.max_raise_to}
						player_bet[view.street] = true
				else:
					var turn := engine.get_preflop_turn(actor)
					var style: int = actor % 5 if scenario >= 6 else Profiles.Style.STANDARD
					if turn.is_empty():
						var post := engine.get_postflop_turn(actor)
						var roll := npc_rng.randf() if Postflop.can_bluff(post, style) else 1.0
						decision = Postflop.decide(post, style, roll)
					else:
						decision = Preflop.decide(turn, style)
				_check(engine.act(actor, decision.action, decision.get("raise_to", 0)), "NPC/player action accepted: %s" % str(decision))
				actions += 1
			_equal(engine.get_view().street, Hand.Street.COMPLETE, "Hand completes without a stalled action")
			var total := 0
			for seat in seats:
				total += engine.get_seat_stack(seat)
			_equal(total, Hand.STARTING_STACK * seats.size(), "All chips conserved")
	for street in [Hand.Street.PREFLOP, Hand.Street.FLOP, Hand.Street.TURN, Hand.Street.RIVER]:
		_check(streets.has(street), "Simulation exercised street %d" % street)
	return true


func test_tight_passive_preflop_range_and_raise_limits() -> bool:
	var style := Profiles.Style.TIGHT_PASSIVE
	for hole in ["7s 2s", "4s 4d", "As 5s", "Ks Td"]:
		_equal(Preflop.decide(_turn(hole, "Kc 7h 2d", 1), style).action, "fold", "Tight range excludes %s" % hole)
		_equal(Preflop.decide(_turn(hole, "Kc 7h 2d", 1, -1, false, 25, 1), style).action, "check", "Weak hand keeps a free check")
	for hole in ["Ks Js", "5s 5d", "As 9s", "Js Jd", "As Qd"]:
		_equal(Preflop.decide(_turn(hole, "Kc 7h 2d", 1), style).action, "call", "Playable/Strong enters without raising")
	var premium := Preflop.decide(_turn("As Ad", "Kc 7h 2d", 1), style)
	_equal(premium, {"action": "wager", "raise_to": 4}, "Only Premium raises to 2 BB")
	_equal(Preflop.decide(_turn("Ks Js", "Ac 7h 2d", 2), style).action, "call", "Playable calls through 2 BB")
	_equal(Preflop.decide(_turn("Ks Js", "Ac 7h 2d", 3), style).action, "fold", "Playable folds above 2 BB")
	_equal(Preflop.decide(_turn("Js Jd", "Kc 7h 2d", 3), style).action, "call", "Strong calls through 3 BB")
	_equal(Preflop.decide(_turn("Js Jd", "Kc 7h 2d", 4), style).action, "fold", "Strong folds above 3 BB")
	_equal(Preflop.decide(_turn("As Ad", "Kc 7h 2d", 5), style).action, "call", "Premium continues against larger wagers")
	return true


func test_tight_passive_opening_rules_and_no_bluffs() -> bool:
	var style := Profiles.Style.TIGHT_PASSIVE
	for suffix in ["", " 6s", " 6s Th"]:
		for hole in ["As Ad", "As Kd", "Ks Jd", "As 7d", "As Qd"]:
			_action(_turn(hole, "Kc 7h 2d" + suffix), "check", -1, style)
		_action(_turn("Ks Qd", "Kc Qh 7s" + suffix), "wager", 2, style)
		_action(_turn("As Ad", "Ac 7h 2d" + suffix), "wager", 3, style)
	_action(_turn("8h 9h", "Th 7c 2h"), "check", -1, style)
	_action(_turn("As Qd", "Kc 7h 2d", 1), "fold", -1, style)
	return true


func test_tight_passive_first_bet_call_boundaries() -> bool:
	var style := Profiles.Style.TIGHT_PASSIVE
	for item in [["Ks Qd", "Kc Qh 7s", 3], ["As Ad", "Kc 7h 2d", 2], ["As Kd", "Kc 7h 2d", 2], ["Ks Jd", "Kc 7h 2d", 1], ["As 7d", "Kc 7h 2d", 1]]:
		_action(_turn(item[0], item[1], item[2]), "call", -1, style)
		_action(_turn(item[0], item[1], item[2] + 1), "fold", -1, style)
	_action(_turn("As Ad", "Ac 7h 2d", 5), "call", -1, style)
	# Limits are the remaining cost, even when a larger total has been matched.
	_action(_turn("As Kd", "Kc 7h 2d", 4, -1, false, 25, 2), "call", -1, style)
	return true


func test_tight_passive_only_full_house_or_better_raises() -> bool:
	var style := Profiles.Style.TIGHT_PASSIVE
	for item in [["As Ad", "Ac 7h 2d"], ["Ks Qd", "Kc Qh 7s"], ["Ah Kh", "Qh Jh Th"], ["9s 8d", "Tc 7h 6d"]]:
		# Royal flush qualifies for the full-house-or-better raise; other cases call.
		var royal: bool = item[0] == "Ah Kh"
		_action(_turn(item[0], item[1], 1), "wager" if royal else "call", 3 if royal else -1, style)
	_action(_turn("As Ad", "Ac 7h 7d", 1), "wager", 3, style)
	_action(_turn("As Ad", "Ac 7h 7d", 2), "call", -1, style)
	_action(_turn("As Ad", "Ac 7h 7d", 2, 3, true), "call", -1, style)
	return true


func test_tight_passive_draws_danger_and_short_stacks() -> bool:
	var style := Profiles.Style.TIGHT_PASSIVE
	for board in ["Th 7c 2h", "Th 7c 2h 2s"]:
		_action(_turn("8h 9h", board, 1), "call", -1, style)
		_action(_turn("8h 9h", board, 2), "fold", -1, style)
	_action(_turn("8h 9h", "Th 7c 2h 2s Kc", 1), "fold", -1, style)
	_action(_turn("8h 9h", "Th 7c 2h", 2, 3, true, 25, 1), "fold", -1, style)
	_action(_turn("As Ad", "Kh 7h 2h 4h"), "check", -1, style)
	_action(_turn("As Ad", "Kh 7h 2h 4h", 2), "fold", -1, style)
	_action(_turn("As Ad", "Ac 7h 2d", 0, -1, false, 1), "wager", 1, style)
	_action(_turn("As Kd", "Kc 7h 2d", 5, -1, false, 1), "call", -1, style)
	return true


func test_profile_defaults_and_calls_do_not_mutate_inputs() -> bool:
	for turn in [_turn("As Kd", "Kc 7h 2d"), _turn("Ks Qd", "Kc Qh 7s", 5), _turn("8h 9h", "Th 7c 2h", 2)]:
		var before: Dictionary = turn.duplicate(true)
		var standard := Postflop.decide(turn)
		_equal(Postflop.decide(turn, Profiles.Style.STANDARD), standard, "Explicit Standard matches default")
		_equal(Postflop.decide(turn, 999), standard, "Unknown style falls back to Standard")
		var passive := Postflop.decide(turn, Profiles.Style.TIGHT_PASSIVE)
		_equal(Postflop.decide(turn, Profiles.Style.TIGHT_PASSIVE), passive, "Profile is deterministic")
		var aggressive := Postflop.decide(turn, Profiles.Style.TIGHT_AGGRESSIVE)
		_equal(Postflop.decide(turn, Profiles.Style.TIGHT_AGGRESSIVE), aggressive, "Aggressive policy is deterministic")
		var loose := Postflop.decide(turn, Profiles.Style.LOOSE_PASSIVE)
		_equal(Postflop.decide(turn, Profiles.Style.LOOSE_PASSIVE), loose, "Loose-passive policy is deterministic")
		var lag := Postflop.decide(turn, Profiles.Style.LOOSE_AGGRESSIVE, 0.2)
		_equal(Postflop.decide(turn, Profiles.Style.LOOSE_AGGRESSIVE, 0.2), lag, "Same explicit bluff roll gives same decision")
		_equal(Postflop.decide(turn), standard, "Passive evaluation does not change Standard")
		_equal(turn, before, "No input mutation")
	_equal(Preflop.decide(_turn("Ks Js", "Ac 7h 2d", 1), 999), Preflop.decide(_turn("Ks Js", "Ac 7h 2d", 1)), "Unknown preflop style uses Standard")
	return true


func test_display_respects_per_seat_styles() -> bool:
	for style in [Profiles.Style.STANDARD, Profiles.Style.TIGHT_PASSIVE, Profiles.Style.TIGHT_AGGRESSIVE, Profiles.Style.LOOSE_PASSIVE, Profiles.Style.LOOSE_AGGRESSIVE]:
		var view: Control = DebugScene.instantiate()
		view.use_game_wallet = false
		view.ai_action_delay = 0.0
		view.deal_delay = 0.0
		view.occupied_ai_seats.assign([1])
		root.add_child(view)
		await process_frame
		# Pin only this test fixture's actor; live visits always generate four-type rosters.
		view._npc_styles[1] = style
		view._refresh(view._hand.get_view())
		_equal(view.get_npc_style(1), style, "Seat uses its selected profile")
		for seat in range(2, 6):
			_check(Profiles.PLAYER_TYPES.has(view.get_npc_style(seat)), "Other slots have a generated player type")
		_equal(view.get_npc_style(-1), Profiles.Style.STANDARD, "Invalid seat falls back")
		_equal(view._seats[1].name, "NPC 1", "Seat identity does not expose its style")
		var engine: RefCounted = view._hand
		var seats: Array[int] = [0, 1]
		_check(engine.start(seats, 1, 2, 10), "Start profile display fixture")
		while engine.get_view().street == Hand.Street.PREFLOP:
			_check(engine.act(engine.get_view().actor, "call" if engine.legal_actions().to_call > 0 else "check"), "Reach flop")
		engine._board = _cards("Kc 7h 2d")
		engine._seats[1].cards = _cards("As Kd")
		engine._seats[0].cards = _cards("Qs Jd")
		await view._take_npc_turns()
		_equal(engine.get_view().actor, 0, "Profile yields to player")
		_equal(engine.legal_actions().to_call, 0 if style in [Profiles.Style.TIGHT_PASSIVE, Profiles.Style.LOOSE_PASSIVE] else 4, "Aggressive/Standard bet top pair; passive styles check")
		for hidden_style in Profiles.PLAYER_TYPES:
			var type_name: String = Profiles.settings(hidden_style).name
			_check(not view._history.get_parsed_text().contains(type_name), "Hand history keeps type hidden")
			_check(not view._status_label.text.contains(type_name), "Turn prompt keeps type hidden")
		view.queue_free()
		await process_frame
	return true


func test_tight_aggressive_preflop_is_selective_and_raises_strong_hands() -> bool:
	var style := Profiles.Style.TIGHT_AGGRESSIVE
	for hole in ["7s 2s", "4s 4d", "As 5s"]:
		_equal(Preflop.decide(_turn(hole, "Kc 7h 2d", 1), style).action, "fold", "Aggression does not widen starting range")
		_equal(Preflop.decide(_turn(hole, "Kc 7h 2d", 1, -1, false, 25, 1), style).action, "check", "Free checks retained")
	for hole in ["Ks Js", "5s 5d"]:
		_equal(Preflop.decide(_turn(hole, "Ac 7h 2d", 1), style).action, "call", "Playable hands call")
	for hole in ["As Ad", "As Qd", "Js Jd"]:
		_equal(Preflop.decide(_turn(hole, "Kc 7h 2d", 1), style), {"action": "wager", "raise_to": 4}, "Strong/Premium still capped at 2 BB")
	_equal(Preflop.decide(_turn("Js Jd", "Kc 7h 2d", 4), style).action, "fold", "Strong preflop limit remains tight")
	return true


func test_tight_aggressive_opening_targets_across_streets() -> bool:
	var style := Profiles.Style.TIGHT_AGGRESSIVE
	for bb in [2, 4, 8]:
		for suffix in ["", " 6s", " 6s Th"]:
			for item in [["As Ad", "Ac 7h 2d", 3], ["Ks Qd", "Kc Qh 7s", 3], ["As Ad", "Kc 7h 2d", 2], ["As Kd", "Kc 7h 2d", 2], ["Ks Jd", "Kc 7h 2d", 1]]:
				_action(_turn(item[0], item[1] + suffix, 0, -1, false, 25, 0, bb), "wager", item[2], style)
	return true


func test_tight_aggressive_draw_bets_and_no_pure_bluffs() -> bool:
	var style := Profiles.Style.TIGHT_AGGRESSIVE
	for board in ["Th 7c 2h", "Th 7c 2h 2s"]:
		_action(_turn("8h 9h", board), "wager", 2, style)
	_action(_turn("8h 9h", "Th 7c 2h", 2), "call", -1, style)
	_action(_turn("8h 9h", "Th 7c 2h 2s", 2), "fold", -1, style)
	_action(_turn("8h 9h", "Th 7c 2h 2s Kc"), "check", -1, style)
	_action(_turn("8h 9h", "Th 7c 2h 2s Kc", 1), "fold", -1, style)
	for item in [["As Qd", "Kc 7h 2d"], ["Js 9d", "Qh 8c 2s"], ["As 2d", "3c 4h 9s"], ["As Kd", "Qc Jh 2d"]]:
		_action(_turn(item[0], item[1]), "check", -1, style)
		_action(_turn(item[0], item[1], 1), "fold", -1, style)
	_action(_turn("Kc Qd", "7c 8d 9h Ts"), "check", -1, style)
	return true


func test_tight_aggressive_legal_minimum_raises_and_bounds() -> bool:
	var style := Profiles.Style.TIGHT_AGGRESSIVE
	_action(_turn("As Ad", "Ac 7h 2d", 2), "wager", 4, style)
	_action(_turn("Ks Qd", "Kc Qh 7s", 2), "wager", 4, style)
	_action(_turn("As Ad", "Kc 7h 2d", 1), "wager", 2, style)
	_action(_turn("As Kd", "Kc 7h 2d", 2), "wager", 4, style)
	var half := _turn("As Ad", "Ac 7h 2d", 2)
	half.bet_to_match = 5 # A 2.5 BB opening bet requires a 5 BB full raise.
	half.legal.to_call = 5
	half.legal.min_raise_to = 10
	_action(half, "wager", 5, style)
	_action(_turn("As Ad", "Ac 7h 2d", 3), "call", -1, style)
	var closed := _turn("As Ad", "Ac 7h 2d", 2)
	closed.legal.can_wager = false
	_action(closed, "call", -1, style)
	_action(_turn("As Ad", "Ac 7h 2d", 0, -1, false, 1), "wager", 1, style)
	_action(_turn("8h 9h", "Th 7c 2h", 0, -1, false, 1), "wager", 1, style)
	return true


func test_tight_aggressive_reraises_are_bounded_and_value_only() -> bool:
	var style := Profiles.Style.TIGHT_AGGRESSIVE
	var turn := _turn("As Ad", "Ac 7h 2d", 2, 3, true)
	turn.raise_count = 1
	_action(turn, "wager", 3, style)
	turn.raise_count = 2
	_action(turn, "call", -1, style)
	_action(_turn("As Ad", "Kc 7h 2d", 2, 3, true), "call", -1, style)
	_action(_turn("Ks Qd", "Kc Qh 7s", 2, 3, true), "call", -1, style)
	_action(_turn("8h 9h", "Th 7c 2h", 2, 3, true), "fold", -1, style)
	return true


func test_tight_aggressive_call_limits_and_danger_overrides() -> bool:
	var style := Profiles.Style.TIGHT_AGGRESSIVE
	for hole in ["As Ad", "As Kd"]:
		_action(_turn(hole, "Kc 7h 2d", 3), "call", -1, style)
		_action(_turn(hole, "Kc 7h 2d", 4), "fold", -1, style)
	_action(_turn("Ks Qd", "Kc Qh 7s", 4), "call", -1, style)
	_action(_turn("Ks Qd", "Kc Qh 7s", 5), "fold", -1, style)
	_action(_turn("As Ad", "Kh 7h 2h 4h"), "check", -1, style)
	_action(_turn("As Ad", "Kh 7h 2h 4h", 2), "fold", -1, style)
	_action(_turn("As Ad", "Ac 7h 2d 3s 4c", 3), "fold", -1, style)
	_action(_turn("9h Qc", "Kh 8h 4h 2h"), "check", -1, style)
	return true


func test_loose_passive_preflop_range_call_limits_and_no_raises() -> bool:
	var style := Profiles.Style.LOOSE_PASSIVE
	for hole in ["7s 2s", "Ks Td", "4s 4d", "As 5s", "Ks Js", "Js Jd", "As Ad"]:
		_equal(Preflop.decide(_turn(hole, "Kc 7h 2d", 1), style).action, "call", "Wide range enters without raising: %s" % hole)
	_equal(Preflop.decide(_turn("7s 2d", "Kc 7h 2s", 1), style).action, "fold", "Weak offsuit hands are excluded")
	_equal(Preflop.decide(_turn("7s 2d", "Kc 7h 2s", 1, -1, false, 25, 1), style).action, "check", "Weak hand keeps a free check")
	for item in [["7s 2s", 2], ["4s 4d", 3], ["Ks Js", 3], ["Js Jd", 4]]:
		_equal(Preflop.decide(_turn(item[0], "Ac 7h 2d", item[1]), style).action, "call", "Preflop call boundary accepted")
		_equal(Preflop.decide(_turn(item[0], "Ac 7h 2d", item[1] + 1), style).action, "fold", "Preflop boundary exceeded")
	_equal(Preflop.decide(_turn("As Ad", "Kc 7h 2d", 5), style).action, "call", "Premium continues but never raises")
	return true


func test_loose_passive_small_monster_openings_across_streets() -> bool:
	var style := Profiles.Style.LOOSE_PASSIVE
	for bb in [2, 4, 8]:
		for suffix in ["", " 6s", " 6s Th"]:
			_action(_turn("As Ad", "Ac 7h 2d" + suffix, 0, -1, false, 25, 0, bb), "wager", 1, style)
			for item in [["Ks Qd", "Kc Qh 7s"], ["As Ad", "Kc 7h 2d"], ["As Kd", "Kc 7h 2d"], ["Ks Jd", "Kc 7h 2d"], ["As 7d", "Kc 7h 2d"]]:
				_action(_turn(item[0], item[1] + suffix, 0, -1, false, 25, 0, bb), "check", -1, style)
	return true


func test_loose_passive_calls_private_pairs_without_raising() -> bool:
	var style := Profiles.Style.LOOSE_PASSIVE
	for item in [["Ks Qd", "Kc Qh 7s"], ["As Ad", "Kc 7h 2d"], ["As Kd", "Kc 7h 2d"], ["Ks Jd", "Kc 7h 2d"], ["As 7d", "Kc 7h 2d"], ["As 2s", "Kc 7h 2d"], ["9s 9d", "Kc 7h 2d"]]:
		_action(_turn(item[0], item[1], 5), "call", -1, style)
		_action(_turn(item[0], item[1], 5, -1, true), "call", -1, style)
	for item in [["As Ad", "Ac 7h 2d"], ["As Ad", "Ac 7h 7d"], ["Ah Kh", "Qh Jh Th"]]:
		_action(_turn(item[0], item[1], 1), "call", -1, style)
		_action(_turn(item[0], item[1], 2, 3, true), "call", -1, style)
	return true


func test_loose_passive_draws_misses_and_shared_board_strength() -> bool:
	var style := Profiles.Style.LOOSE_PASSIVE
	_action(_turn("8h 9h", "Th 7c 2h"), "check", -1, style)
	_action(_turn("8h 9h", "Th 7c 2h", 2), "call", -1, style)
	_action(_turn("8h 9h", "Th 7c 2h", 3), "fold", -1, style)
	_action(_turn("8h 9h", "Th 7c 2h 2s", 1), "call", -1, style)
	_action(_turn("8h 9h", "Th 7c 2h 2s", 2), "fold", -1, style)
	_action(_turn("8h 9h", "Th 7c 2h 2s Kc", 1), "fold", -1, style)
	_action(_turn("8h 9h", "Th 7c 2h", 2, 3, true), "fold", -1, style)
	for item in [["As Qd", "Kc 7h 2d"], ["As Qd", "7c 7h 7d"], ["As Qd", "Kc Kh 2d"]]:
		_action(_turn(item[0], item[1]), "check", -1, style)
		_action(_turn(item[0], item[1], 1), "fold", -1, style)
	_action(_turn("2c 3d", "Th Jh Qh Kh Ah", 5), "call", -1, style)
	return true


func test_loose_passive_danger_and_all_in_calls() -> bool:
	var style := Profiles.Style.LOOSE_PASSIVE
	_action(_turn("As Ad", "Kh 7h 2h 4h"), "check", -1, style)
	_action(_turn("As Ad", "Kh 7h 2h 4h", 1), "call", -1, style)
	_action(_turn("As Ad", "Kh 7h 2h 4h", 2), "fold", -1, style)
	_action(_turn("As Ad", "Ac 7h 2d 3s 4c"), "check", -1, style)
	_action(_turn("As Ad", "Ac 7h 2d 3s 4c", 3), "fold", -1, style)
	_action(_turn("As 7d", "Kc 7h 2d", 5, -1, false, 1), "call", -1, style)
	_action(_turn("As Ad", "Ac 7h 2d", 0, -1, false, 1), "wager", 1, style)
	return true


func test_loose_aggressive_range_and_value_actions() -> bool:
	var style := Profiles.Style.LOOSE_AGGRESSIVE
	for hole in ["7s 2s", "4s 4d", "As 5s"]:
		_equal(Preflop.decide(_turn(hole, "Kc 7h 2d", 1), style).action, "call", "Loose range enters speculative hands")
	for hole in ["Ks Js", "5s 5d", "Js Jd", "As Ad"]:
		_equal(Preflop.decide(_turn(hole, "Kc 7h 2d", 1), style), {"action": "wager", "raise_to": 4}, "Playable or better raises to 2 BB")
	_equal(Preflop.decide(_turn("7s 2d", "Kc 7h 2s", 1), style).action, "fold", "Weak offsuit remains excluded")
	for bb in [2, 4, 8]:
		for item in [["As 7d", "Kc 7h 2d", 1], ["Ks Jd", "Kc 7h 2d", 1], ["As Ad", "Kc 7h 2d", 2], ["Ks Qd", "Kc Qh 7s", 3], ["As Ad", "Ac 7h 2d", 3]]:
			_action(_turn(item[0], item[1], 0, -1, false, 25, 0, bb), "wager", item[2], style, 0.0)
	_action(_turn("As Kd", "Kc 7h 2d", 2), "wager", 4, style)
	_action(_turn("Ks Jd", "Kc 7h 2d", 1), "wager", 2, style)
	_action(_turn("Ks Jd", "Kc 7h 2d", 3), "fold", -1, style)
	return true


func test_loose_aggressive_bluff_chance_boundary_and_streets() -> bool:
	var style := Profiles.Style.LOOSE_AGGRESSIVE
	for board in ["Kc 7h 2d", "Kc 7h 2d 5s"]:
		var turn := _turn("As Qd", board)
		_check(Postflop.can_bluff(turn, style), "Dry heads-up flop/turn qualifies")
		for roll in [0.0, 0.2, 0.399999]:
			_action(turn, "wager", 2, style, roll)
		for roll in [-0.1, 0.4, 0.8, 1.0]:
			_action(turn, "check", -1, style, roll)
		var bluffs := 0
		for index in range(100):
			if Postflop.decide(turn, style, float(index) / 100.0).action == "wager":
				bluffs += 1
		_equal(bluffs, 40, "Exactly 40 of 100 evenly spaced rolls bluff")
	var river := _turn("As Qd", "Kc 7h 2d 5s 9h")
	_check(not Postflop.can_bluff(river, style), "No river pure bluffs")
	_action(river, "check", -1, style, 0.0)
	return true


func test_loose_aggressive_bluff_eligibility_guards() -> bool:
	var style := Profiles.Style.LOOSE_AGGRESSIVE
	var cases: Array[Dictionary] = []
	for opponents in [0, 2, 5]:
		var multi := _turn("As Qd", "Kc 7h 2d")
		multi.opponent_count = opponents
		cases.append(multi)
	var missing := _turn("As Qd", "Kc 7h 2d")
	missing.erase("opponent_count")
	cases.append(missing)
	for item in [["As Qd", "Kc Kh 2d"], ["As Qd", "Kc 7c 2c"], ["9s 2s", "Kc Qh Jd"]]:
		cases.append(_turn(item[0], item[1]))
	var raised := _turn("As Qd", "Kc 7h 2d")
	raised.facing_raise = true
	cases.append(raised)
	var closed := _turn("As Qd", "Kc 7h 2d")
	closed.legal.can_wager = false
	cases.append(closed)
	var capped := _turn("As Qd", "Kc 7h 2d")
	capped.legal.max_raise_to = 2
	cases.append(capped)
	var minimum := _turn("As Qd", "Kc 7h 2d")
	minimum.legal.min_raise_to = 6
	cases.append(minimum)
	cases.append(_turn("As Qd", "Kc 7h 2d", 0, -1, false, 2))
	cases.append(_turn("As Qd", "Kc 7h 2d", 0, -1, false, 1))
	for turn in cases:
		_check(not Postflop.can_bluff(turn, style), "Bluff guard rejects %s" % str(turn))
		_action(turn, "check", -1, style, 0.0)
	var facing := _turn("As Qd", "Kc 7h 2d", 1)
	_check(not Postflop.can_bluff(facing, style), "Cannot bluff into an existing bet")
	_action(facing, "fold", -1, style, 0.0)
	for other in [Profiles.Style.STANDARD, Profiles.Style.TIGHT_PASSIVE, Profiles.Style.TIGHT_AGGRESSIVE, Profiles.Style.LOOSE_PASSIVE]:
		var turn := _turn("As Qd", "Kc 7h 2d")
		_check(not Postflop.can_bluff(turn, other), "Other profiles never pure bluff")
		_action(turn, "check", -1, other, 0.0)
	return true


func test_loose_aggressive_draws_are_separate_from_pure_bluffs() -> bool:
	var style := Profiles.Style.LOOSE_AGGRESSIVE
	for board in ["Th 7c 2h", "Th 7c 2h 2s"]:
		var turn := _turn("8h 9h", board)
		_check(not Postflop.can_bluff(turn, style), "Strong draw uses its own bet rule")
		_action(turn, "wager", 2, style, 0.9)
	_action(_turn("8h 9h", "Th 7c 2h", 2), "call", -1, style)
	_action(_turn("8h 9h", "Th 7c 2h 2s", 2), "fold", -1, style)
	_action(_turn("8h 9h", "Th 7c 2h 2s Kc"), "check", -1, style, 0.0)
	var pair := _turn("As 7d", "Kc 7h 2d")
	_check(not Postflop.can_bluff(pair, style), "Made pair uses value rule")
	_action(pair, "wager", 1, style, 0.0)
	_action(_turn("As Ad", "Kh 7h 2h 4h", 2), "fold", -1, style, 0.0)
	return true


func test_public_opponent_count_excludes_folded_seats() -> bool:
	var engine := Hand.new()
	_check(engine.start([0, 1, 2], 1, 2, 10), "Start three seats")
	while engine.get_view().street == Hand.Street.PREFLOP:
		_check(engine.act(engine.get_view().actor, "call" if engine.legal_actions().to_call > 0 else "check"), "Reach flop")
	_equal(engine.get_postflop_turn(1).opponent_count, 2, "Two live opponents")
	_check(engine.act(1, "check"), "First NPC checks")
	_check(engine.act(2, "wager", 2), "Second NPC bets")
	_check(engine.act(0, "fold"), "Player folds")
	_equal(engine.get_postflop_turn(1).opponent_count, 1, "Folded player excluded")
	return true


func test_bluff_random_streams_are_separate_from_the_deck() -> bool:
	var view: Control = DebugScene.instantiate()
	seed(1935)
	var expected := randi()
	seed(1935)
	var first: RandomNumberGenerator = view.get_npc_rng(1)
	first.randf()
	_equal(randi(), expected, "Local bluff RNG does not consume global deck randomness")
	var second: RandomNumberGenerator = view.get_npc_rng(2)
	_check(first != second, "Each seat has its own RNG")
	var before: int = second.state
	first.randf()
	_equal(second.state, before, "One seat does not consume another seat's stream")
	view.free()
	return true


func test_display_executes_one_bluff_roll_then_folds_to_a_raise() -> bool:
	var view: Control = DebugScene.instantiate()
	view.use_game_wallet = false
	view.ai_action_delay = 0.0
	view.deal_delay = 0.0
	view.occupied_ai_seats.assign([1])
	root.add_child(view)
	await process_frame
	view._npc_styles[1] = Profiles.Style.LOOSE_AGGRESSIVE
	var engine: RefCounted = view._hand
	var seats: Array[int] = [0, 1]
	_check(engine.start(seats, 1, 2, 10), "Start bluff display fixture")
	while engine.get_view().street == Hand.Street.PREFLOP:
		_check(engine.act(engine.get_view().actor, "call" if engine.legal_actions().to_call > 0 else "check"), "Reach flop")
	engine._board = _cards("Kc 7h 2d")
	engine._seats[1].cards = _cards("As Qd")
	engine._seats[0].cards = _cards("Js Td")
	var rng := RandomNumberGenerator.new()
	var chosen_seed := -1
	var expected_state: int = 0
	for candidate in range(100):
		rng.seed = candidate
		if rng.randf() < 0.4:
			chosen_seed = candidate
			expected_state = rng.state
			break
	_check(chosen_seed >= 0, "Found a reproducible bluff roll")
	rng.seed = chosen_seed
	view._npc_rngs[1] = rng
	await view._take_npc_turns()
	_equal(engine.legal_actions().to_call, 4, "Real controller sends 2 BB pure bluff")
	_equal(rng.state, expected_state, "Exactly one random roll consumed")
	view._refresh(engine.get_view())
	_equal(rng.state, expected_state, "Rendering does not reroll")
	_check(engine.act(0, "wager", 8), "Player raises bluff to 4 BB")
	await view._take_npc_turns()
	_check(engine.get_view().seats[1].folded, "Unimproved bluff folds to raise")
	_equal(rng.state, expected_state, "Facing a raise consumes no bluff roll")
	view.queue_free()
	await process_frame
	return true


func test_display_uses_the_postflop_policy() -> bool:
	var view: Control = DebugScene.instantiate()
	view.use_game_wallet = false
	view.ai_action_delay = 0.0
	view.deal_delay = 0.0
	view.occupied_ai_seats.assign([1])
	root.add_child(view)
	await process_frame
	view._npc_styles[1] = Profiles.Style.STANDARD
	var engine: RefCounted = view._hand
	var seats: Array[int] = [0, 1]
	_check(engine.start(seats, 1, 2, 10), "Start display fixture")
	while engine.get_view().street == Hand.Street.PREFLOP:
		var actor: int = engine.get_view().actor
		_check(engine.act(actor, "call" if engine.legal_actions().to_call > 0 else "check"), "Reach display flop")
	# Fix a visible scenario after dealing, so the test exercises the real screen's
	# NPC loop without depending on shuffled cards or exposing cards to its policy.
	engine._board = _cards("Ac 7h 2d")
	engine._seats[1].cards = _cards("As Ad")
	engine._seats[0].cards = _cards("Ks Qd")
	await view._take_npc_turns()
	_equal(engine.get_view().actor, 0, "NPC yields to the player")
	_equal(engine.legal_actions().to_call, 6, "Screen sends the NPC's 3 BB value bet")
	var history: String = view._history.get_parsed_text()
	_check(history.contains("Bet 6"), "NPC wager appears in history: %s" % history)
	view.queue_free()
	await process_frame
	return true
