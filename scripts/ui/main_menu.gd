class_name MainMenu
extends Node2D
## Title screen with atmospheric ruined-forest backdrop and 3 Save Slots.
##
## Fully navigable via keyboard and gamepad focus. Loads or starts a new save
## through SaveManager and transitions into the world via RoomManager.

const DEFAULT_UI_CLICK_SFX_PATH: String = "res://assets/audio/sfx/sfx_ui_click.wav"
const DEFAULT_UI_HOVER_SFX_PATH: String = "res://assets/audio/sfx/sfx_ui_hover.wav"

var _pending_delete_slot: int = 0
var _ui_sfx_player: AudioStreamPlayer = null
var _ui_click_sfx: AudioStream = null
var _ui_hover_sfx: AudioStream = null
var _ui_ready: bool = false

@onready var _bg_set: BackgroundSet = $Backdrop/BackgroundSet
@onready var _fog_layer: FogLayer = $Backdrop/FogLayer
@onready var _slot_buttons: Array[Button] = [
	$MenuLayer/Root/MenuPanel/MarginContainer/VBoxContainer/SlotRow1/SlotButton1,
	$MenuLayer/Root/MenuPanel/MarginContainer/VBoxContainer/SlotRow2/SlotButton2,
	$MenuLayer/Root/MenuPanel/MarginContainer/VBoxContainer/SlotRow3/SlotButton3,
]
@onready var _delete_buttons: Array[Button] = [
	$MenuLayer/Root/MenuPanel/MarginContainer/VBoxContainer/SlotRow1/DeleteButton1,
	$MenuLayer/Root/MenuPanel/MarginContainer/VBoxContainer/SlotRow2/DeleteButton2,
	$MenuLayer/Root/MenuPanel/MarginContainer/VBoxContainer/SlotRow3/DeleteButton3,
]
@onready var _quit_button: Button = $MenuLayer/Root/MenuPanel/MarginContainer/VBoxContainer/QuitButton
@onready var _hint_label: Label = $MenuLayer/Root/HintLabel
@onready var _cursor_arrow: TextureRect = $MenuLayer/Root/CursorArrow


func _ready() -> void:
	get_tree().paused = false

	# Apply moody value-hierarchy dawn-moss palette to the title backdrop.
	var menu_mood: RoomMood = RoomMood.get_preset(RoomMood.PRESET_WARM_FOG)
	if _bg_set != null:
		_bg_set.apply_mood_colors(
			Color(0.56, 0.72, 0.70, 1.0),
			Color(0.44, 0.58, 0.58, 1.0),
			Color(0.32, 0.42, 0.40, 1.0),
			Color(0.24, 0.32, 0.30, 1.0),
			Color(0.16, 0.22, 0.20, 1.0)
		)
	if _fog_layer != null:
		_fog_layer.apply_mood_tint(
			Color(0.42, 0.62, 0.58, 0.18),
			Color(0.52, 0.72, 0.58, 0.12),
			Color(0.28, 0.44, 0.40, 0.08)
		)
	var post_fx_node: Node = get_node_or_null("/root/PostFX")
	if post_fx_node is PostFXController:
		(post_fx_node as PostFXController).apply_settings(menu_mood.post_fx_settings)

	for idx: int in range(SaveManager.SLOT_COUNT):
		var slot: int = idx + 1
		_slot_buttons[idx].pressed.connect(_on_slot_pressed.bind(slot))
		_delete_buttons[idx].pressed.connect(_on_delete_pressed.bind(slot))

	_quit_button.pressed.connect(_on_quit_pressed)

	_setup_ui_audio()
	_refresh_slots()
	_wire_focus_neighbors()
	_connect_cursor_targets()
	_slot_buttons[0].grab_focus()
	_ui_ready = true


func _refresh_slots() -> void:
	var summaries: Array[Dictionary] = SaveManager.get_all_slot_summaries()
	for idx: int in range(SaveManager.SLOT_COUNT):
		var slot: int = idx + 1
		var summary: Dictionary = summaries[idx]
		var exists: bool = bool(summary.get("exists", false))
		var slot_btn: Button = _slot_buttons[idx]
		var del_btn: Button = _delete_buttons[idx]

		if exists:
			var shards: int = int(summary.get("ember_shards", 0))
			var max_shards: int = int(summary.get("max_ember_shards", GameState.MAX_EMBER_SHARDS))
			var play_sec: float = float(summary.get("play_time_seconds", 0.0))
			slot_btn.text = "SLOT %d  -  SHARDS %d/%d  (%s)" % [
				slot,
				shards,
				max_shards,
				_format_play_time(play_sec),
			]
			del_btn.disabled = false
			del_btn.text = "SURE?" if _pending_delete_slot == slot else "DEL"
		else:
			slot_btn.text = "SLOT %d  -  NEW GAME" % slot
			del_btn.disabled = true
			del_btn.text = "DEL"


func _on_slot_pressed(slot: int) -> void:
	if RoomManager.is_transitioning:
		return
	_play_ui_sfx(_ui_click_sfx, -3.0)
	_pending_delete_slot = 0

	if SaveManager.has_save(slot):
		if SaveManager.load_game(slot):
			RoomManager.load_from_game_state()
	else:
		GameState.reset_new_game()
		SaveManager.active_slot = slot
		SaveManager.save_game(slot)
		RoomManager.load_from_game_state()


func _on_delete_pressed(slot: int) -> void:
	if not SaveManager.has_save(slot):
		return
	_play_ui_sfx(_ui_click_sfx, -3.0)
	if _pending_delete_slot != slot:
		_pending_delete_slot = slot
		_hint_label.text = "PRESS DEL AGAIN TO ERASE SLOT %d" % slot
		_refresh_slots()
		return

	_pending_delete_slot = 0
	SaveManager.delete_slot(slot)
	_hint_label.text = "SLOT %d ERASED" % slot
	_refresh_slots()
	_slot_buttons[slot - 1].grab_focus()


func _on_quit_pressed() -> void:
	get_tree().quit()


func _wire_focus_neighbors() -> void:
	for idx: int in range(SaveManager.SLOT_COUNT):
		var slot_btn: Button = _slot_buttons[idx]
		var del_btn: Button = _delete_buttons[idx]
		var prev_slot: Button = _quit_button if idx == 0 else _slot_buttons[idx - 1]
		var next_slot: Button = _quit_button if idx == SaveManager.SLOT_COUNT - 1 else _slot_buttons[idx + 1]

		slot_btn.focus_neighbor_top = slot_btn.get_path_to(prev_slot)
		slot_btn.focus_neighbor_bottom = slot_btn.get_path_to(next_slot)
		slot_btn.focus_neighbor_right = slot_btn.get_path_to(del_btn)
		slot_btn.focus_neighbor_left = slot_btn.get_path_to(del_btn)

		var prev_del: Button = _quit_button if idx == 0 else _delete_buttons[idx - 1]
		var next_del: Button = _quit_button if idx == SaveManager.SLOT_COUNT - 1 else _delete_buttons[idx + 1]
		del_btn.focus_neighbor_top = del_btn.get_path_to(prev_del)
		del_btn.focus_neighbor_bottom = del_btn.get_path_to(next_del)
		del_btn.focus_neighbor_left = del_btn.get_path_to(slot_btn)
		del_btn.focus_neighbor_right = del_btn.get_path_to(slot_btn)

	_quit_button.focus_neighbor_top = _quit_button.get_path_to(_slot_buttons[SaveManager.SLOT_COUNT - 1])
	_quit_button.focus_neighbor_bottom = _quit_button.get_path_to(_slot_buttons[0])


func _format_play_time(seconds: float) -> String:
	var total: int = maxi(int(seconds), 0)
	var mins: int = total / 60
	var secs: int = total % 60
	return "%02d:%02d" % [mins, secs]


func _connect_cursor_targets() -> void:
	var targets: Array[Control] = []
	for btn: Button in _slot_buttons:
		targets.append(btn)
	for btn: Button in _delete_buttons:
		targets.append(btn)
	targets.append(_quit_button)
	for ctrl: Control in targets:
		ctrl.focus_entered.connect(_on_cursor_target_focused.bind(ctrl))
		ctrl.mouse_entered.connect(_on_cursor_target_focused.bind(ctrl))


func _on_cursor_target_focused(target: Control) -> void:
	if _ui_ready:
		_play_ui_sfx(_ui_hover_sfx, -9.0)
	call_deferred(&"_move_cursor_to", target)


func _setup_ui_audio() -> void:
	_ui_sfx_player = AudioStreamPlayer.new()
	_ui_sfx_player.name = "UiSfxPlayer"
	_ui_sfx_player.bus = "SFX" if AudioServer.get_bus_index(&"SFX") >= 0 else "Master"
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
