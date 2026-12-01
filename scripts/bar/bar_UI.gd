extends Control

# Item ids this bar sells. Edit list to change the stock.
const STOCK := ["Budweiser", "double_or_nothing", "stake_coupon"]

@onready var item_list: VBoxContainer = %ItemList
@onready var desc_label: Label = %DescLabel
@onready var qty_label: Label = %QtyLabel
@onready var money_label: Label = %MoneyLabel
@onready var buy_button: Button = %BuyButton
@onready var qty_down: Button = %QtyDownButton
@onready var qty_up: Button = %QtyUpButton
@onready var speech_label: Label = %SpeechLabel

var selected_id := ""
var qty := 1
var _just_opened := false

#listens for state change
func _ready() -> void:
	visible = false
	GameState.state_changed.connect(_on_state_changed)
	buy_button.pressed.connect(_on_buy_pressed)
	qty_down.pressed.connect(_change_qty.bind(-1))
	qty_up.pressed.connect(_change_qty.bind(1))
	_populate()
	
func _on_state_changed(new_state: int) -> void:
	visible = (new_state == GameState.State.BAR)
	if visible:
		_open()

func _open() -> void:
	speech_label.text = "What can I get for you today?"
	_refresh_money()
	if item_list.get_child_count() > 0:
		item_list.get_child(0).grab_focus()   # selects the first item
	_just_opened = true
	await get_tree().process_frame
	_just_opened = false

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("cancel"):
		print("cancel reached, state = ", GameState.state)
	if GameState.state != GameState.State.BAR:
		return
	if event.is_action_pressed("cancel"):
		GameState.request_state(GameState.State.EXPLORING)
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("interact") and not _just_opened:
		_on_buy_pressed()
		get_viewport().set_input_as_handled()

func _populate() -> void:
	for child in item_list.get_children():
		child.queue_free()
	for id in STOCK:
		var item = ItemRegistry.get_item(id)        # adjust to your registry
		var row := Button.new()
		row.expand_icon = true
		row.add_theme_constant_override("icon_max_width", 12)
		row.custom_minimum_size = Vector2(0, 14)
		row.text = "%s   $%d" % [item.display_name, item.price]
		row.icon = item.icon
		row.alignment = HORIZONTAL_ALIGNMENT_LEFT
		row.focus_entered.connect(_on_row_selected.bind(id))
		item_list.add_child(row)

func _on_row_selected(id: String) -> void:
	selected_id = id
	qty = 1
	_refresh_info()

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
	money_label.text = "$%d" % Wallet.money

func _on_buy_pressed() -> void:
	if selected_id == "":
		return
	var item = ItemRegistry.get_item(selected_id)
	var total: int = item.price * qty
	if not Wallet.spend_money(total):                         # adjust: should return false if too poor
		speech_label.text = "Come back when you've got the cash."
		return
	Inventory.add_item(selected_id, qty)                # adjust to your inventory
	speech_label.text = "Enjoy!"
	_refresh_money()
