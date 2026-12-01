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

@onready var mainChar_animation: AnimatedSprite2D = $sprite

var directions_pressed: Array[Vector2] = []

func _physics_process(_delta: float) -> void:
	#player can't move while talking to npc
	if DialogueBox.is_busy():
		directions_pressed.clear()
		velocity = Vector2.ZERO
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
		play_animation("walk_", direction)
	else:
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
