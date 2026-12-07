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

## Variables for NPC wandering around
@export_group("Wander")
@export var wander_enabled := false
@export var wander_speed := 20.0
## How far from the original position the guard can wander around
@export var wander_radius := 32.0

## Below times are in a random range of seconds (x = min, y = max)
@export var wander_time := Vector2(0.6, 1.5)
@export var idle_time := Vector2(1.5, 4.0)

@onready var npc_body: CharacterBody2D = $CharacterBody2D
@onready var sprite: AnimatedSprite2D = $CharacterBody2D/AnimatedSprite2D

var _og_position: Vector2
var _timer := 0.0
var _is_walking := false
var _direction := Vector2.ZERO
var _looking_animation := "walk_down"

func _ready() -> void:
	prompt.hide()
	talk_zone.body_entered.connect(_on_body_entered)
	talk_zone.body_exited.connect(_on_body_exited)
	_og_position = npc_body.global_position
	_timer = randf_range(idle_time.x, idle_time.y)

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



### functions for NPC wandering around randomly

func _physics_process(delta: float) -> void:
	if not wander_enabled:
		return
	
	if player_in_range or DialogueBox.is_busy():
		npc_body.velocity = Vector2.ZERO
		_play_idle()
		return
	
	_timer -= delta
	if _timer <= 0.0:
		if _is_walking:
			_start_idle()
		else:
			_start_walking()
	
	npc_body.velocity = _direction * wander_speed if _is_walking else Vector2.ZERO
	npc_body.move_and_slide()
	
	if _is_walking and npc_body.get_slide_collision_count() > 0:
		_start_idle()
	
	talk_zone.global_position = npc_body.global_position
	prompt.global_position = npc_body.global_position + Vector2(0, -20)
	
	if _is_walking:
		sprite.play(_looking_animation)
	else:
		_play_idle()
	

func _start_walking() -> void:
	var offset := npc_body.global_position - _og_position
	if offset.length() > wander_radius:
		if absf(offset.x) > absf(offset.y):
			_direction = Vector2(-signf(offset.x), 0)
		else:
			_direction = Vector2(0, -signf(offset.y))
	else:
		_direction = [Vector2.LEFT, Vector2.RIGHT, Vector2.UP, Vector2.DOWN].pick_random()

	if _direction.x > 0:
		_looking_animation = "walk_side_right"
	elif _direction.x < 0:
		_looking_animation = "walk_side_left"
	elif _direction.y < 0:
		_looking_animation = "walk_up"
	else:
		_looking_animation = "walk_down"

	_is_walking = true
	_timer = randf_range(wander_time.x, wander_time.y)


func _start_idle() -> void:
	_is_walking = false
	_direction = Vector2.ZERO
	_timer = randf_range(idle_time.x, idle_time.y)

func _play_idle() -> void:
	if sprite.animation != _looking_animation or sprite.is_playing():
		sprite.animation = _looking_animation
		sprite.frame = 1
		sprite.pause()
