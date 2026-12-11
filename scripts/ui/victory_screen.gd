class_name VictoryScreen
extends CanvasLayer
## Ending summary screen shown after interacting with the Waking Altar.
##
## Displays Play Time, Rooms Explored (X/15), Ember Shards (X/4), and Deaths,
## with buttons to Continue Exploring or Return to Main Menu.

signal continued_exploring()

const DEFAULT_UI_CLICK_SFX_PATH: String = "res://assets/audio/sfx/sfx_ui_click.wav"
const DEFAULT_UI_HOVER_SFX_PATH: String = "res://assets/audio/sfx/sfx_ui_hover.wav"

var _is_open: bool = false
var _ui_sfx_player: AudioStreamPlayer = null
var _ui_click_sfx: AudioStream = null
var _ui_hover_sfx: AudioStream = null

@onready var _root: Control = $Root
@onready var _title_label: Label = $Root/VictoryPanel/MarginContainer/VBoxContainer/TitleLabel
@onready var _subtitle_label: Label = $Root/VictoryPanel/MarginContainer/VBoxContainer/SubtitleLabel
@onready var _time_value: Label = $Root/VictoryPanel/MarginContainer/VBoxContainer/StatsGrid/TimeValue
@onready var _bosses_value: Label = get_node_or_null("Root/VictoryPanel/MarginContainer/VBoxContainer/StatsGrid/BossesValue") as Label
@onready var _rooms_value: Label = $Root/VictoryPanel/MarginContainer/VBoxContainer/StatsGrid/RoomsValue
@onready var _shards_value: Label = $Root/VictoryPanel/MarginContainer/VBoxContainer/StatsGrid/ShardsValue
@onready var _deaths_value: Label = $Root/VictoryPanel/MarginContainer/VBoxContainer/StatsGrid/DeathsValue
@onready var _continue_btn: Button = $Root/VictoryPanel/MarginContainer/VBoxContainer/ButtonRow/ContinueButton
@onready var _main_menu_btn: Button = $Root/VictoryPanel/MarginContainer/VBoxContainer/ButtonRow/MainMenuButton
@onready var _cursor_arrow: TextureRect = $Root/CursorArrow


func _ready() -> void:
	layer = 28
	process_mode = Node.PROCESS_MODE_ALWAYS
	_root.visible = false

	_continue_btn.pressed.connect(_on_continue_pressed)
	_main_menu_btn.pressed.connect(_on_main_menu_pressed)

	_wire_focus_neighbors()
	_connect_cursor_targets()
	_setup_ui_audio()


func is_open() -> bool:
	return _is_open


## Opens the VictoryScreen, pauses gameplay, and populates run statistics from GameState.
func open_victory() -> void:
	_is_open = true
	_root.visible = true
	get_tree().paused = true

	var has_root: bool = GameState.get_flag(&"boss_rootmother_defeated")
	var has_cinder: bool = GameState.get_flag(&"cinder_warden_defeated")
	var has_gantry: bool = GameState.get_flag(&"boss_gantry_defeated")
	var defeated_count: int = int(has_root) + int(has_cinder) + int(has_gantry)

	if defeated_count >= 3:
		_title_label.text = "TRUE ENDING - MOSSWAKE REBORN"
		_subtitle_label.text = "ALL 3 GUARDIANS VANQUISHED"
		_subtitle_label.add_theme_color_override(&"font_color", Color(0.56, 0.94, 1.0, 1.0))
	elif has_gantry:
		_title_label.text = "MOSSWAKE AWAKENED"
		_subtitle_label.text = "THE GANTRY WARDEN VANQUISHED"
	elif has_cinder:
		_title_label.text = "MOSSWAKE AWAKENED"
		_subtitle_label.text = "THE CINDER WARDEN VANQUISHED"
	else:
		_title_label.text = "MOSSWAKE AWAKENED"
		_subtitle_label.text = "THE ROOTMOTHER VANQUISHED"

	_time_value.text = _format_play_time(GameState.play_time_seconds)
	if _bosses_value != null:
		_bosses_value.text = "%d / 3" % defeated_count
	_rooms_value.text = "%d / %d" % [GameState.get_world_visited_room_count(), GameState.TOTAL_WORLD_ROOMS]
	_shards_value.text = "%d / %d" % [GameState.ember_shards, GameState.MAX_EMBER_SHARDS]
	_deaths_value.text = str(GameState.death_count)

	_continue_btn.grab_focus()


func _unhandled_input(event: InputEvent) -> void:
	if not _is_open:
		return
	if event.is_action_pressed(&"ui_cancel", false) or event.is_action_pressed(&"pause", false):
		get_viewport().set_input_as_handled()
		_on_continue_pressed()


func _on_continue_pressed() -> void:
	if not _is_open:
		return
	_play_ui_sfx(_ui_click_sfx, -3.0)
	_is_open = false
	_root.visible = false
	_cursor_arrow.visible = false
	get_tree().paused = false
	continued_exploring.emit()


func _on_main_menu_pressed() -> void:
	if not _is_open:
		return
	_play_ui_sfx(_ui_click_sfx, -3.0)
	SaveManager.save_game(SaveManager.active_slot)
	_is_open = false
	_root.visible = false
	_cursor_arrow.visible = false
	get_tree().paused = false
	EventBus.return_to_main_menu_requested.emit()


func _format_play_time(seconds: float) -> String:
	var total: int = maxi(int(seconds), 0)
	var hours: int = total / 3600
	var mins: int = (total % 3600) / 60
	var secs: int = total % 60
	if hours > 0:
		return "%02d:%02d:%02d" % [hours, mins, secs]
	return "%02d:%02d" % [mins, secs]


func _wire_focus_neighbors() -> void:
	_continue_btn.focus_neighbor_left = _continue_btn.get_path_to(_main_menu_btn)
	_continue_btn.focus_neighbor_right = _continue_btn.get_path_to(_main_menu_btn)
	_main_menu_btn.focus_neighbor_left = _main_menu_btn.get_path_to(_continue_btn)
	_main_menu_btn.focus_neighbor_right = _main_menu_btn.get_path_to(_continue_btn)


func _connect_cursor_targets() -> void:
	var targets: Array[Control] = [_continue_btn, _main_menu_btn]
	for ctrl: Control in targets:
		ctrl.focus_entered.connect(_on_cursor_target_focused.bind(ctrl))
		ctrl.mouse_entered.connect(_on_cursor_target_focused.bind(ctrl))


func _on_cursor_target_focused(target: Control) -> void:
	if _is_open:
		_play_ui_sfx(_ui_hover_sfx, -9.0)
	call_deferred(&"_move_cursor_to", target)


func _move_cursor_to(target: Control) -> void:
	if _cursor_arrow == null or target == null or not target.is_visible_in_tree():
		return
	var rect: Rect2 = target.get_global_rect()
	_cursor_arrow.global_position = Vector2(
		roundf(rect.position.x - 14.0),
		roundf(rect.position.y + (rect.size.y - 16.0) * 0.5)
	)
	_cursor_arrow.visible = true


func _setup_ui_audio() -> void:
	_ui_sfx_player = AudioStreamPlayer.new()
	_ui_sfx_player.name = "VictoryUiSfxPlayer"
	_ui_sfx_player.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(_ui_sfx_player)
	if ResourceLoader.exists(DEFAULT_UI_CLICK_SFX_PATH):
		_ui_click_sfx = load(DEFAULT_UI_CLICK_SFX_PATH) as AudioStream
	if ResourceLoader.exists(DEFAULT_UI_HOVER_SFX_PATH):
		_ui_hover_sfx = load(DEFAULT_UI_HOVER_SFX_PATH) as AudioStream


func _play_ui_sfx(stream: AudioStream, volume_db: float = -4.0) -> void:
	if _ui_sfx_player == null or stream == null:
		return
	_ui_sfx_player.stream = stream
	_ui_sfx_player.volume_db = volume_db
	_ui_sfx_player.play()
