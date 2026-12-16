extends Control
## Standalone development display. Rules and money flow stay in the controller.

signal session_closed(summary: Dictionary)

const Session = preload("res://scripts/blackjack/blackjack_session_controller.gd")
const Rules = preload("res://scripts/blackjack/blackjack_engine.gd")
const FakeWallet = preload("res://tests/blackjack/fake_wallet.gd")
const WalletPort = preload("res://scripts/blackjack/blackjack_wallet_port.gd")
const TABLE_ID = "development"
const DEBUG_VIEW_SIZE = Vector2i(1280, 720)

const CardArt = preload("res://scripts/blackjack/card_view.gd")
const USE_CARD_ART := true  # set to false to restore the text cards
const CARD_SCALE_AI := 2    # 48x64 on screen
const CARD_SCALE_MAIN := 4  # 96x128 for you and the dealer

const DEAL_MODES = ["Shuffled", "Player blackjack", "Hit to bust", "Push (stand)", "Dealer bust (stand)"]
const WIN_OUTCOME = ["win", "blackjack"]
const CARD_PLACE_SFX: Array[AudioStream] = [preload("res://assets/audio/sfx/place_card_0.ogg"),]
const SHUFFLE_SFX: AudioStream = preload("res://assets/audio/sfx/deck_shuffle.ogg")
const CHIP_SFX: Array[AudioStream] = [
	preload("res://assets/audio/sfx/chip_place.ogg"),]
const COLLECT_SFX: AudioStream = preload("res://assets/audio/sfx/chips_collect.ogg")

@onready var card_deal_sfx: AudioStreamPlayer = $CardSFX
#@onready var hit_sfx: AudioStreamPlayer = $HitSFX
@onready var stand_sfx: AudioStreamPlayer = $StandSFX
@onready var shuffle_sfx: AudioStreamPlayer = $ShuffleSFX
@onready var win_sfx: AudioStreamPlayer = $WinSFX
@onready var blackjack_sfx: AudioStreamPlayer = $BlackjackSFX
@onready var lose_sfx: AudioStreamPlayer = $LoseSFX
@onready var bust_sfx: AudioStreamPlayer = $BustSFX
@onready var chip_sfx: AudioStreamPlayer = $ChipSFX
@onready var collect_sfx: AudioStreamPlayer = $CollectSFX
@onready var flip_sfx: AudioStreamPlayer = $FlipSFX

@export_range(0, 1000000, 1) var starting_balance: int = 1000
@export var manage_window_scaling: bool = false
@export var return_summary_to_host: bool = false
@export_range(1, 100, 1) var max_hands: int = 5
@export_range(0.0, 1.0, 0.05) var deal_delay: float = 0.35
@export_range(0.0, 5.0, 0.05) var ai_first_move_delay: float = 1.0
@export_range(0.0, 5.0, 0.05) var ai_next_move_delay: float = 0.75
@export_range(0.0, 1.0, 0.01) var fast_forward_delay: float = 0.07
@export var ai_seats: Array[String] = ["left_2", "left_1", "right_1", "right_2"]

var _session: Session
var _wallet: WalletPort
var _provided_wallet: WalletPort
var _table_id: String = TABLE_ID
var _stake_amount: int = 5
var _state: Dictionary = {}
var _busy: bool = false
var _displayed_cards: Dictionary = {"player": [], "dealer": []}
var _buttons: Dictionary = {}
var _card_rows: Dictionary = {}
var _total_labels: Dictionary = {}
var _seat_panels: Dictionary = {}
var _seat_styles: Dictionary = {}
var _seat_titles: Dictionary = {}
var _highlighted_seat: String = ""
var _balance_label: Label
var _progress_label: Label
var _stake_label: Label
var _status_label: Label
var _result_label: Label
var _summary_label: Label
var _log: RichTextLabel
var _mode: OptionButton
var _reset_button: Button
var _fail_button: Button
var _fast_forward: bool = false
var _ai_moves_seen: Dictionary = {}
var _saved_window_scaling: Dictionary = {}
var _use_item_button: Button
var _item_panel: PanelContainer
var _item_list: VBoxContainer
var _item_status_label: Label
var _item_panel_open: bool = false


func _ready() -> void:
	_configure_debug_window()
	_build_ui()
	if _provided_wallet != null:
		_wallet = _provided_wallet
		_start_session()
	else:
		_reset_test_session()


## Supply a wallet before adding the display to the scene tree.
func configure_wallet(wallet: WalletPort) -> bool:
	if wallet == null or is_inside_tree():
		return false
	_provided_wallet = wallet
	return true


## Fix the table and wager before starting its session.
func configure_table(table_id: String, stake_amount: int) -> bool:
	if is_inside_tree() or table_id.is_empty() or stake_amount <= 0 or stake_amount > Rules.MAX_WAGER:
		return false
	_table_id = table_id
	_stake_amount = stake_amount
	return true


func _configure_debug_window() -> void:
	# F6 should fit the debug UI without changing the pixel-art world's settings.
	# Embedded views only change scaling when their host explicitly opts in.
	if not manage_window_scaling and get_parent() != get_tree().root:
		return
	var window := get_window()
	_saved_window_scaling = {
		"content_scale_size": window.content_scale_size,
		"content_scale_mode": window.content_scale_mode,
		"content_scale_stretch": window.content_scale_stretch,
	}
	window.content_scale_size = DEBUG_VIEW_SIZE
	window.content_scale_mode = Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
	window.content_scale_stretch = Window.CONTENT_SCALE_STRETCH_FRACTIONAL


func _exit_tree() -> void:
	if _saved_window_scaling.is_empty():
		return
	var window := get_window()
	for property in _saved_window_scaling:
		window.set(property, _saved_window_scaling[property])
	_saved_window_scaling.clear()


func _build_ui() -> void:
	theme = Theme.new()
	theme.default_font_size = 16
	theme.set_color("font_color", "Label", Color("e6edf5"))
	var background := ColorRect.new()
	background.color = Color("101b29")
	background.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(background)
	background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var margin := MarginContainer.new()
	add_child(margin)
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side in ["left", "top", "right", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 16)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	margin.add_child(scroll)
	var content := VBoxContainer.new()
	content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	content.add_theme_constant_override("separation", 10)
	scroll.add_child(content)
	_label("Blackjack development table", content, 24)
	var stats := HFlowContainer.new()
	stats.add_theme_constant_override("h_separation", 30)
	content.add_child(stats)
	_balance_label = _label("", stats)
	_progress_label = _label("", stats)
	_stake_label = _label("", stats)
	_status_label = _label("", content)
	_status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_result_label = _label("", content)
	_result_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_summary_label = _label("", content)
	_summary_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var actions := HFlowContainer.new()
	content.add_child(actions)
	for entry in [
		["start_next_hand", "Start Hand"], ["hit", "Hit"], ["stand", "Stand"],
		["leave_table", "Leave Table"], ["acknowledge_result", "Close Session"],
		["open_blackjack", "New Session"], ["retry_pending_transaction", "Retry Return"],
	]:
		var button := _button(entry[1], actions, _request.bind(entry[0]))
		button.name = entry[0]
		_buttons[entry[0]] = button
	_use_item_button = _button("Use Item", actions, _open_item_panel)
	_use_item_button.name = "use_item"
	_item_status_label = _label("", content)
	_item_status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_build_item_panel()
	_buttons.acknowledge_result.visible = false
	_buttons.open_blackjack.visible = _provided_wallet == null
	_build_seat("dealer", "Dealer", content)
	var table := HBoxContainer.new()
	content.add_child(table)
	var left := VBoxContainer.new()
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	table.add_child(left)
	_build_seat("left_2", "AI - left outer", left)
	_build_seat("left_1", "AI - left inner", left)
	var center := VBoxContainer.new()
	center.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	center.size_flags_stretch_ratio = 1.4
	table.add_child(center)
	_build_seat("player", "You", center)
	var right := VBoxContainer.new()
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	table.add_child(right)
	_build_seat("right_1", "AI - right inner", right)
	_build_seat("right_2", "AI - right outer", right)
	_label("Testing tools", content, 18).visible = _provided_wallet == null
	var tools := HFlowContainer.new()
	tools.visible = _provided_wallet == null
	content.add_child(tools)
	_label("Next deal:", tools)
	_mode = OptionButton.new()
	_mode.name = "DealMode"
	for mode in DEAL_MODES:
		_mode.add_item(mode)
	tools.add_child(_mode)
	_fail_button = _button("Fail next return once", tools, _fail_next_return)
	_reset_button = _button("Reset test money", tools, _reset_test_session)
	_label("Move and money log", content, 18)
	_log = RichTextLabel.new()
	_log.name = "EventLog"
	_log.custom_minimum_size = Vector2(0, 140)
	_log.scroll_following = true
	_log.bbcode_enabled = false
	content.add_child(_log)


func _label(text: String, parent: Node, font_size: int = 16) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", font_size)
	parent.add_child(label)
	return label


func _button(text: String, parent: Node, callback: Callable) -> Button:
	var button := Button.new()
	button.text = text
	button.pressed.connect(callback)
	parent.add_child(button)
	return button


func _build_item_panel() -> void:
	_item_panel = PanelContainer.new()
	_item_panel.visible = false
	_item_panel.z_index = 20
	_item_panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_item_panel.custom_minimum_size = Vector2(360, 220)
	var style := StyleBoxFlat.new()
	style.bg_color = Color("162536")
	style.set_corner_radius_all(8)
	style.content_margin_left = 16
	style.content_margin_right = 16
	style.content_margin_top = 12
	style.content_margin_bottom = 12
	_item_panel.add_theme_stylebox_override("panel", style)
	add_child(_item_panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 8)
	_item_panel.add_child(box)
	_label("Your items", box, 20)
	_item_list = VBoxContainer.new()
	_item_list.add_theme_constant_override("separation", 6)
	box.add_child(_item_list)
	var empty := _label("No usable items right now.", _item_list)
	empty.name = "EmptyHint"
	var row := HFlowContainer.new()
	box.add_child(row)
	_button("Clear selection", row, _clear_armed_item)
	_button("Close", row, _close_item_panel)


func _open_item_panel() -> void:
	if _busy or _item_panel_open:
		return
	if not _can_use_items_now():
		return
	_item_panel_open = true
	_refresh_item_panel()
	_item_panel.visible = true
	_sync_controls()


func _close_item_panel() -> void:
	_item_panel_open = false
	if is_instance_valid(_item_panel):
		_item_panel.visible = false
	_sync_controls()


func _refresh_item_panel() -> void:
	for child in _item_list.get_children():
		_item_list.remove_child(child)
		child.queue_free()
	var usable := _usable_item_ids()
	if usable.is_empty():
		_label("No usable items right now.", _item_list)
		return
	for item_id in usable:
		var item: ItemData = ItemRegistry.get_item(item_id)
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		var icon: Texture2D = item.icon if item != null else null
		if icon == null and item_id == "double_or_nothing":
			icon = load("res://assets/items/item_double_or_nothing.png") as Texture2D
		if icon != null:
			var icon_rect := TextureRect.new()
			icon_rect.texture = icon
			icon_rect.custom_minimum_size = Vector2(32, 32)
			icon_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			icon_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			row.add_child(icon_rect)
		var button := Button.new()
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		button.text = "%s x%d" % [item.display_name, Inventory.get_count(item_id)]
		button.pressed.connect(_select_item.bind(item_id))
		row.add_child(button)
		_item_list.add_child(row)


## Items shown in the Use Item picker (pre-hand only; DON also needs a prior win).
func _usable_item_ids() -> Array[String]:
	var ids: Array[String] = []
	if not _can_use_items_now():
		return ids
	if Inventory.has_item("stake_coupon"):
		ids.append("stake_coupon")
	if _can_use_double_or_nothing():
		ids.append("double_or_nothing")
	return ids


func _can_use_items_now() -> bool:
	return not _busy and str(_state.get("phase", "")) in ["READY", "BETWEEN_HANDS"]


func _can_use_double_or_nothing() -> bool:
	if str(_state.get("phase", "")) != "BETWEEN_HANDS":
		return false
	if not Inventory.has_item("double_or_nothing"):
		return false
	var results: Array = _state.get("results", [])
	if results.is_empty():
		return false
	var last: Dictionary = results[-1]
	if str(last.get("outcome", "")) not in ["win", "blackjack"]:
		return false
	var cost: int = Double_or_Nothing.doubled_stake(int(last.get("wager", 0)))
	return cost > 0 and int(_state.get("balance", 0)) >= cost


func _select_item(item_id: String) -> void:
	if _busy:
		return
	_busy = true
	_sync_controls()
	var response: Dictionary = _session.arm_item(item_id)
	_state = response.state
	if response.accepted:
		_log_line("Armed item: %s." % item_id)
		_close_item_panel()
	else:
		_status_label.text = response.error.message
		_log_line("Item rejected: " + response.error.message)
		_refresh_item_panel()
	_refresh_view()
	_busy = false
	_sync_controls()


func _clear_armed_item() -> void:
	if _busy:
		return
	_busy = true
	_sync_controls()
	var response: Dictionary = _session.arm_item("")
	_state = response.state
	_log_line("Cleared armed item.")
	_refresh_view()
	_close_item_panel()
	_busy = false
	_sync_controls()


func _build_seat(seat_id: String, title: String, parent: Node) -> void:
	var panel := PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = Color("1d3044")
	style.content_margin_left = 12
	style.content_margin_right = 12
	style.content_margin_top = 6 if seat_id in Rules.AI_SEATS else 8
	style.content_margin_bottom = 6 if seat_id in Rules.AI_SEATS else 8
	var active_style: StyleBoxFlat = style.duplicate()
	active_style.bg_color = Color("30485b")
	active_style.border_color = Color("f2c66d")
	active_style.set_border_width_all(2)
	_seat_panels[seat_id] = panel
	_seat_styles[seat_id] = {"normal": style, "active": active_style}
	panel.add_theme_stylebox_override("panel", style)
	parent.add_child(panel)
	var column := VBoxContainer.new()
	panel.add_child(column)
	# Stack and wrap headings so longer totals cannot widen the whole table.
	var heading := VBoxContainer.new()
	column.add_child(heading)
	var label := _label(title, heading, 18)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_seat_titles[seat_id] = label
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_total_labels[seat_id] = _label("No cards", heading)
	_total_labels[seat_id].autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var cards := HFlowContainer.new()
	var card_scale := CARD_SCALE_AI if seat_id in Rules.AI_SEATS else CARD_SCALE_MAIN
	if USE_CARD_ART:
		cards.custom_minimum_size = Vector2(24, 32) * card_scale
	else:
		cards.custom_minimum_size.x = 64 if seat_id in Rules.AI_SEATS else 82
		cards.custom_minimum_size.y = 72 if seat_id in Rules.AI_SEATS else 88
	cards.add_theme_constant_override("h_separation", 8)
	column.add_child(cards)
	_card_rows[seat_id] = cards
	_displayed_cards[seat_id] = []


func _reset_test_session() -> void:
	if _busy or _provided_wallet != null:
		return
	_wallet = FakeWallet.new(starting_balance)
	_start_session()


func _start_session() -> void:
	_mode.select(0)
	var stakes := [{"option_id": "starter", "label": "Starter", "amount": _stake_amount}]
	_session = Session.new(_wallet, {_table_id: {"max_hands": max_hands, "stake_options": stakes,
		"ai_seats": ai_seats}})
	_state = _session.get_public_state()
	_reset_cards()
	_result_label.text = ""
	_summary_label.text = ""
	_log.clear()
	_request("open_blackjack")


func _fail_next_return() -> void:
	if _busy or _provided_wallet != null:
		return
	(_wallet as FakeWallet).fail_next_credits = 1
	_log_line("Testing: the next wallet return will fail once. Use Retry Return afterwards.")


func _request(action: String) -> void:
	if _busy:
		return
	_close_item_panel()
	_busy = true
	_sync_controls()
	var response: Dictionary
	match action:
		"open_blackjack":
			response = _session.open_blackjack(_table_id)
		"start_next_hand":
			response = _session.start_next_hand(_scenario_deck())
		_:
			response = _session.call(action)
	while true:
		await _play_events(response.events)
		_state = response.state
		_refresh_view()
		if return_summary_to_host and response.accepted and _state.phase == "COMPLETE" and _state.summary.reason in ["player_left", "cancelled"]:
			response = _session.acknowledge_result()
			continue
		if response.accepted and _state.phase == "SELECTING_STAKE":
			# Keep stake validation in the session, without a selection step in the UI.
			response = _session.select_stake("starter")
			continue
		if not response.accepted or "advance_table" not in _state.legal_actions:
			break
		# Timers belong to playback, not the engine or wallet/controller.
		response = _session.advance_table()
	if not response.accepted:
		_status_label.text = response.error.message
		_log_line("Request rejected: " + response.error.message)
	_busy = false
	_sync_controls()
	if response.accepted and _state.phase == "CLOSED":
		session_closed.emit(_state.summary)


func _play_events(events: Array) -> void:
	for event in events:
		# Let each AI think before its action appears. A Hit's card is shown
		# immediately afterwards; its next decision has its own separate wait.
		var action_delay := _ai_action_delay(event)
		if action_delay > 0:
			await get_tree().create_timer(action_delay).timeout
		match event.type:
			"session_opened":
				_reset_cards()
				_result_label.text = ""
				_result_label.visible = false
				_summary_label.text = ""
				_log_line("Table opened.")
			"stake_selected":
				_log_line("Stake selected: %d per hand." % event.stake.amount)
			"hand_started":
				_progress_label.text = "Hand %d / %d | Completed: %d" % [event.hand_number, _state.max_hands, _state.hands_played]
				chip_sfx.stream = CHIP_SFX[0]
				chip_sfx.pitch_scale = randf_range(0.96, 1.04)
				chip_sfx.play()
				await get_tree().create_timer(0.2).timeout
				if str(event.get("used_item", "")) != "":
					_log_line("Used item: %s (buy-in %d, wager %d)." % [
						event.used_item, event.get("buy_in_cost", event.wager), event.wager])
			"item_armed":
				if str(event.get("item_id", "")).is_empty():
					_log_line("Item selection cleared.")
				else:
					_log_line("Item ready for next hand: %s." % event.item_id)
			"round_started":
				_reset_cards()
				_fast_forward = false
				_ai_moves_seen.clear()
				_result_label.text = ""
				for label in _total_labels.values():
					label.text = "Dealing..."
				_draw_cards()
				shuffle_sfx.stream = SHUFFLE_SFX
				shuffle_sfx.play()
				await get_tree().create_timer(0.5).timeout
				_draw_cards()
			"phase_changed":
				_set_active_seat(event.active_seat_id if event.phase in ["PLAYER_TURN", "AI_TURN", "DEALER_TURN"] else "")
				_status_label.text = "Dealing..." if event.phase == "DEALING" else "Turn: " + str(event.active_seat_id)
			"card_dealt":
				_displayed_cards[event.seat_id].append(event.card.duplicate(true))
				_total_labels[event.seat_id].text = "Dealing..."
				_draw_cards()
				card_deal_sfx.stream = CARD_PLACE_SFX[0]
				card_deal_sfx.pitch_scale = randf_range(0.94, 1.06)
				card_deal_sfx.volume_db = randf_range(-2.0, 0.0)
				card_deal_sfx.play()
				_log_line("%s receives %s." % [event.seat_id.capitalize(), _card_text(event.card)])
			"dealer_card_revealed":
				_displayed_cards[event.seat_id][event.card_index] = event.card.duplicate(true)
				_total_labels[event.seat_id].text = "Revealed; resolving..."
				_draw_cards()
				flip_sfx.play()
				_log_line("Dealer reveals %s." % _card_text(event.card))
			"action_taken":
				if event.seat_id in Rules.AI_SEATS:
					_ai_moves_seen[event.seat_id] = true
				elif event.seat_id == "player":
					if event.action == "stand":
						stand_sfx.play()
				_log_line("%s: %s%s." % [event.seat_id.capitalize(), event.action,
					" (automatic)" if event.automatic else ""])
			"seat_settled":
				_total_labels[event.seat_id].text = "%s | Total: %d" % [event.result.outcome.to_upper(), event.result.player_total]
				if event.seat_id == "player":
					_fast_forward = true
					_result_label.text = "You: " + event.result.outcome.to_upper()
					_result_label.visible = true
			"wallet_transaction":
				_balance_label.text = "Balance: %d" % event.balance
				_log_line("Money %s | balance %d." % [_signed(event.delta), event.balance])
				if event.delta > 0 and event.type == "wallet_transaction":
					collect_sfx.stream = COLLECT_SFX
					collect_sfx.pitch_scale = randf_range(0.96, 1.04)
					collect_sfx.play()
					await get_tree().create_timer(0.35).timeout
			"hand_settled":
				_show_hand_result(event.result)
				_log_line(_result_label.text)
				_apply_reputation(event.result)
				if event.result.reason == "player_blackjack":
					blackjack_sfx.play()
				elif event.result.outcome in WIN_OUTCOME:
					win_sfx.play()
				elif event.result.outcome == "loss":
						if event.result.reason == "player_bust":
							bust_sfx.play()
						else:
							lose_sfx.play()
			"wallet_transaction_pending":
				_log_line("Wallet return pending. Retry Return is available after playback.")
			"session_finished":
				_log_line("Session finished: " + _finish_reason(event.summary.reason))
			"session_closed":
				_log_line("Session closed. New Session keeps this balance; Reset test money starts over.")
		var delay := _event_delay(event)
		if delay > 0:
			await get_tree().create_timer(delay).timeout


func _reset_cards() -> void:
	_set_active_seat("")
	for seat_id in _card_rows:
		_displayed_cards[seat_id] = []


func _set_active_seat(seat_id: String) -> void:
	_highlighted_seat = seat_id
	for id in _seat_panels:
		var active: bool = id == seat_id
		var panel: PanelContainer = _seat_panels[id]
		panel.add_theme_stylebox_override("panel", _seat_styles[id].active if active else _seat_styles[id].normal)
		var title: Label = _seat_titles[id]
		title.add_theme_color_override("font_color", Color("f2c66d") if active else Color("e6edf5"))


func _event_delay(event: Dictionary) -> float:
	if event.type == "card_dealt" and event.get("seat_id", "") in Rules.AI_SEATS and event.get("card_index", 0) >= 2:
		return 0.0
	var timed: bool = event.type in ["card_dealt", "dealer_card_revealed"]
	if event.type == "action_taken" and event.seat_id == "dealer" and event.action == "stand":
		timed = true
	if not timed:
		return 0.0
	return minf(deal_delay, fast_forward_delay) if _fast_forward else deal_delay


func _ai_action_delay(event: Dictionary) -> float:
	if event.type != "action_taken" or event.seat_id not in Rules.AI_SEATS:
		return 0.0
	var delay := ai_next_move_delay if _ai_moves_seen.has(event.seat_id) else ai_first_move_delay
	return minf(delay, fast_forward_delay) if _fast_forward else delay


func _refresh_view() -> void:
	var active_seat: String = ""
	if _state.phase == "PLAYING" and _state.hand != null and _state.hand.phase in ["PLAYER_TURN", "AI_TURN", "DEALER_TURN"]:
		active_seat = _state.hand.active_seat_id
	_set_active_seat(active_seat)
	_balance_label.text = "Balance: %d" % _state.balance
	_progress_label.text = "Hand %d / %d | Completed: %d" % [_state.hand_number, _state.max_hands, _state.hands_played]
	_stake_label.text = "Stake: %d" % _stake_amount
	var prompts := {
		"SELECTING_STAKE": "Insufficient funds for the stake. Leave the table or reset the test money.",
		"READY": "Start the first hand when ready.",
		"PLAYING": "Your turn: Hit or Stand.",
		"BETWEEN_HANDS": "Hand settled. Play the next hand or leave the table.",
		"PAYOUT_PENDING": "The hand is finished. Retry Return to finish its wallet transfer.",
		"REFUND_PENDING": "Hand setup failed. Retry Return to restore its stake.",
		"COMPLETE": "Session finished. Review the summary, then Close Session.",
		"CLOSED": "Session closed. Open a New Session or reset the test money.",
	}
	_status_label.text = prompts.get(_state.phase, "")
	if _state.phase == "PLAYING" and "advance_table" in _state.legal_actions:
		_status_label.text = "Table finishing quickly..." if _fast_forward else "Other seats are playing..."
	_update_item_status()
	if _state.hand != null:
		for seat in _state.hand.seats:
			var hand: Dictionary = seat.hands[0]
			_displayed_cards[seat.seat_id] = hand.cards.duplicate(true)
			if not seat.occupied:
				_total_labels[seat.seat_id].text = "Empty chair"
			elif hand.cards.is_empty():
				_total_labels[seat.seat_id].text = "No cards"
			else:
				_total_labels[seat.seat_id].text = "Visible: %d | hidden card" % hand.visible_total if hand.total == null else "Total: %d%s | %s" % [hand.total, " (soft)" if hand.is_soft else "", seat.status]
	_draw_cards()
	if _state.phase == "PAYOUT_PENDING":
		var pending_result: Dictionary = _state.pending_transaction.result
		_result_label.text = "Hand %d: %s | Return pending: %d" % [pending_result.hand_number,
			pending_result.outcome.to_upper(), pending_result.returned_amount]
	elif not _state.results.is_empty() and _state.results[-1].hand_number == _state.hand_number:
		_show_hand_result(_state.results[-1])
	else:
		_result_label.text = ""
	_result_label.visible = not _result_label.text.is_empty()
	if _state.summary != null:
		var summary: Dictionary = _state.summary
		_summary_label.text = "Session: %s | Hands: %d | Start: %d | End: %d | Net: %s" % [
			_finish_reason(summary.reason), summary.hands_played, summary.starting_balance,
			summary.ending_balance, _signed(summary.net_change)]
	_summary_label.visible = _state.summary != null


func _sync_controls() -> void:
	var legal: Array = _state.get("legal_actions", [])
	for action in _buttons:
		_buttons[action].disabled = _busy or _item_panel_open or action not in legal
	_buttons.acknowledge_result.visible = not _busy and "acknowledge_result" in legal
	_buttons.start_next_hand.text = "Start Hand" if _state.get("hand_number", 0) == 0 else "Next Hand"
	_mode.disabled = _provided_wallet != null or _busy or _item_panel_open or _state.get("phase") not in ["SELECTING_STAKE", "READY", "BETWEEN_HANDS", "CLOSED"]
	_reset_button.disabled = _provided_wallet != null or _busy or _item_panel_open
	_fail_button.disabled = _provided_wallet != null or _busy or _item_panel_open or _state.get("phase") not in ["READY", "PLAYING", "BETWEEN_HANDS"]
	if is_instance_valid(_use_item_button):
		_use_item_button.disabled = _busy or _item_panel_open or not _can_use_items_now() or _usable_item_ids().is_empty()


func _update_item_status() -> void:
	if not is_instance_valid(_item_status_label):
		return
	var armed: String = str(_state.get("armed_item_id", ""))
	if armed.is_empty():
		_item_status_label.text = ""
		return
	var item: ItemData = ItemRegistry.get_item(armed)
	var name := item.display_name if item != null else armed
	match armed:
		"stake_coupon":
			_item_status_label.text = "Item ready: %s (next buy-in halved)." % name
		"double_or_nothing":
			_item_status_label.text = "Item ready: %s (next hand at double stakes)." % name
		_:
			_item_status_label.text = "Item ready: %s." % name


func _draw_cards() -> void:
	for seat_id in _card_rows:
		var row: HFlowContainer = _card_rows[seat_id]
		for child in row.get_children():
			row.remove_child(child)
			child.queue_free()
		for card in _displayed_cards[seat_id]:
			if USE_CARD_ART:
				var art := CardArt.new()
				art.set_pixel_scale(CARD_SCALE_AI if seat_id in Rules.AI_SEATS else CARD_SCALE_MAIN)
				art.show_card(card)
				row.add_child(art)
				continue
			var panel := PanelContainer.new()
			panel.custom_minimum_size = Vector2(64, 72) if seat_id in Rules.AI_SEATS else Vector2(82, 82)
			var style := StyleBoxFlat.new()
			style.bg_color = Color("f0eee6") if card.face_up else Color("365779")
			style.set_corner_radius_all(6)
			panel.add_theme_stylebox_override("panel", style)
			row.add_child(panel)
			var label := _label(_card_text(card), panel, 14 if seat_id in Rules.AI_SEATS else 18)
			label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			label.add_theme_color_override("font_color", Color("18283b") if card.face_up else Color("ffffff"))


func _card_text(card: Dictionary) -> String:
	if not card.face_up:
		return "Face\ndown"
	var ranks := {1: "A", 11: "J", 12: "Q", 13: "K"}
	return "%s\n%s" % [ranks.get(card.rank, str(card.rank)), card.suit.capitalize()]


func _show_hand_result(result: Dictionary) -> void:
	_result_label.visible = true
	_result_label.text = "Hand %d: %s | Stake: %d | Returned: %d | Net: %s" % [
		result.hand_number, result.outcome.to_upper(), result.wager,
		result.returned_amount, _signed(result.net_change)]


## Live table sessions award reputation; standalone debug runs do not.
func _apply_reputation(result: Dictionary) -> void:
	if not return_summary_to_host:
		return
	match str(result.get("outcome", "")):
		"win", "blackjack":
			Reputation.on_blackjack_win()


func _finish_reason(reason: String) -> String:
	return {"hand_limit": "hand limit reached", "player_left": "left the table",
		"insufficient_funds": "insufficient funds", "cancelled": "cancelled before play"}.get(reason, reason)


func _signed(amount: int) -> String:
	return ("+" if amount > 0 else "") + str(amount)


func _log_line(text: String) -> void:
	_log.append_text(text.replace("\n", " ") + "\n")


func _scenario_deck() -> Array:
	if _provided_wallet != null or _mode.selected == 0:
		return []
	# Known development fixtures; these never enter the core rules or controller.
	var prefixes := [
		[],
		[_card(1), _card(9, "diamonds"), _card(13), _card(8, "diamonds")],
		[_card(10), _card(6, "diamonds"), _card(8), _card(5, "diamonds"), _card(10, "hearts")],
		[_card(10), _card(9, "diamonds"), _card(7), _card(8, "diamonds")],
		[_card(10), _card(10, "diamonds"), _card(8), _card(6, "diamonds"), _card(10, "hearts")],
	]
	var original: Array = prefixes[_mode.selected].duplicate(true)
	var reserved: Array = original.duplicate(true)
	var initial: Dictionary = {"player": [original[0], original[2]], "dealer": [original[1], original[3]]}
	for seat_id in Rules.SEAT_ORDER:
		if seat_id not in ai_seats:
			continue
		var pair: Array = []
		for rank in [12, 7, 8, 9]:
			for suit in ["clubs", "diamonds", "hearts", "spades"]:
				var candidate := _card(rank, suit)
				if candidate not in reserved:
					pair.append(candidate)
					reserved.append(candidate)
					break
			if pair.size() == 2:
				break
		initial[seat_id] = pair
	var cards: Array = []
	for pass_index in range(2):
		for seat_id in Rules.SEAT_ORDER:
			if initial.has(seat_id):
				cards.append(initial[seat_id][pass_index])
		cards.append(initial.dealer[pass_index])
	for index in range(4, original.size()):
		cards.append(original[index])
	for suit in ["clubs", "diamonds", "hearts", "spades"]:
		for rank in range(1, 14):
			var card := _card(rank, suit)
			if card not in cards:
				cards.append(card)
	return cards


func _card(rank: int, suit: String = "clubs") -> Dictionary:
	return {"rank": rank, "suit": suit}
