@abstract class_name ItemData
extends Resource

##variables every item has
@export var id: String
@export var display_name: String
@export var icon: Texture2D
@export var description: String
@export var is_consumable: bool
@export var price: float


func use(user) -> void:
	push_error("use() not implemented for %s" % display_name)
