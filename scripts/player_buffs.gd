#Autoload
extends Node

signal buffs_changed

# buff_id -> { "remaining": float, "multipliers": { stat: float } }
var _active := {}


func apply_buff(buff_id: String, duration: float, multipliers: Dictionary) -> bool:
	_active[buff_id] = {"remaining": duration, "multipliers": multipliers}
	buffs_changed.emit()
	return true

func has_buff(buff_id: String) -> bool:
	return _active.has(buff_id)

func remove_buff(buff_id: String) -> void:
	if _active.erase(buff_id):
		buffs_changed.emit()

func get_multiplier(stat: String) -> float:
	var result := 1.0
	for buff in _active.values():
		result *= buff.multipliers.get(stat, 1.0)
	return result

func _process(delta: float) -> void:
	var expired := []
	for id in _active:
		_active[id].remaining -= delta
		if _active[id].remaining <= 0.0:
			expired.append(id)
	for id in expired:
		_active.erase(id)
	if not expired.is_empty():
		buffs_changed.emit()
