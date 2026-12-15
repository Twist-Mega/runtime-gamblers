extends Node2D

@export var lines: Array[String] = ["Ready to play?"]
@export var lines_high_roller: Array[String] = [
	"High roller, huh? Pull up a chair.",
	"Felt's been waiting for someone with real money.",
]
@export var lines_house_legend: Array[String] = [
	"House Legend… always an honor.",
	"Your usual seat's open. Say the word.",
]
@export var dialogue: DialogueResource
@export var start_title := "start"

@onready var talk_zone: Area2D = $TalkZone
@onready var prompt: Sprite2D = $InteractPrompt

var player_in_range: bool = false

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
			DialogueBox.start_dialogue_from_file(dialogue, start_title)
		else:
			var active := _lines_for_rank()
			if not active.is_empty():
				DialogueBox.start_dialogue(active)
	get_viewport().set_input_as_handled()


func _lines_for_rank() -> Array[String]:
	if Reputation.has_rank(Reputation.Rank.HOUSE_LEGEND) and not lines_house_legend.is_empty():
		return lines_house_legend
	if Reputation.has_rank(Reputation.Rank.HIGH_ROLLER) and not lines_high_roller.is_empty():
		return lines_high_roller
	return lines
