@abstract class_name ItemData
extends Resource

##variables every item must have
@export var id: String
@export var display_name: String
@export var icon: Texture2D
@export var description: String
@export var is_consumable: bool
@export var price: float


#bool of if the item can be used or not, not if the player has it (inventory.gd handles that check)
func use() -> bool:
	push_error("use() not implemented for %s" % display_name)
	return false
