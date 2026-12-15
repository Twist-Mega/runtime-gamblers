class_name CardView
extends TextureRect

const FACES := preload("res://assets/cards/card_faces.png")
const BACK := preload("res://assets/cards/ui_card_back.png")
const CARD_SIZE := Vector2i(24, 32)
const SUIT_ROW := {"clubs": 0, "diamonds": 1, "hearts": 2, "spades": 3}
## The blackjack overlay is a 1280x720 layout (4x the 320x180 art), so 4x keeps pixels crisp.
## 2x also stays crisp at 1920x1080. Note to self: Avoid 3x.
const DEFAULT_SCALE := 4

var _card: Dictionary = {}


func _init() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	stretch_mode = TextureRect.STRETCH_SCALE
	set_pixel_scale(DEFAULT_SCALE)


## Whole-number multiples of the 24x32 art only.
func set_pixel_scale(factor: int) -> void:
	custom_minimum_size = Vector2(CARD_SIZE * maxi(factor, 1))
	size = custom_minimum_size


func show_card(card: Dictionary) -> void:
	_card = card.duplicate()
	texture = texture_for(card)


## Flip: squash the card to a sliver, swap to the new face, expand again.
func reveal(card: Dictionary, half_time: float = 0.12) -> void:
	pivot_offset = size / 2.0
	var tween := create_tween()
	tween.tween_property(self, "scale:x", 0.0, half_time)
	tween.tween_callback(show_card.bind(card))
	tween.tween_property(self, "scale:x", 1.0, half_time)


static func texture_for(card: Dictionary) -> Texture2D:
	if not card.get("face_up", false):
		return BACK
	var rank := clampi(int(card.get("rank", 1)), 1, 13)
	var row: int = SUIT_ROW.get(card.get("suit", "clubs"), 0)
	var atlas := AtlasTexture.new()
	atlas.atlas = FACES
	atlas.region = Rect2((rank - 1) * CARD_SIZE.x, row * CARD_SIZE.y, CARD_SIZE.x, CARD_SIZE.y)
	return atlas
