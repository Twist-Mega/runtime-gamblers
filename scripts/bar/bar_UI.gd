extends Control

const STOCK := ["Budweiser", "double_or_nothing", "stake_coupon"]

enum Phase { LIST, QTY }

@onready var item_list: VBoxContainer = %ItemList
@onready var desc_label: Label = %DescLabel
@onready var qty_label: Label = %QtyLabel
@onready var money_label: Label = %MoneyLabel
@onready var speech_label: Label = %SpeechLabel
@onready var buy_button: Button = %BuyButton
@onready var cancel_button: Button = %CancelButton
@onready var qty_down: Button = %QtyDownButton
@onready var qty_up: Button = %QtyUpButton

var phase := Phase.LIST
var selected_id := ""
var qty := 1
var rows := {}               # item id -> its row Button
var _opened_frame := -1

func _ready() -> void:
	visible = false
	GameState.state_changed.connect(_on_state_changed)
	buy_button.pressed.connect(_on_confirm)
	cancel_button.pressed.connect(_on_cancel)
	qty_down.pressed.connect(_change_qty.bind(-1))
	qty_up.pressed.connect(_change_qty.bind(1))
	_populate()

func _on_state_changed(new_state: int) -> void:
	visible = (new_state == GameState.State.BAR)
	if visible:
		_open()

func _open() -> void:
	_opened_frame = Engine.get_process_frames()
	_refresh_money()
	_set_phase(Phase.LIST)
	if item_list.get_child_count() > 0:
		item_list.get_child(0).grab_focus()

# --- input: one place, depends on phase ---

func _input(event: InputEvent) -> void:
	if GameState.state != GameState.State.BAR:
		return
	# ignore the very keypress that opened the bar
	if Engine.get_process_frames() == _opened_frame:
		return

	if event.is_action_pressed("cancel"):
		_on_cancel()
	elif event.is_action_pressed("interact"):      # your X action
		_on_confirm()
	elif phase == Phase.QTY:
		if event.is_action_pressed("ui_accept"):
			_on_confirm()
		elif event.is_action_pressed("ui_left"):
			_change_qty(-1)
		elif event.is_action_pressed("ui_right"):
			_change_qty(1)
		elif event.is_action_pressed("ui_up") or event.is_action_pressed("ui_down"):
			pass   # swallow so focus can't wander off the selected item
		else:
			return
	else:
		return
	get_viewport().set_input_as_handled()

func _on_confirm() -> void:
	UISFX.play_click()
	match phase:
		Phase.LIST:
			if selected_id != "":
				_set_phase(Phase.QTY)
		Phase.QTY:
			_buy()

func _on_cancel() -> void:
	UISFX.play_back()
	match phase:
		Phase.QTY:
			_set_phase(Phase.LIST)
			rows[selected_id].grab_focus()
		Phase.LIST:
			GameState.request_state(GameState.State.EXPLORING)

func _set_phase(new_phase: Phase) -> void:
	phase = new_phase
	if phase == Phase.LIST:
		qty = 1
		_refresh_info()
		speech_label.text = "What can I get for you today?"
		buy_button.text = "Select(X)"
		cancel_button.text = "Leave(C)"
	else:
		speech_label.text = "How many?"
		buy_button.text = "Buy(X)"
		cancel_button.text = "Back(C)"

# --- the list ---

func _populate() -> void:
	for child in item_list.get_children():
		child.queue_free()
	rows.clear()
	for id in STOCK:
		var item = ItemRegistry.get_item(id)        # adjust to your registry
		var row := Button.new()
		row.text = "%s   $%d" % [item.display_name, item.price]
		row.icon = item.icon
		row.expand_icon = true
		row.clip_text = true
		row.alignment = HORIZONTAL_ALIGNMENT_LEFT
		row.focus_entered.connect(_on_row_focused.bind(id))   # arrows: preview
		row.pressed.connect(_on_row_pressed.bind(id))         # click/Enter: select
		item_list.add_child(row)
		rows[id] = row

func _on_row_focused(id: String) -> void:
	selected_id = id
	qty = 1
	_refresh_info()

func _on_row_pressed(id: String) -> void:
	selected_id = id
	qty = 1
	_refresh_info()
	_set_phase(Phase.QTY)

# --- info / quantity / buying ---

func _change_qty(delta: int) -> void:
	qty = clampi(qty + delta, 1, 99)
	_refresh_info()

func _refresh_info() -> void:
	if selected_id == "":
		return
	var item = ItemRegistry.get_item(selected_id)
	desc_label.text = item.description
	qty_label.text = str(qty)

func _refresh_money() -> void:
	money_label.text = "$%d" % Wallet.money            # adjust

func _buy() -> void:
	var item = ItemRegistry.get_item(selected_id)
	var total: int = item.price * qty
	if not Wallet.spend_money(total):                         # adjust
		speech_label.text = "Come back when you've got the cash."
		return
	Inventory.add_item(selected_id, qty)                # adjust
	UISFX.play_buy()
	speech_label.text = "Enjoy!"
	_refresh_money()
