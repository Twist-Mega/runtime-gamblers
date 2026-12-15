extends RefCounted

## Profile-based policy. Random bluff rolls are supplied separately by the caller.
## Inputs contain only the acting NPC's cards and public table information.

const Rank := preload("res://scripts/holdem/holdem_hand_rank.gd")
const Profiles := preload("res://scripts/holdem/holdem_npc_profiles.gd")

enum Tier { MISSED, LOWER_PAIR, TOP_PAIR, TOP_PAIR_TOP_KICKER, OVERPAIR, TWO_PAIR, STRONG }

## The default roll disables pure bluffs. Controllers supply one [0, 1] sample
## for an eligible action; identical inputs/rolls always return the same action.
static func decide(turn: Dictionary, style: int = Profiles.Style.STANDARD, bluff_roll: float = 1.0) -> Dictionary:
	# Read the selected NPC profile's betting sizes, call limits, and bluff settings.
	var profile := Profiles.settings(style)
	var cards: Array[int] = turn.cards
	var board: Array[int] = turn.board
	# Evaluate hand strength and possible flush/straight draws using its cards and the board.
	var hand := assess(cards, board)
	# Read the engine's legal actions, cost to call, and allowed betting amounts.
	var legal: Dictionary = turn.legal
	var to_call: int = legal.to_call
	var raised: bool = turn.facing_raise
	var big_blind: int = turn.big_blind
	var tier: int = hand.tier

	# A shared unbeatable board (or its unbeatable private kicker) warrants no
	# value bet, but must not be discarded as a missed private combination.
	if tier == Tier.MISSED and hand.category >= 4 and not _can_be_beaten(cards, board, hand.score):
		return {"action": "call" if to_call > 0 else "check"}

	# Board danger can prevent betting and reduce how much this NPC will call.
	var caution := _caution_limit_bb(hand, cards, board, raised)
	# Use the hand's tier to select a profile bet size, then convert big blinds to chips.
	var target: int = profile.postflop_open_to_bb[tier] * big_blind
	if hand.flush_draw or hand.straight_draw:
		var draw_targets: Array = profile.get("draw_open_to_bb", [0, 0, 0])
		target = maxi(target, int(draw_targets[board.size() - 3]) * big_blind)
	# With nothing to call, choose a legal opening bet, an eligible bluff, or a check.
	if to_call == 0:
		if legal.opening_bet and caution < 0:
			# Only opening bets can shrink to a legal short all-in.
			target = mini(target, legal.all_in_to)
			if target > 0 and _legal_target(legal, target):
				# Bet only after checking the engine's minimum and maximum wager limits.
				return {"action": "wager", "raise_to": target}
		# Bluff eligibility also checks legality; the supplied roll decides whether to bluff.
		if _bluff_eligible(turn, hand, profile) and bluff_roll >= 0.0 and bluff_roll < profile.bluff_chance:
			return {"action": "wager", "raise_to": int(profile.bluff_to_bb) * big_blind}
		return {"action": "check"} # No bet selected, so stay in the hand for free.

	# Facing a bet, read this profile's call limit for the hand tier and raise situation.
	var limits: Array = profile.postflop_raise_call_bb if raised else profile.postflop_first_call_bb
	var limit_bb: int = limits[tier]
	if not raised and limit_bb >= 0 and (hand.flush_draw or hand.straight_draw):
		var draw_limit: int = profile.draw_call_bb[board.size() - 3]
		limit_bb = maxi(limit_bb, draw_limit)
	if caution >= 0:
		limit_bb = caution if limit_bb < 0 else mini(limit_bb, caution)
	if limit_bb >= 0 and to_call > limit_bb * big_blind:
		return {"action": "fold"} # Calling costs more than this profile allows here.

	# Only profiles opting in can increase targets or re-raise. Existing styles
	# retain exact targets and call/fold after raises.
	var raise_count: int = turn.get("raise_count", 1 if raised else 0)
	var can_reraise: bool = raised and tier >= profile.get("reraise_min_tier", 999) and raise_count <= profile.get("max_raises_before_reraise", 0)
	if (not raised or can_reraise) and caution < 0 and hand.category >= profile.postflop_raise_min_category:
		var raise_target: int = profile.postflop_raise_to_bb[tier] * big_blind
		if raise_target > 0 and profile.get("raise_to_minimum", false):
			raise_target = maxi(raise_target, legal.min_raise_to)
		if raise_target > 0 and _legal_target(legal, raise_target):
			# Raise when the profile permits it and the target is a legal wager.
			return {"action": "wager", "raise_to": raise_target}
	# The call passed the profile's limits and board caution checks; no raise was selected.
	return {"action": "call"}


## Keep assessment independent of action selection so every street can reuse it.
static func assess(cards: Array[int], board: Array[int]) -> Dictionary:
	var combined := cards.duplicate()
	combined.append_array(board)
	var score := Rank.best_of(combined)
	var category := Rank.category(score)
	var values := Rank.tiebreakers(score)
	var board_ranks := _rank_counts(board)
	var board_suits := _suit_counts(board)
	var private_strong := _private_strong_combination(board, board_ranks, category, values, score)
	var tier := Tier.STRONG if private_strong else _pair_tier(cards, board_ranks, category, values)
	var paired := false
	for count in board_ranks:
		paired = paired or count >= 2
	return {
		"score": score,
		"category": category,
		"tier": tier,
		"board_paired": paired,
		"board_suits": board_suits.max(),
		"board_straight": _straight_board_count(board_ranks),
		"flush_draw": board.size() < 5 and _flush_draw(cards, combined),
		"straight_draw": board.size() < 5 and category < 4 and _straight_draw(board_ranks, combined),
	}


## Let the controller draw exactly once per eligible action, not per rendered frame.
static func can_bluff(turn: Dictionary, style: int) -> bool:
	var profile := Profiles.settings(style)
	if profile.get("bluff_chance", 0.0) <= 0.0:
		return false
	return _bluff_eligible(turn, assess(turn.cards, turn.board), profile)


static func _bluff_eligible(turn: Dictionary, hand: Dictionary, profile: Dictionary) -> bool:
	if profile.get("bluff_chance", 0.0) <= 0.0:
		return false
	if not profile.bluff_board_sizes.has(turn.board.size()) or turn.get("opponent_count", 0) != 1:
		return false
	if hand.tier != Tier.MISSED or hand.flush_draw or hand.straight_draw:
		return false
	if hand.board_paired or hand.board_suits >= 3 or hand.board_straight >= 3:
		return false
	var legal: Dictionary = turn.legal
	if legal.to_call != 0 or not legal.opening_bet or turn.facing_raise:
		return false
	var target: int = profile.bluff_to_bb * turn.big_blind
	# Pure bluffs are exact-sized opening bets and never short/all-in shoves.
	return target > 0 and target < legal.all_in_to and _legal_target(legal, target)


static func _legal_target(legal: Dictionary, target: int) -> bool:
	return legal.can_wager and target >= legal.min_raise_to and target <= legal.max_raise_to


static func _rank_counts(cards: Array[int]) -> Array[int]:
	var counts: Array[int] = []
	counts.resize(15)
	counts.fill(0)
	for card in cards:
		counts[Rank.rank(card)] += 1
	return counts


static func _suit_counts(cards: Array[int]) -> Array[int]:
	var counts: Array[int] = [0, 0, 0, 0]
	for card in cards:
		counts[Rank.suit(card)] += 1
	return counts


## Kickers alone do not turn board trips/quads into a private monster hand.
static func _private_strong_combination(board: Array[int], counts: Array[int], category: int, values: Array[int], score: int) -> bool:
	match category:
		3:
			return counts[values[0]] < 3
		6:
			return counts[values[0]] < 3 or counts[values[1]] < 2
		7:
			return counts[values[0]] < 4
		4, 5, 8:
			return board.size() < 5 or score > Rank.best_of(board)
	return false


## Resolve paired boards and counterfeited pairs using the actual best five cards.
static func _pair_tier(cards: Array[int], board_counts: Array[int], category: int, values: Array[int]) -> Tier:
	var pairs: Array[int] = []
	if category == 1:
		pairs.append(values[0])
	elif category == 2:
		pairs.append_array([values[0], values[1]])
	else:
		return Tier.MISSED
	var first := Rank.rank(cards[0])
	var second := Rank.rank(cards[1])
	var board_high := 14
	while board_counts[board_high] == 0:
		board_high -= 1
	if first == second:
		if not pairs.has(first):
			return Tier.MISSED
		return Tier.OVERPAIR if first > board_high else Tier.LOWER_PAIR
	if pairs.has(first) and pairs.has(second) and board_counts[first] > 0 and board_counts[second] > 0:
		return Tier.TWO_PAIR
	var pair_rank := 0
	var kicker := 0
	for index in range(2):
		var value := Rank.rank(cards[index])
		if board_counts[value] > 0 and pairs.has(value) and value > pair_rank:
			pair_rank = value
			kicker = Rank.rank(cards[1 - index])
	if pair_rank == 0:
		return Tier.MISSED
	if pair_rank != board_high:
		return Tier.LOWER_PAIR
	var best_kicker := 13 if pair_rank == 14 else 14
	return Tier.TOP_PAIR_TOP_KICKER if kicker == best_kicker else Tier.TOP_PAIR


static func _flush_draw(cards: Array[int], combined: Array[int]) -> bool:
	var suits := _suit_counts(combined)
	for card in cards:
		if suits[Rank.suit(card)] == 4:
			return true
	return false


## Four consecutive ranks must have two valid ends and private participation.
## A234 and JQKA have only one end; a four-card straight on the board is shared.
static func _straight_draw(board_counts: Array[int], combined: Array[int]) -> bool:
	var counts := _rank_counts(combined)
	for low in range(2, 11):
		var consecutive := true
		var private_rank := false
		for value in range(low, low + 4):
			consecutive = consecutive and counts[value] > 0
			private_rank = private_rank or (counts[value] > 0 and board_counts[value] == 0)
		if consecutive and private_rank:
			return true
	return false


## Count distinct board ranks in each five-rank straight window, including A2345.
static func _straight_board_count(counts: Array[int]) -> int:
	var most := 0
	for high in range(5, 15):
		var count := 0
		for value in range(high - 4, high + 1):
			var rank_value := 14 if value == 1 else value
			if counts[rank_value] > 0:
				count += 1
		most = maxi(most, count)
	return most


## -1 preserves the baseline. A nonnegative limit also suppresses opening bets.
static func _caution_limit_bb(hand: Dictionary, cards: Array[int], board: Array[int], raised: bool) -> int:
	if board.size() == 3 and not raised:
		return -1
	if hand.tier == Tier.STRONG and hand.category >= 6:
		return -1
	var danger: bool = (hand.board_suits >= 4 and hand.category < 5) or (hand.board_straight >= 4 and hand.category < 4)
	danger = danger or (hand.category == 4 and hand.board_suits >= 3)
	danger = danger or (hand.category == 5 and hand.board_suits >= 4)
	if raised:
		danger = danger or (hand.board_paired and hand.category >= 3 and hand.category <= 5)
		danger = danger or (hand.board_suits >= 3 and hand.category < 5)
		danger = danger or (hand.board_straight >= 3 and hand.category < 4)
	if not danger:
		return -1
	# Use possible unknown cards, never another seat's actual hidden cards.
	if hand.tier == Tier.STRONG and not _can_be_beaten(cards, board, hand.score):
		return -1
	return 2 if hand.tier >= Tier.TWO_PAIR else 1


## Confirm an unbeatable hand only when needed by a shared-board/danger rule.
## Stop at the first possible better hand; do not model opponents or read the deck.
static func _can_be_beaten(cards: Array[int], board: Array[int], score: int) -> bool:
	var category := Rank.category(score)
	var values := Rank.tiebreakers(score)
	if category == 8 and values[0] == 14:
		return false
	var board_ranks := _rank_counts(board)
	if category == 7 and board_ranks[values[0]] == 4:
		if values[1] == (13 if values[0] == 14 else 14):
			return false
	if category == 4 and values[0] == 14 and _suit_counts(board).max() < 3:
		var paired := false
		for count in board_ranks:
			paired = paired or count >= 2
		if not paired:
			return false
	var known := cards.duplicate()
	known.append_array(board)
	var candidate := board.duplicate()
	candidate.append_array([0, 0])
	for first in range(51):
		if known.has(first):
			continue
		candidate[board.size()] = first
		for second in range(first + 1, 52):
			if known.has(second):
				continue
			candidate[board.size() + 1] = second
			if Rank.best_of(candidate) > score:
				return true
	return false
