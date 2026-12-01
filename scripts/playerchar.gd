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

@onready var mainChar_animation: AnimatedSprite2D = $sprite

func _physics_process(_delta: float) -> void:
	#player can't move while talking to npc
	if DialogueBox.is_busy():
		velocity = Vector2.ZERO
		mainChar_animation.play("default")
		move_and_slide()
		return

	process_movement()
	move_and_slide()


func process_movement() -> void:
	var direction := Input.get_vector("move_left", "move_right", "move_up", "move_down")
	
	
	# No diagonal movement
	if direction.x != 0:
		direction.y = 0
	else:
		direction.x = 0
	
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
