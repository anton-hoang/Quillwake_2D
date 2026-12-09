class_name ItemPopup
extends Control
## Animated NinePatchRect item & ability pickup popup connected via EventBus.
##
## Displays banners such as "EMBER SHARD 1/4" or "ABILITY: DASH" in a clean queue.

@export var icon_ember_shard: Texture2D
@export var icon_dash: Texture2D
@export var icon_double_jump: Texture2D
@export var icon_default: Texture2D
@export var hold_duration: float = 2.2

const DEFAULT_PICKUP_SFX_PATH: String = "res://assets/audio/sfx/sfx_pickup.wav"
const DEFAULT_SKILL_UNLOCK_SFX_PATH: String = "res://assets/audio/sfx/sfx_skill_unlock.wav"

var _queue: Array[Dictionary] = []
var _is_showing: bool = false
var _tween: Tween = null
var _sfx_player: AudioStreamPlayer = null
var _pickup_sfx: AudioStream = null
var _skill_unlock_sfx: AudioStream = null

@onready var _panel: NinePatchRect = $PopupPanel
@onready var _icon_rect: TextureRect = $PopupPanel/MarginContainer/HBoxContainer/IconRect
@onready var _title_label: Label = $PopupPanel/MarginContainer/HBoxContainer/TextCol/TitleLabel
@onready var _subtitle_label: Label = $PopupPanel/MarginContainer/HBoxContainer/TextCol/SubtitleLabel


func _ready() -> void:
	_panel.visible = false
	_panel.modulate.a = 0.0

	EventBus.item_collected.connect(_on_item_collected)
	EventBus.ability_unlocked.connect(_on_ability_unlocked)
	EventBus.skill_unlocked.connect(_on_skill_unlocked)

	_sfx_player = AudioStreamPlayer.new()
	_sfx_player.name = "PopupSfxPlayer"
	_sfx_player.bus = "SFX" if AudioServer.get_bus_index(&"SFX") >= 0 else "Master"
	_sfx_player.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(_sfx_player)
	if ResourceLoader.exists(DEFAULT_PICKUP_SFX_PATH):
		_pickup_sfx = load(DEFAULT_PICKUP_SFX_PATH) as AudioStream
	if ResourceLoader.exists(DEFAULT_SKILL_UNLOCK_SFX_PATH):
		_skill_unlock_sfx = load(DEFAULT_SKILL_UNLOCK_SFX_PATH) as AudioStream


func _play_popup_sfx(stream: AudioStream, volume_db: float = -2.0) -> void:
	if _sfx_player == null or stream == null:
		return
	_sfx_player.stream = stream
	_sfx_player.volume_db = volume_db
	_sfx_player.play()


func _on_item_collected(_item_id: StringName, item_type: StringName, _amount: int) -> void:
	_play_popup_sfx(_pickup_sfx, -2.0)
	if item_type == &"ember_shard":
		enqueue_popup(
			"EMBER SHARD %d/%d" % [GameState.ember_shards, GameState.MAX_EMBER_SHARDS],
			"A FRAGMENT OF THE WAKING FLAME",
			icon_ember_shard
		)
		if GameState.ember_shards >= GameState.MAX_EMBER_SHARDS:
			enqueue_popup(
				"VESSEL EMPOWERED",
				"MAX HEALTH INCREASED +1 MASK",
				icon_ember_shard
			)
	else:
		enqueue_popup(
			String(item_type).replace("_", " ").to_upper(),
			"ITEM ACQUIRED",
			icon_default
		)


func _on_skill_unlocked(skill_id: StringName) -> void:
	_play_popup_sfx(_skill_unlock_sfx, -1.0)
	match skill_id:
		&"ember_crescent":
			enqueue_popup(
				"EMBER CRESCENT",
				"PRESS [U] OR LT+A | BURNS WOOD",
				load("res://assets/ui/icon_skill_ember_crescent.png") as Texture2D
			)
		&"spore_bloom":
			enqueue_popup(
				"SPORE BLOOM",
				"PRESS [I] OR LT+B | SLOW & DOT CLOUD",
				load("res://assets/ui/icon_skill_moss_bloom.png") as Texture2D
			)
		&"rootsnare":
			enqueue_popup(
				"ROOTSNARE",
				"PRESS [O] OR LT+X | ROOT OR PLATFORM",
				load("res://assets/ui/icon_skill_root_snare.png") as Texture2D
			)
		&"skyfall_talon":
			enqueue_popup(
				"SKYFALL TALON",
				"AIR [P] OR LT+Y | POGO & CRACK FLOOR",
				load("res://assets/ui/icon_skill_skyfall_talon.png") as Texture2D
			)
		_:
			enqueue_popup(
				String(skill_id).replace("_", " ").to_upper(),
				"SPECIAL SKILL UNLOCKED",
				icon_default
			)


func _on_ability_unlocked(ability_name: StringName) -> void:
	_play_popup_sfx(_skill_unlock_sfx, -1.0)
	match ability_name:
		GameState.ABILITY_DOUBLE_JUMP:
			enqueue_popup(
				"DOUBLE JUMP ACQUIRED",
				"PRESS JUMP AGAIN IN MID-AIR",
				icon_double_jump
			)
		GameState.ABILITY_DASH:
			enqueue_popup(
				"DASH ACQUIRED",
				"PRESS SHIFT / RB TO DASH",
				icon_dash
			)
		GameState.ABILITY_WALL_CLING:
			enqueue_popup(
				"WALL CLING ACQUIRED",
				"SLIDE AND CLING TO RUIN WALLS",
				icon_default
			)
		_:
			enqueue_popup(
				String(ability_name).replace("_", " ").to_upper(),
				"ABILITY UNLOCKED",
				icon_default
			)


## Queues a popup notification to display sequentially.
func enqueue_popup(title: String, subtitle: String, icon: Texture2D) -> void:
	_queue.append({
		"title": title,
		"subtitle": subtitle,
		"icon": icon,
	})
	if not _is_showing:
		_show_next()


func _show_next() -> void:
	if _queue.is_empty():
		_is_showing = false
		_panel.visible = false
		return

	_is_showing = true
	var next_item: Dictionary = _queue.pop_front() as Dictionary
	_title_label.text = String(next_item.get("title", ""))
	_subtitle_label.text = String(next_item.get("subtitle", ""))
	var tex: Texture2D = next_item.get("icon", icon_default) as Texture2D
	_icon_rect.texture = tex if tex != null else icon_default

	_panel.visible = true
	_panel.modulate.a = 0.0
	var rest_y: float = 28.0
	_panel.position.y = rest_y - 10.0

	if _tween != null and _tween.is_valid():
		_tween.kill()
	_tween = create_tween()
	_tween.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	_tween.set_parallel(true)
	_tween.tween_property(_panel, "modulate:a", 1.0, 0.25).set_trans(Tween.TRANS_SINE)
	_tween.tween_property(_panel, "position:y", rest_y, 0.28).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_tween.set_parallel(false)
	_tween.tween_interval(hold_duration)
	_tween.tween_property(_panel, "modulate:a", 0.0, 0.35).set_trans(Tween.TRANS_SINE)
	_tween.tween_callback(_show_next)
