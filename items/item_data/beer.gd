#Example of an item that extends itemdata. you would do this if you need extra variables not defined in ItemData (like duration)

class_name Beer extends ItemData

#default duration for a beer (can be overridden in .tres)
@export var duration := 60.0
## walking speed multiplier while the beer is active
@export var walk_speed_multiplier := 0.75


func use() -> bool:
	return PlayerBuffs.apply_buff(id, duration, {"walk_speed": walk_speed_multiplier})
