class_name ItemRegistry extends RefCounted

const ITEMS := {
	"Budweiser": preload("res://items/budweiser.tres"),
}


##Returns null if the item is not found!
static func get_item(id: String) -> ItemData:
	if not ITEMS.has(id):
		push_error("Unknown item id: %s" % id)
		return null
	return ITEMS[id]

static func has_item(id: String) -> bool:
	return ITEMS.has(id)
