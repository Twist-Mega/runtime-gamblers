#Autoload
extends Node

const TRACKS := {
	"title": preload("res://assets/audio/bgm/The City Without Dawn.ogg"),
	"casino": preload("res://assets/audio/bgm/inherit the Light Trail.ogg"),
}
const NORMAL_LEVEL := -10.0
const QUIET_LEVEL := -20.0

var _player := AudioStreamPlayer.new()
var _tween: Tween
var _current := ""


func _ready() -> void:
	#keeps playing while the tree is paused (tables, bar and menu all pause it)
	process_mode = Node.PROCESS_MODE_ALWAYS
	_player.volume_db = NORMAL_LEVEL
	add_child(_player)
	GameState.state_changed.connect(_on_state_changed)


func play(track_name: String) -> void:
	#doesn't restart the track if it's already playing
	if track_name == _current and _player.playing:
		return
	if not TRACKS.has(track_name):
		push_warning("Unknown music track: %s" % track_name)
		return
	_current = track_name
	if _tween:
		_tween.kill()
	_player.stream = TRACKS[track_name]
	_player.volume_db = NORMAL_LEVEL
	_player.play()


func stop() -> void:
	_current = ""
	_player.stop()


#quieter anywhere but exploring so it doesn't cover the table sfx
func _on_state_changed(new_state: int) -> void:
	var target := NORMAL_LEVEL if new_state == GameState.State.EXPLORING else QUIET_LEVEL
	if _tween:
		_tween.kill()
	_tween = create_tween()
	_tween.tween_property(_player, "volume_db", target, 0.4)
