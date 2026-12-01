extends Node

signal inventory_changed

### {id : count} (e.g. {{"energy_drink" : 1}, {"Budweiser" : 3}...)
var inventory := {}


##SAVE INFO

func _ready() -> void:
	add_to_group("saveable")
	
func save_key() -> String:
	return "inventory"
	
func get_save_data() -> Dictionary:
	return{"items" : inventory.duplicate()}

func load_save_data(data: Dictionary) -> void:
	inventory.clear()
	var saved_items = data.get("items", {})
	if saved_items is Dictionary:
		for id in saved_items:
			var item_id := str(id)
			if not ItemRegistry.has_item(item_id):
				push_warning("Skipping unknown item in save: %s", % item_id)
				continue
			var raw = saved_items[id]
			if typeof(raw) == TYPE_INT or typeof(raw) == TYPE_FLOAT:
				var count := mini(int(raw), 99) #max of 99 of any one item
				if count > 0:
					inventory[str(id)] = count
	inventory_changed.emit()
			

func reset_to_defaults() -> void:
	inventory = {}
	inventory_changed.emit()

##METHODS
func add_item(id: String, amount: int = 1) -> void:
	if not ItemRegistry.has_item(id) or amount <= 0:
		push_error("Invalid add_item: %s x%d" % [id, amount])
		return
	inventory[id] = get_count(id) + amount
	inventory_changed.emit()

func get_count(id: String) -> int:
	return inventory.get(id, 0)

func has_item(id: String) -> bool:
	return get_count(id) > 0

#true if user has the item and it was used
#false if the user didn't have the item OR it couldn't be used (e.g. can't use a certain item inside a game)
func use_item(id: String) -> bool:
	if not has_item(id):
		return false
	var item := ItemRegistry.get_item(id)
	if item == null or not item.use():
		return false
	return remove_item(id)
	

func remove_item(id: String, amount: int = 1) -> bool:
	if amount <= 0 or get_count(id) < amount:
		return false
	var remaining := get_count(id) - amount
	if remaining == 0:
		inventory.erase(id)
	else:
		inventory[id] = remaining
	inventory_changed.emit()
	return true
