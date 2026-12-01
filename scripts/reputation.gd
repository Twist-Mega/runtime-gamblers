extends Node

## Scale: 0–100. Ranks unlock higher stakes; wins award rep with a per-game cap.

signal reputation_changed(new_amount: int)
signal rank_unlocked(rank_name: String)

enum Rank {
	TOURIST, ## 0–19
	REGULAR, ## 20–39
	HIGH_ROLLER, ## 40–59
	VIP, ## 60–79
	HOUSE_LEGEND, ## 80–99
	RUNTIME_ROYALTY, ## 100 only
}

const MIN_REP := 0
const MAX_REP := 100
const STARTING_REP := 0

const POKER_WIN_REP := 5
const BLACKJACK_WIN_REP := 2 ## Awarded for each blackjack hand win
const MAX_REP_PER_GAME_SESSION := 20 ## Poker: per sitting. Blackjack: until poker is played.

## Inclusive minimum rep for each rank.
const RANK_MIN_REP := {
	Rank.TOURIST: 0,
	Rank.REGULAR: 20,
	Rank.HIGH_ROLLER: 40,
	Rank.VIP: 60,
	Rank.HOUSE_LEGEND: 80,
	Rank.RUNTIME_ROYALTY: 100,
}

const RANK_NAMES := {
	Rank.TOURIST: "Tourist",
	Rank.REGULAR: "Regular",
	Rank.HIGH_ROLLER: "High Roller",
	Rank.VIP: "VIP",
	Rank.HOUSE_LEGEND: "House Legend",
	Rank.RUNTIME_ROYALTY: "Runtime Royalty",
}

## Table stake amounts mapped to required ranks.
const LOW_STAKE_MAX := 5
const MED_STAKE_MAX := 10

var reputation: int = STARTING_REP

## Rep earned during the current poker sitting.
var _rep_earned_this_game: int = 0
## Which game last awarded or tracked rep ("poker", "blackjack", …).
var _active_game_id: String = ""
## Blackjack rep earned since last poker. Caps at 20 across sittings until poker.
var _blackjack_rep_since_poker: int = 0


func _ready() -> void:
	add_to_group("saveable")


func save_key() -> String:
	return "reputation"


func get_save_data() -> Dictionary:
	return {
		"reputation": reputation,
		"blackjack_rep_since_poker": _blackjack_rep_since_poker,
	}


func load_save_data(data: Dictionary) -> void:
	reputation = clampi(int(data.get("reputation", STARTING_REP)), MIN_REP, MAX_REP)
	if data.has("blackjack_rep_since_poker"):
		_blackjack_rep_since_poker = clampi(
			int(data.get("blackjack_rep_since_poker", 0)), 0, MAX_REP_PER_GAME_SESSION)
	elif bool(data.get("blackjack_needs_poker", false)):
		## Older saves only stored the gate flag.
		_blackjack_rep_since_poker = MAX_REP_PER_GAME_SESSION
	else:
		_blackjack_rep_since_poker = 0
	_rep_earned_this_game = 0
	_active_game_id = ""
	reputation_changed.emit(reputation)


func reset_to_defaults() -> void:
	reputation = STARTING_REP
	_rep_earned_this_game = 0
	_active_game_id = ""
	_blackjack_rep_since_poker = 0
	reputation_changed.emit(reputation)


func get_reputation() -> int:
	return reputation


func get_rank(amount: int = -1) -> Rank:
	var value: int = reputation if amount < 0 else amount
	if value >= RANK_MIN_REP[Rank.RUNTIME_ROYALTY]:
		return Rank.RUNTIME_ROYALTY
	if value >= RANK_MIN_REP[Rank.HOUSE_LEGEND]:
		return Rank.HOUSE_LEGEND
	if value >= RANK_MIN_REP[Rank.VIP]:
		return Rank.VIP
	if value >= RANK_MIN_REP[Rank.HIGH_ROLLER]:
		return Rank.HIGH_ROLLER
	if value >= RANK_MIN_REP[Rank.REGULAR]:
		return Rank.REGULAR
	return Rank.TOURIST


func rank_name(rank: Rank = Rank.TOURIST) -> String:
	return str(RANK_NAMES.get(rank, "Unknown"))


func get_rank_name(amount: int = -1) -> String:
	return rank_name(get_rank(amount))


func has_rank(rank: Rank) -> bool:
	return reputation >= int(RANK_MIN_REP[rank])


## Maps a table's chip stake to the reputation rank required to sit.
func rank_for_stake(stake_amount: int) -> Rank:
	if stake_amount <= LOW_STAKE_MAX:
		return Rank.TOURIST
	if stake_amount <= MED_STAKE_MAX:
		return Rank.REGULAR
	return Rank.HIGH_ROLLER


func can_play_stake(stake_amount: int) -> bool:
	return has_rank(rank_for_stake(stake_amount))


func unlock_rep_for_stake(stake_amount: int) -> int:
	return int(RANK_MIN_REP[rank_for_stake(stake_amount)])


## Call when the player sits down / starts a different game so the sitting cap can reset.
## Passing the same game_id again does nothing; switching games clears the sitting counter.
func begin_game(game_id: String) -> void:
	if game_id.is_empty():
		return
	if game_id == _active_game_id:
		return
	_active_game_id = game_id
	_rep_earned_this_game = 0


## A successful poker buy-in starts a new sitting, even after another poker sitting.
## Buying in alone does not unlock blackjack rep; a hand must finish first.
func begin_poker_sitting() -> void:
	_active_game_id = "poker"
	_rep_earned_this_game = 0


func needs_poker_for_blackjack_rep() -> bool:
	return _blackjack_rep_since_poker >= MAX_REP_PER_GAME_SESSION


## How much blackjack rep can still be earned before poker is required.
func remaining_blackjack_rep_before_poker() -> int:
	return maxi(MAX_REP_PER_GAME_SESSION - _blackjack_rep_since_poker, 0)


## Call when a poker hand/game finishes (win or lose) so blackjack rep can unlock again.
func on_poker_played() -> void:
	_blackjack_rep_since_poker = 0
	begin_game("poker")


## Poker: +5 rep per win (until the sitting cap).
func on_poker_win() -> int:
	on_poker_played()
	return _try_add_rep(POKER_WIN_REP)


## Blackjack: +2 rep per hand win, up to 20 total since last poker.
## Leaving and returning does not reset the cap — poker must be played first.
func on_blackjack_win() -> int:
	var room_in_bj_cap: int = remaining_blackjack_rep_before_poker()
	if room_in_bj_cap <= 0:
		return 0
	_active_game_id = "blackjack"
	var granted: int = _grant_rep(BLACKJACK_WIN_REP, room_in_bj_cap)
	_blackjack_rep_since_poker += granted
	return granted


## How much rep can still be earned this poker sitting before the cap.
func remaining_rep_this_game() -> int:
	return maxi(MAX_REP_PER_GAME_SESSION - _rep_earned_this_game, 0)


## Quest/misc awards. Ignores the per-game sitting cap; still clamps to max rep.
func add_reputation(amount: int) -> int:
	return _grant_rep(amount, amount)


func _try_add_rep(amount: int) -> int:
	return _grant_rep(amount, remaining_rep_this_game())


func _grant_rep(amount: int, room_in_cap: int) -> int:
	if amount <= 0 or room_in_cap <= 0:
		return 0
	var room_to_max: int = MAX_REP - reputation
	if room_to_max <= 0:
		return 0
	var granted: int = mini(amount, mini(room_in_cap, room_to_max))
	if granted <= 0:
		return 0

	var before: int = reputation
	reputation += granted
	_rep_earned_this_game += granted
	reputation_changed.emit(reputation)
	_emit_new_ranks(before, reputation)
	return granted


func _emit_new_ranks(before: int, after: int) -> void:
	var previous_rank: Rank = get_rank(before)
	var new_rank: Rank = get_rank(after)
	if new_rank <= previous_rank:
		return
	for rank in [Rank.REGULAR, Rank.HIGH_ROLLER, Rank.VIP, Rank.HOUSE_LEGEND, Rank.RUNTIME_ROYALTY]:
		var threshold: int = int(RANK_MIN_REP[rank])
		if before < threshold and after >= threshold:
			rank_unlocked.emit(rank_name(rank))
