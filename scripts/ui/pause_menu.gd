class_name PauseMenu
extends CanvasLayer
## Pause menu overlay with Resume, Map, Options, and Save & Quit.
##
## Fully navigable with keyboard and gamepad focus, connected via EventBus.

const DEFAULT_UI_CLICK_SFX_PATH: String = "res://assets/audio/sfx/sfx_ui_click.wav"
const DEFAULT_UI_HOVER_SFX_PATH: String = "res://assets/audio/sfx/sfx_ui_hover.wav"

## Disabled automatically when on the Main Menu.
var pause_enabled: bool = true

var _is_paused: bool = false
var _ui_sfx_player: AudioStreamPlayer = null
var _ui_click_sfx: AudioStream = null
var _ui_hover_sfx: AudioStream = null

@onready var _root: Control = $Root
@onready var _main_panel: NinePatchRect = $Root/MainPausePanel
@onready var _options_panel: NinePatchRect = $Root/OptionsPanel
@onready var _map_screen: MapScreen = $Root/MapScreen
@onready var _resume_btn: Button = $Root/MainPausePanel/MarginContainer/VBoxContainer/ResumeButton
@onready var _map_btn: Button = $Root/MainPausePanel/MarginContainer/VBoxContainer/MapButton
@onready var _options_btn: Button = $Root/MainPausePanel/MarginContainer/VBoxContainer/OptionsButton
@onready var _save_quit_btn: Button = $Root/MainPausePanel/MarginContainer/VBoxContainer/SaveQuitButton
@onready var _volume_slider: HSlider = $Root/OptionsPanel/MarginContainer/VBoxContainer/VolumeRow/VolumeSlider
@onready var _volume_value: Label = $Root/OptionsPanel/MarginContainer/VBoxContainer/VolumeRow/VolumeValue
@onready var _fullscreen_check: CheckButton = $Root/OptionsPanel/MarginContainer/VBoxContainer/FullscreenCheck
@onready var _options_back_btn: Button = $Root/OptionsPanel/MarginContainer/VBoxContainer/BackButton
@onready var _cursor_arrow: TextureRect = $Root/CursorArrow


func _ready() -> void:
	layer = 30
	process_mode = Node.PROCESS_MODE_ALWAYS
	_root.visible = false
	_options_panel.visible = false
	_map_screen.visible = false

	_resume_btn.pressed.connect(_on_resume_pressed)
	_map_btn.pressed.connect(_on_map_pressed)
	_options_btn.pressed.connect(_on_options_pressed)
	_save_quit_btn.pressed.connect(_on_save_quit_pressed)
	_map_screen.closed.connect(_on_subscreen_closed)
	_options_back_btn.pressed.connect(_on_subscreen_closed)
	_volume_slider.value_changed.connect(_on_volume_changed)
	_fullscreen_check.toggled.connect(_on_fullscreen_toggled)

	_wire_focus_neighbors()
	_connect_cursor_targets()
	_setup_ui_audio()
	_sync_options_controls()


func _unhandled_input(event: InputEvent) -> void:
	if not pause_enabled or RoomManager.is_transitioning:
		return
	var game_ui: Node = get_parent()
	if game_ui != null and game_ui.has_method("is_modal_ui_open") and bool(game_ui.call("is_modal_ui_open")):
		return

	if event.is_action_pressed(&"pause"):
		get_viewport().set_input_as_handled()
		if _is_paused:
			if _map_screen.visible or _options_panel.visible:
				_on_subscreen_closed()
			else:
				set_paused(false)
		else:
			set_paused(true)
	elif _is_paused and event.is_action_pressed(&"ui_cancel"):
		get_viewport().set_input_as_handled()
		if _map_screen.visible or _options_panel.visible:
			_on_subscreen_closed()
		else:
			set_paused(false)


## Toggles pause state, updates `SceneTree.paused`, and broadcasts via EventBus.
func set_paused(paused: bool) -> void:
	if _is_paused == paused:
		return
	_is_paused = paused
	get_tree().paused = paused
	_root.visible = paused

	if paused:
		_main_panel.visible = true
		_options_panel.visible = false
		_map_screen.visible = false
		_resume_btn.grab_focus()

	EventBus.game_paused_changed.emit(paused)


func _on_resume_pressed() -> void:
	_play_ui_sfx(_ui_click_sfx, -3.0)
	set_paused(false)


func _on_map_pressed() -> void:
	_play_ui_sfx(_ui_click_sfx, -3.0)
	_main_panel.visible = false
	_options_panel.visible = false
	_cursor_arrow.visible = false
	_map_screen.open_map()


func _on_options_pressed() -> void:
	_play_ui_sfx(_ui_click_sfx, -3.0)
	_sync_options_controls()
	_main_panel.visible = false
	_map_screen.visible = false
	_options_panel.visible = true
	_volume_slider.grab_focus()


func _on_subscreen_closed() -> void:
	_play_ui_sfx(_ui_click_sfx, -3.0)
	_map_screen.visible = false
	_options_panel.visible = false
	_main_panel.visible = true
	_resume_btn.grab_focus()


func _on_save_quit_pressed() -> void:
	_play_ui_sfx(_ui_click_sfx, -3.0)
	SaveManager.save_game(SaveManager.active_slot)
	set_paused(false)
	EventBus.return_to_main_menu_requested.emit()


func _on_volume_changed(value: float) -> void:
	var linear: float = clampf(value / 100.0, 0.0, 1.0)
	var bus_idx: int = AudioServer.get_bus_index(&"Master")
	if bus_idx >= 0:
		AudioServer.set_bus_mute(bus_idx, linear <= 0.001)
		AudioServer.set_bus_volume_db(bus_idx, linear_to_db(maxf(linear, 0.001)))
	_volume_value.text = "%d%%" % roundi(value)


func _on_fullscreen_toggled(toggled_on: bool) -> void:
	var mode: DisplayServer.WindowMode = (
		DisplayServer.WINDOW_MODE_FULLSCREEN if toggled_on else DisplayServer.WINDOW_MODE_WINDOWED
	)
	DisplayServer.window_set_mode(mode)


func _sync_options_controls() -> void:
	var bus_idx: int = AudioServer.get_bus_index(&"Master")
	if bus_idx >= 0:
		var vol_pct: float = 0.0 if AudioServer.is_bus_mute(bus_idx) else db_to_linear(AudioServer.get_bus_volume_db(bus_idx)) * 100.0
		_volume_slider.set_value_no_signal(clampf(vol_pct, 0.0, 100.0))
		_volume_value.text = "%d%%" % roundi(_volume_slider.value)
	var is_fs: bool = DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_FULLSCREEN
	_fullscreen_check.set_pressed_no_signal(is_fs)


func _wire_focus_neighbors() -> void:
	# Cyclic vertical gamepad focus on the 4 main pause buttons.
	_resume_btn.focus_neighbor_top = _resume_btn.get_path_to(_save_quit_btn)
	_resume_btn.focus_neighbor_bottom = _resume_btn.get_path_to(_map_btn)
	_map_btn.focus_neighbor_top = _map_btn.get_path_to(_resume_btn)
	_map_btn.focus_neighbor_bottom = _map_btn.get_path_to(_options_btn)
	_options_btn.focus_neighbor_top = _options_btn.get_path_to(_map_btn)
	_options_btn.focus_neighbor_bottom = _options_btn.get_path_to(_save_quit_btn)
	_save_quit_btn.focus_neighbor_top = _save_quit_btn.get_path_to(_options_btn)
	_save_quit_btn.focus_neighbor_bottom = _save_quit_btn.get_path_to(_resume_btn)

	# Cyclic vertical focus inside Options sub-panel.
	_volume_slider.focus_neighbor_top = _volume_slider.get_path_to(_options_back_btn)
	_volume_slider.focus_neighbor_bottom = _volume_slider.get_path_to(_fullscreen_check)
	_fullscreen_check.focus_neighbor_top = _fullscreen_check.get_path_to(_volume_slider)
	_fullscreen_check.focus_neighbor_bottom = _fullscreen_check.get_path_to(_options_back_btn)
	_options_back_btn.focus_neighbor_top = _options_back_btn.get_path_to(_fullscreen_check)
	_options_back_btn.focus_neighbor_bottom = _options_back_btn.get_path_to(_volume_slider)


func _connect_cursor_targets() -> void:
	var targets: Array[Control] = [
		_resume_btn,
		_map_btn,
		_options_btn,
		_save_quit_btn,
		_fullscreen_check,
		_options_back_btn,
	]
	for ctrl: Control in targets:
		ctrl.focus_entered.connect(_on_cursor_target_focused.bind(ctrl))
		ctrl.mouse_entered.connect(_on_cursor_target_focused.bind(ctrl))


func _on_cursor_target_focused(target: Control) -> void:
	if _is_paused:
		_play_ui_sfx(_ui_hover_sfx, -9.0)
	call_deferred(&"_move_cursor_to", target)


func _setup_ui_audio() -> void:
	_ui_sfx_player = AudioStreamPlayer.new()
	_ui_sfx_player.name = "PauseUiSfxPlayer"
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


func _move_cursor_to(target: Control) -> void:
	if _cursor_arrow == null or target == null or not target.is_visible_in_tree():
		return
	var rect: Rect2 = target.get_global_rect()
	_cursor_arrow.global_position = Vector2(
		roundf(rect.position.x - 14.0),
		roundf(rect.position.y + (rect.size.y - 16.0) * 0.5)
	)
	_cursor_arrow.visible = true
