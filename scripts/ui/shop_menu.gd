class_name ShopMenu
extends CanvasLayer
## Moss Peddler upgrade shop UI allowing players to spend Moss Orbs on 3 permanent upgrades.

signal closed()

const DEFAULT_UI_CLICK_SFX_PATH: String = "res://assets/audio/sfx/sfx_ui_click.wav"
const DEFAULT_UI_HOVER_SFX_PATH: String = "res://assets/audio/sfx/sfx_ui_hover.wav"
const DEFAULT_PURCHASE_SFX_PATH: String = "res://assets/audio/sfx/sfx_skill_unlock.wav"

const UPGRADES: Array[Dictionary] = [
	{
		"id": &"blade_forging",
		"title": "BLADE FORGING",
		"desc": "+1 Melee Slash Damage",
		"cost": 10,
	},
	{
		"id": &"moss_vein",
		"title": "MOSS VEIN",
		"desc": "+50% Out-of-Combat Energy Regen",
		"cost": 8,
	},
	{
		"id": &"still_mind",
		"title": "STILL MIND",
		"desc": "Focus Heal Cost: 33 -> 25 Energy",
		"cost": 12,
	},
]

var _is_open: bool = false
var _talk_callback: Callable = Callable()
var _ui_sfx_player: AudioStreamPlayer = null
var _ui_click_sfx: AudioStream = null
var _ui_hover_sfx: AudioStream = null
var _purchase_sfx: AudioStream = null

@onready var _root: Control = $Root
@onready var _orb_count_label: Label = $Root/ShopPanel/MarginContainer/VBoxContainer/HeaderRow/OrbBadge/OrbCountLabel
@onready var _status_label: Label = $Root/ShopPanel/MarginContainer/VBoxContainer/StatusLabel
@onready var _buy_buttons: Array[Button] = [
	$Root/ShopPanel/MarginContainer/VBoxContainer/UpgradeRow0/BuyButton0,
	$Root/ShopPanel/MarginContainer/VBoxContainer/UpgradeRow1/BuyButton1,
	$Root/ShopPanel/MarginContainer/VBoxContainer/UpgradeRow2/BuyButton2,
]
@onready var _talk_btn: Button = $Root/ShopPanel/MarginContainer/VBoxContainer/FooterRow/TalkButton
@onready var _close_btn: Button = $Root/ShopPanel/MarginContainer/VBoxContainer/FooterRow/CloseButton
@onready var _cursor_arrow: TextureRect = $Root/CursorArrow


func _ready() -> void:
	layer = 26
	process_mode = Node.PROCESS_MODE_ALWAYS
	_root.visible = false

	for i: int in range(_buy_buttons.size()):
		_buy_buttons[i].pressed.connect(_on_buy_pressed.bind(i))

	_talk_btn.pressed.connect(_on_talk_pressed)
	_close_btn.pressed.connect(close_shop)
	EventBus.moss_orbs_changed.connect(_on_moss_orbs_changed)

	_wire_focus_neighbors()
	_connect_cursor_targets()
	_setup_ui_audio()


func is_open() -> bool:
	return _is_open


## Opens the shop menu, refreshes upgrade states, and locks player input.
func open_shop(talk_callback: Callable = Callable()) -> void:
	_talk_callback = talk_callback
	_talk_btn.visible = _talk_callback.is_valid()
	_is_open = true
	_root.visible = true
	_status_label.text = "Spend Moss Orbs to temper blade and spirit."
	_set_player_input_enabled(false)
	_refresh_ui()
	_buy_buttons[0].grab_focus()


## Closes the shop menu and restores player input.
func close_shop() -> void:
	if not _is_open:
		return
	_play_ui_sfx(_ui_click_sfx, -3.0)
	_is_open = false
	_root.visible = false
	_cursor_arrow.visible = false
	_set_player_input_enabled(true)
	closed.emit()


func _unhandled_input(event: InputEvent) -> void:
	if not _is_open:
		return
	if event.is_action_pressed(&"ui_cancel", false) or event.is_action_pressed(&"pause", false):
		get_viewport().set_input_as_handled()
		close_shop()


func _on_buy_pressed(index: int) -> void:
	if index < 0 or index >= UPGRADES.size():
		return
	var item: Dictionary = UPGRADES[index]
	var upgrade_id: StringName = item["id"] as StringName
	var cost: int = int(item["cost"])
	var title: String = String(item["title"])

	if GameState.has_upgrade(upgrade_id):
		_play_ui_sfx(_ui_click_sfx, -4.0)
		_status_label.text = "%s is already forged." % title
		return

	if GameState.moss_orbs < cost:
		_play_ui_sfx(_ui_click_sfx, -4.0)
		_status_label.text = "Need %d Moss Orbs for %s." % [cost, title]
		return

	if GameState.purchase_upgrade(upgrade_id, cost):
		_play_ui_sfx(_purchase_sfx, -2.0)
		_status_label.text = "Forged %s!" % title
		_refresh_ui()


func _on_talk_pressed() -> void:
	_play_ui_sfx(_ui_click_sfx, -3.0)
	var cb: Callable = _talk_callback
	_is_open = false
	_root.visible = false
	_cursor_arrow.visible = false
	if cb.is_valid():
		cb.call()
	else:
		_set_player_input_enabled(true)


func _on_moss_orbs_changed(_current_orbs: int) -> void:
	if _is_open:
		_refresh_ui()


func _refresh_ui() -> void:
	_orb_count_label.text = "ORBS: %d" % GameState.moss_orbs
	for i: int in range(mini(UPGRADES.size(), _buy_buttons.size())):
		var item: Dictionary = UPGRADES[i]
		var upgrade_id: StringName = item["id"] as StringName
		var cost: int = int(item["cost"])
		var btn: Button = _buy_buttons[i]
		if GameState.has_upgrade(upgrade_id):
			btn.text = "OWNED"
			btn.disabled = true
			btn.modulate = Color(0.58, 0.92, 0.72, 0.85)
		elif GameState.moss_orbs >= cost:
			btn.text = "%d ORBS" % cost
			btn.disabled = false
			btn.modulate = Color.WHITE
		else:
			btn.text = "%d ORBS" % cost
			btn.disabled = false
			btn.modulate = Color(0.72, 0.62, 0.60, 0.85)


func _wire_focus_neighbors() -> void:
	_buy_buttons[0].focus_neighbor_top = _buy_buttons[0].get_path_to(_close_btn)
	_buy_buttons[0].focus_neighbor_bottom = _buy_buttons[0].get_path_to(_buy_buttons[1])
	_buy_buttons[1].focus_neighbor_top = _buy_buttons[1].get_path_to(_buy_buttons[0])
	_buy_buttons[1].focus_neighbor_bottom = _buy_buttons[1].get_path_to(_buy_buttons[2])
	_buy_buttons[2].focus_neighbor_top = _buy_buttons[2].get_path_to(_buy_buttons[1])
	_buy_buttons[2].focus_neighbor_bottom = _buy_buttons[2].get_path_to(_talk_btn)

	_talk_btn.focus_neighbor_top = _talk_btn.get_path_to(_buy_buttons[2])
	_talk_btn.focus_neighbor_bottom = _talk_btn.get_path_to(_buy_buttons[0])
	_talk_btn.focus_neighbor_right = _talk_btn.get_path_to(_close_btn)
	_talk_btn.focus_neighbor_left = _talk_btn.get_path_to(_close_btn)

	_close_btn.focus_neighbor_top = _close_btn.get_path_to(_buy_buttons[2])
	_close_btn.focus_neighbor_bottom = _close_btn.get_path_to(_buy_buttons[0])
	_close_btn.focus_neighbor_left = _close_btn.get_path_to(_talk_btn)
	_close_btn.focus_neighbor_right = _close_btn.get_path_to(_talk_btn)


func _connect_cursor_targets() -> void:
	var targets: Array[Control] = [
		_buy_buttons[0],
		_buy_buttons[1],
		_buy_buttons[2],
		_talk_btn,
		_close_btn,
	]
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
	_ui_sfx_player.name = "ShopUiSfxPlayer"
	_ui_sfx_player.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(_ui_sfx_player)
	if ResourceLoader.exists(DEFAULT_UI_CLICK_SFX_PATH):
		_ui_click_sfx = load(DEFAULT_UI_CLICK_SFX_PATH) as AudioStream
	if ResourceLoader.exists(DEFAULT_UI_HOVER_SFX_PATH):
		_ui_hover_sfx = load(DEFAULT_UI_HOVER_SFX_PATH) as AudioStream
	if ResourceLoader.exists(DEFAULT_PURCHASE_SFX_PATH):
		_purchase_sfx = load(DEFAULT_PURCHASE_SFX_PATH) as AudioStream


func _play_ui_sfx(stream: AudioStream, volume_db: float = -4.0) -> void:
	if _ui_sfx_player == null or stream == null:
		return
	_ui_sfx_player.stream = stream
	_ui_sfx_player.volume_db = volume_db
	_ui_sfx_player.play()


func _set_player_input_enabled(enabled: bool) -> void:
	for node: Node in get_tree().get_nodes_in_group(RoomManager.PLAYER_GROUP):
		if node.has_method("set_input_enabled"):
			node.call("set_input_enabled", enabled)
