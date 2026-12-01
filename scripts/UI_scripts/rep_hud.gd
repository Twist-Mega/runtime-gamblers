extends Control
## Top-right reputation progress bar while exploring.

@onready var _bar: TextureProgressBar = %Bar
@onready var _label: Label = %RepLabel
@onready var _rank_label: Label = %RankLabel


func _ready() -> void:
	## Keep receiving state changes while the tree is paused (menu / table).
	process_mode = Node.PROCESS_MODE_ALWAYS
	_bar.min_value = Reputation.MIN_REP
	_bar.max_value = Reputation.MAX_REP
	Reputation.reputation_changed.connect(_update_reputation)
	GameState.state_changed.connect(_on_state_changed)
	_update_reputation(Reputation.get_reputation())
	_on_state_changed(GameState.state)


func _update_reputation(amount: int = -1) -> void:
	if amount < 0:
		amount = Reputation.get_reputation()
	_bar.value = amount
	_label.text = "Rep: %d/%d" % [amount, Reputation.MAX_REP]
	_rank_label.text = Reputation.get_rank_name(amount)


func _on_state_changed(new_state: int) -> void:
	visible = new_state == GameState.State.EXPLORING
