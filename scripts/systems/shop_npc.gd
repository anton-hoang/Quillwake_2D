class_name ShopNpc
extends Area2D
## Friendly Moss Peddler NPC ("Brynn") in Mosswake Yards who shares lore and opens ShopMenu.

const PORTRAIT_PATH: String = "res://assets/ui/portrait_merchant.png"
const SPEAKER_NAME: String = "BRYNN, MOSS PEDDLER"

@export var prompt_text: String = "[E] Speak"
@export_range(0.05, 1.0, 0.01) var prompt_fade_duration: float = 0.22

var _player_in_range: Player = null
var _prompt_tween: Tween = null
var _portrait_tex: Texture2D = null
var _idle_timer: float = 0.0

@onready var _sprite: Sprite2D = $NpcSprite
@onready var _prompt_label: Label = $PromptLabel


func _ready() -> void:
	collision_layer = 64 # Layer 7: interactable
	collision_mask = 2   # Layer 2: player
	body_entered.connect(_on_body_entered)
	body_exited.connect(_on_body_exited)

	if ResourceLoader.exists(PORTRAIT_PATH):
		_portrait_tex = load(PORTRAIT_PATH) as Texture2D

	if _prompt_label != null:
		_prompt_label.text = prompt_text
		_prompt_label.modulate.a = 0.0
		_prompt_label.visible = false


func _process(delta: float) -> void:
	_idle_timer += delta
	if _sprite != null and _sprite.hframes > 1:
		_sprite.frame = 1 if fmod(_idle_timer, 1.1) > 0.55 else 0

	if _player_in_range != null and Input.is_action_just_pressed(&"interact"):
		_interact()


func _interact() -> void:
	var game_ui: GameUI = get_tree().get_first_node_in_group(GameUI.GROUP_NAME) as GameUI
	if game_ui == null or game_ui.is_modal_ui_open() or RoomManager.is_transitioning:
		return

	if not GameState.get_flag(&"met_merchant"):
		GameState.set_flag(&"met_merchant", true)
		_start_story_dialogue(game_ui, _get_first_meet_lines(), _open_shop.bind(game_ui))
	else:
		_open_shop(game_ui)


func _open_shop(game_ui: GameUI) -> void:
	if game_ui != null and game_ui.shop_menu != null:
		game_ui.shop_menu.open_shop(_on_talk_from_shop.bind(game_ui))


func _on_talk_from_shop(game_ui: GameUI) -> void:
	_start_story_dialogue(game_ui, _get_contextual_lines(), _open_shop.bind(game_ui))


func _start_story_dialogue(game_ui: GameUI, lines: Array[Dictionary], on_done: Callable) -> void:
	if game_ui != null and game_ui.dialogue_box != null:
		game_ui.dialogue_box.start_dialogue(lines, on_done)
	elif on_done.is_valid():
		on_done.call()


func _get_first_meet_lines() -> Array[Dictionary]:
	return [
		{
			"speaker": SPEAKER_NAME,
			"text": "Ah, a waking vessel... Still carrying embers inside that hollow shell.",
			"portrait": _portrait_tex,
			"voice_pitch": 0.92,
		},
		{
			"speaker": SPEAKER_NAME,
			"text": "The Rootmother's blight chokes the Heartroot below. Four Ember Shards sleep across these ruins.",
			"portrait": _portrait_tex,
			"voice_pitch": 0.92,
		},
		{
			"speaker": SPEAKER_NAME,
			"text": "Bring me Moss Orbs from the fallen, and I will temper your blade and spirit.",
			"portrait": _portrait_tex,
			"voice_pitch": 0.92,
		},
	]


func _get_contextual_lines() -> Array[Dictionary]:
	if GameState.get_flag(&"boss_rootmother_defeated"):
		return [
			{
				"speaker": SPEAKER_NAME,
				"text": "The air feels lighter, vessel. You quelled the Rootmother's rot in the Sanctum!",
				"portrait": _portrait_tex,
				"voice_pitch": 0.95,
			},
			{
				"speaker": SPEAKER_NAME,
				"text": "If you still wander the ruins for lost Shards, my pack remains open to you.",
				"portrait": _portrait_tex,
				"voice_pitch": 0.95,
			},
		]

	if GameState.ember_shards >= 3:
		return [
			{
				"speaker": SPEAKER_NAME,
				"text": "Three Ember Shards already... The Heartroot's gate lies beyond Sunken Roots to the east.",
				"portrait": _portrait_tex,
				"voice_pitch": 0.92,
			},
		]

	return [
		{
			"speaker": SPEAKER_NAME,
			"text": "The old shrines still hum with forgotten skills. Seek Ember Crescent above, and Dash to the east.",
			"portrait": _portrait_tex,
			"voice_pitch": 0.92,
		},
		{
			"speaker": SPEAKER_NAME,
			"text": "Every foe you fell drops Moss Orbs. Spend them here whenever you return.",
			"portrait": _portrait_tex,
			"voice_pitch": 0.92,
		},
	]


func _on_body_entered(body: Node2D) -> void:
	if body is Player:
		_player_in_range = body as Player
		if _prompt_label != null:
			_prompt_label.text = prompt_text
			_fade_prompt(true)


func _on_body_exited(body: Node2D) -> void:
	if body == _player_in_range:
		_player_in_range = null
		_fade_prompt(false)


func _fade_prompt(show_prompt: bool) -> void:
	if _prompt_label == null:
		return
	if _prompt_tween != null and _prompt_tween.is_valid():
		_prompt_tween.kill()
	if show_prompt:
		_prompt_label.visible = true
	_prompt_tween = create_tween()
	_prompt_tween.tween_property(
		_prompt_label,
		"modulate:a",
		1.0 if show_prompt else 0.0,
		maxf(prompt_fade_duration, 0.01)
	).set_trans(Tween.TRANS_SINE)
	if not show_prompt:
		_prompt_tween.tween_callback(_hide_prompt_label)


func _hide_prompt_label() -> void:
	if _prompt_label != null and _player_in_range == null:
		_prompt_label.visible = false
