class_name DialogueBox
extends CanvasLayer
## Pixel-art dialogue box with character-by-character typewriter, NPC portrait, and soft voice SFX.

signal dialogue_completed()

const DEFAULT_VOICE_SFX_PATH: String = "res://assets/audio/sfx/sfx_dialogue_voice.wav"

@export_range(10.0, 100.0, 2.0) var chars_per_second: float = 40.0
@export var voice_sfx: AudioStream = null

var _lines: Array[Dictionary] = []
var _line_index: int = 0
var _is_open: bool = false
var _is_typing: bool = false
var _char_accum: float = 0.0
var _last_visible_chars: int = 0
var _voice_step_counter: int = 0
var _current_voice_pitch: float = 1.0
var _prompt_blink_time: float = 0.0
var _on_finished_callback: Callable = Callable()
var _voice_player: AudioStreamPlayer = null

@onready var _root: Control = $Root
@onready var _panel: NinePatchRect = $Root/DialoguePanel
@onready var _portrait_frame: NinePatchRect = $Root/DialoguePanel/MarginContainer/HBoxContainer/PortraitFrame
@onready var _portrait_rect: TextureRect = $Root/DialoguePanel/MarginContainer/HBoxContainer/PortraitFrame/PortraitRect
@onready var _speaker_label: Label = $Root/DialoguePanel/MarginContainer/HBoxContainer/TextColumn/SpeakerLabel
@onready var _body_label: Label = $Root/DialoguePanel/MarginContainer/HBoxContainer/TextColumn/BodyLabel
@onready var _continue_label: Label = $Root/DialoguePanel/ContinueLabel


func _ready() -> void:
	layer = 25
	process_mode = Node.PROCESS_MODE_ALWAYS
	_root.visible = false

	_voice_player = AudioStreamPlayer.new()
	_voice_player.name = "DialogueVoicePlayer"
	_voice_player.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(_voice_player)

	if voice_sfx == null and ResourceLoader.exists(DEFAULT_VOICE_SFX_PATH):
		voice_sfx = load(DEFAULT_VOICE_SFX_PATH) as AudioStream


func is_open() -> bool:
	return _is_open


## Opens the dialogue box with an array of line dictionaries:
## `{ "speaker": String, "text": String, "portrait": Texture2D (optional), "voice_pitch": float (optional) }`.
func start_dialogue(lines: Array[Dictionary], on_finished: Callable = Callable()) -> void:
	if lines.is_empty():
		if on_finished.is_valid():
			on_finished.call()
		return

	_lines = lines.duplicate(true)
	_line_index = 0
	_on_finished_callback = on_finished
	_is_open = true
	_root.visible = true
	_set_player_input_enabled(false)
	EventBus.dialogue_started.emit()
	_show_current_line()


func _process(delta: float) -> void:
	if not _is_open:
		return

	if _is_typing:
		_char_accum += delta * chars_per_second
		var target_chars: int = mini(int(_char_accum), _body_label.text.length())
		if target_chars > _last_visible_chars:
			for idx: int in range(_last_visible_chars, target_chars):
				var ch: String = _body_label.text.substr(idx, 1)
				if ch != " " and ch != "\n" and ch != "\t":
					_voice_step_counter += 1
					if _voice_step_counter % 2 == 1:
						_play_voice_blip()
			_last_visible_chars = target_chars
			_body_label.visible_characters = target_chars

		if target_chars >= _body_label.text.length():
			_finish_typing_line()
	else:
		_prompt_blink_time += delta * 5.0
		_continue_label.visible = true
		_continue_label.modulate.a = 0.55 + 0.45 * sin(_prompt_blink_time)


func _unhandled_input(event: InputEvent) -> void:
	if not _is_open:
		return

	if event.is_action_pressed(&"interact", false) or event.is_action_pressed(&"jump", false) or event.is_action_pressed(&"ui_accept", false):
		get_viewport().set_input_as_handled()
		if _is_typing:
			_finish_typing_line()
		else:
			_advance_line()
	elif event.is_action_pressed(&"ui_cancel", false) or event.is_action_pressed(&"pause", false):
		get_viewport().set_input_as_handled()
		_close_dialogue()


func _show_current_line() -> void:
	var entry: Dictionary = _lines[_line_index]
	var speaker: String = String(entry.get("speaker", ""))
	var text: String = String(entry.get("text", ""))
	var portrait: Texture2D = entry.get("portrait", null) as Texture2D
	_current_voice_pitch = float(entry.get("voice_pitch", 1.0))

	_speaker_label.text = speaker
	_speaker_label.visible = not speaker.is_empty()
	_body_label.text = text
	_body_label.visible_characters = 0

	if portrait != null:
		_portrait_rect.texture = portrait
		_portrait_frame.visible = true
	else:
		_portrait_frame.visible = false

	_is_typing = true
	_char_accum = 0.0
	_last_visible_chars = 0
	_voice_step_counter = 0
	_prompt_blink_time = 0.0
	_continue_label.visible = false


func _finish_typing_line() -> void:
	_is_typing = false
	_body_label.visible_characters = -1
	var is_last: bool = (_line_index >= _lines.size() - 1)
	_continue_label.text = "[E] END" if is_last else "[E] NEXT"
	_continue_label.visible = true
	_continue_label.modulate.a = 1.0


func _advance_line() -> void:
	_line_index += 1
	if _line_index < _lines.size():
		_show_current_line()
	else:
		_close_dialogue()


func _close_dialogue() -> void:
	if not _is_open:
		return
	_is_open = false
	_is_typing = false
	_root.visible = false
	_set_player_input_enabled(true)
	var cb: Callable = _on_finished_callback
	_on_finished_callback = Callable()
	EventBus.dialogue_finished.emit()
	dialogue_completed.emit()
	if cb.is_valid():
		cb.call()


func _play_voice_blip() -> void:
	if _voice_player == null or voice_sfx == null:
		return
	_voice_player.stream = voice_sfx
	_voice_player.volume_db = -10.0
	_voice_player.pitch_scale = _current_voice_pitch + randf_range(-0.07, 0.07)
	_voice_player.play()


func _set_player_input_enabled(enabled: bool) -> void:
	for node: Node in get_tree().get_nodes_in_group(RoomManager.PLAYER_GROUP):
		if node.has_method("set_input_enabled"):
			node.call("set_input_enabled", enabled)
