extends CharacterBody2D

##DEBUG
func _unhandled_input(event: InputEvent) -> void:
	if not OS.is_debug_build():
		return
	if event is InputEventKey and event.pressed and not event.echo:
		match event.keycode:
			KEY_F1:
				Inventory.add_item("Budweiser")
				print("Added Budweiser. Count: ", Inventory.get_count("Budweiser"))
			KEY_F2:
				print("Used: ", Inventory.use_item("Budweiser"))
				print("walk_speed multiplier: ", PlayerBuffs.get_multiplier("walk_speed"))



const SPEED = 64.0

const MOVE_ACTIONS :={
	"move_left": Vector2.LEFT,
	"move_right": Vector2.RIGHT,
	"move_up": Vector2.UP,
	"move_down": Vector2.DOWN,}

const STEP_SFX: Array[AudioStream] = [
	preload("res://assets/audio/sfx/footstep_a.ogg"),
	preload("res://assets/audio/sfx/footstep_b.ogg"),
]
#walk frames go stride, stand, stride, stand, so the feet land on frames 0 and 2
const STEP_FRAMES := [0, 2]
const STEP_VOLUME_DB := -7.5

@onready var step_sfx: AudioStreamPlayer = $StepSFX
var _step_index := 0
var _walking := false

@onready var mainChar_animation: AnimatedSprite2D = $sprite

var directions_pressed: Array[Vector2] = []

func _ready() -> void:
	mainChar_animation.frame_changed.connect(_on_frame_changed)

func _physics_process(_delta: float) -> void:
	#player can't move while talking to npc
	if DialogueBox.is_busy():
		directions_pressed.clear()
		velocity = Vector2.ZERO
		_walking = false
		mainChar_animation.play("default")
		move_and_slide()
		return

	process_movement()
	move_and_slide()

# uses last-pressed priority for movement; no diagonal movement
func update_held_directions() -> void:
	for action in MOVE_ACTIONS:
		var direction: Vector2 = MOVE_ACTIONS[action]
		if Input.is_action_pressed(action):
			if direction not in directions_pressed:
				directions_pressed.append(direction)
		else:
			directions_pressed.erase(direction)


func process_movement() -> void:
	update_held_directions()
	
	var direction := Vector2.ZERO
	if not directions_pressed.is_empty():
		direction = directions_pressed.back()
	
	velocity = direction * SPEED * PlayerBuffs.get_multiplier("walk_speed")
	
	process_animation(direction)
	
func process_animation(direction) -> void:
	if velocity != Vector2.ZERO:
		#the idle frame and the first walk frame are both frame 0, so frame_changed
		#doesn't fire when walking starts and the first footfall would be silent
		if not _walking:
			_walking = true
			_play_step()
		play_animation("walk_", direction)
	else:
		_walking = false
		mainChar_animation.play("default")

func play_animation(prefix: String, dir: Vector2) -> void:
	if dir.x > 0:
		mainChar_animation.flip_h = false
		mainChar_animation.play(prefix + "side_right")
	elif dir.x < 0:
		mainChar_animation.flip_h = false
		mainChar_animation.play(prefix + "side_left")
	elif dir.y < 0:
		mainChar_animation.flip_h = false
		mainChar_animation.play(prefix + "up")
	elif dir.y > 0:
		mainChar_animation.flip_h = false
		mainChar_animation.play(prefix + "down")

func _on_frame_changed() -> void:
	if velocity == Vector2.ZERO:
		return
	if mainChar_animation.animation.begins_with("walk_") and mainChar_animation.frame in STEP_FRAMES:
		_play_step()

#alternates the two footstep files, a little quieter and lower each time so it stays soft
func _play_step() -> void:
	step_sfx.stream = STEP_SFX[_step_index]
	step_sfx.pitch_scale = randf_range(0.9, 1.0)
	step_sfx.volume_db = STEP_VOLUME_DB + randf_range(-1.5, 0.0)
	step_sfx.play()
	_step_index = 1 - _step_index
