extends Node2D

@export var lines: Array[String] = ["..."]
## Used at High Roller (40+) when set; falls back to lines.
@export var lines_high_roller: Array[String] = []
## Used at House Legend (80+) when set; falls back to high roller, then lines.
@export var lines_house_legend: Array[String] = []
@export var dialogue: DialogueResource
@export var start_title := "start"

@onready var talk_zone: Area2D = $TalkZone
@onready var prompt: Sprite2D = $InteractPrompt

var player_in_range: bool = false
## Drink side-quest (leftd_guard4): set by dialogue mutations.
var awaiting_drink: bool = false
var drink_delivered: bool = false

func _ready() -> void:
	prompt.hide()
	talk_zone.body_entered.connect(_on_body_entered)
	talk_zone.body_exited.connect(_on_body_exited)

# shows the interact icon only while in range and not already talking
func _process(_delta: float) -> void:
	prompt.visible = player_in_range and not DialogueBox.is_busy()

func _on_body_entered(body: Node) -> void:
	# filters for player entry only so other guards and walls don't count
	if body.is_in_group("player"):
		player_in_range = true

func _on_body_exited(body: Node) -> void:
	# same as above
	if body.is_in_group("player"):
		player_in_range = false

# x is used up while in range so a table or the bar next to this npc doesn't open too
func _unhandled_input(event: InputEvent) -> void:
	if not player_in_range or not event.is_action_pressed("interact"):
		return
	if not DialogueBox.is_busy():
		if dialogue:
			DialogueBox.start_dialogue_from_file(dialogue, _dialogue_title(), [self])
		else:
			var active := _lines_for_rank()
			if not active.is_empty():
				DialogueBox.start_dialogue(active)
	get_viewport().set_input_as_handled()


func _dialogue_title() -> String:
	if drink_delivered:
		return "done"
	if awaiting_drink:
		return "waiting"
	return start_title


func request_drink() -> void:
	awaiting_drink = true


func give_drink() -> void:
	if Inventory.has_item("Budweiser"):
		Inventory.remove_item("Budweiser")
	awaiting_drink = false
	drink_delivered = true


## Coupons + rep when the reward text box appears.
func award_drink_reward() -> void:
	Inventory.add_item("stake_coupon", 3)
	Reputation.add_reputation(5)


func _lines_for_rank() -> Array[String]:
	if Reputation.has_rank(Reputation.Rank.HOUSE_LEGEND) and not lines_house_legend.is_empty():
		return lines_house_legend
	if Reputation.has_rank(Reputation.Rank.HIGH_ROLLER) and not lines_high_roller.is_empty():
		return lines_high_roller
	return lines
