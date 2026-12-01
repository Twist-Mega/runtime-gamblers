extends RefCounted
## Shared strategy settings. Unrecognized styles use the tested Standard policy.

enum Style { STANDARD, TIGHT_PASSIVE, TIGHT_AGGRESSIVE, LOOSE_PASSIVE, LOOSE_AGGRESSIVE }

# Live table visits draw uniformly from these four types. Standard remains only
# an internal policy default/reference and is never part of the random roster.
const PLAYER_TYPES := [Style.TIGHT_PASSIVE, Style.TIGHT_AGGRESSIVE, Style.LOOSE_PASSIVE, Style.LOOSE_AGGRESSIVE]

# Preflop arrays follow Preflop.Tier; postflop arrays follow Postflop.Tier.
# Call limits are BB, with -1 meaning unlimited. Postflop costs are additional
# chips; preflop limits compare the full wager to match, as in the original policy.
const STANDARD := {
	"name": "Standard",
	"preflop_min_tier": 0,
	"preflop_call_bb": [0, 1, 1, 2, 4, -1],
	"preflop_raise_to_bb": [0, 0, 0, 0, 2, 2],
	"postflop_open_to_bb": [0, 0, 1, 2, 1, 2, 3],
	"postflop_first_call_bb": [0, 1, -1, -1, -1, -1, -1],
	"postflop_raise_call_bb": [0, 0, 1, 2, 2, 3, -1],
	"postflop_raise_to_bb": [0, 0, 0, 2, 0, 0, 3],
	"postflop_raise_min_category": 0,
	"draw_call_bb": [2, 1, 0],
}

const TIGHT_PASSIVE := {
	"name": "Tight-passive",
	"preflop_min_tier": 3, # Playable or better; weaker hands can still check free.
	"preflop_call_bb": [0, 0, 0, 2, 3, -1],
	"preflop_raise_to_bb": [0, 0, 0, 0, 0, 2], # Only Premium raises.
	"postflop_open_to_bb": [0, 0, 0, 0, 0, 2, 3], # Two pair or better bets.
	"postflop_first_call_bb": [0, 1, 1, 2, 2, 3, -1],
	"postflop_raise_call_bb": [0, 0, 1, 2, 2, 3, -1],
	"postflop_raise_to_bb": [0, 0, 0, 0, 0, 0, 3],
	"postflop_raise_min_category": 6, # Full house or better.
	"draw_call_bb": [1, 1, 0],
}


const TIGHT_AGGRESSIVE := {
	"name": "Tight-aggressive",
	"preflop_min_tier": 3,
	"preflop_call_bb": [0, 0, 0, 2, 3, -1],
	"preflop_raise_to_bb": [0, 0, 0, 0, 2, 2],
	"postflop_open_to_bb": [0, 0, 1, 2, 2, 3, 3],
	"postflop_first_call_bb": [0, 1, 1, 3, 3, 4, -1],
	"postflop_raise_call_bb": [0, 0, 1, 2, 2, 3, -1],
	"postflop_raise_to_bb": [0, 0, 0, 2, 2, 3, 3],
	"postflop_raise_min_category": 0,
	"draw_call_bb": [2, 1, 0],
	"draw_open_to_bb": [2, 2, 0], # Semi-bluffs only; no missed-hand betting.
	"raise_to_minimum": true,
	"reraise_min_tier": 6, # Three of a kind or better, on safe boards.
	"max_raises_before_reraise": 1, # Decline further escalation after a re-raise.
}


const LOOSE_PASSIVE := {
	"name": "Loose-passive",
	"preflop_min_tier": 1, # Weak+ or better; every suited hand may enter.
	"preflop_call_bb": [0, 2, 3, 3, 4, -1],
	"preflop_raise_to_bb": [0, 0, 0, 0, 0, 0],
	"postflop_open_to_bb": [0, 0, 0, 0, 0, 0, 1], # Small monster-hand bets only.
	"postflop_first_call_bb": [0, -1, -1, -1, -1, -1, -1],
	"postflop_raise_call_bb": [0, -1, -1, -1, -1, -1, -1],
	"postflop_raise_to_bb": [0, 0, 0, 0, 0, 0, 0], # Never raises, even with a monster.
	"postflop_raise_min_category": 0,
	"draw_call_bb": [2, 1, 0],
}


const LOOSE_AGGRESSIVE := {
	"name": "Loose-aggressive",
	"preflop_min_tier": 1,
	"preflop_call_bb": [0, 2, 3, 3, 4, -1],
	"preflop_raise_to_bb": [0, 0, 0, 2, 2, 2],
	"postflop_open_to_bb": [0, 1, 1, 2, 2, 3, 3],
	"postflop_first_call_bb": [0, 1, 2, 3, 3, 4, -1],
	"postflop_raise_call_bb": [0, 0, 1, 2, 2, 3, -1],
	"postflop_raise_to_bb": [0, 0, 2, 2, 2, 3, 3],
	"postflop_raise_min_category": 0,
	"draw_call_bb": [2, 1, 0],
	"draw_open_to_bb": [2, 2, 0],
	"raise_to_minimum": true,
	"reraise_min_tier": 6,
	"max_raises_before_reraise": 1,
	"bluff_chance": 0.4,
	"bluff_to_bb": 2,
	"bluff_board_sizes": [3, 4], # Flop and turn, never river.
}


static func settings(style: int = Style.STANDARD) -> Dictionary:
	match style:
		Style.TIGHT_PASSIVE:
			return TIGHT_PASSIVE
		Style.TIGHT_AGGRESSIVE:
			return TIGHT_AGGRESSIVE
		Style.LOOSE_PASSIVE:
			return LOOSE_PASSIVE
		Style.LOOSE_AGGRESSIVE:
			return LOOSE_AGGRESSIVE
	return STANDARD
