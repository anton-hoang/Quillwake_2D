class_name WakingAltar
extends Area2D
## Sacred altar that appears in Rootmother's Sanctum after The Rootmother is defeated.
## Interacting triggers the ending dialogue and opens VictoryScreen.

const PORTRAIT_PATH: String = "res://assets/ui/portrait_altar.png"
const SPEAKER_NAME: String = "THE WAKING ALTAR"

@export var boss_flag: StringName = &"boss_rootmother_defeated"
@export var boss_id: StringName = &"rootmother"
@export var prompt_text: String = "[E] Awaken the Flame"
## If true, acts as a teleport portal to the next biome instead of ending the game.
@export var is_portal: bool = false
@export_file("*.tscn") var portal_target_room: String = ""
@export var portal_target_spawn: StringName = &"default"
@export var portal_intro_flag: StringName = &"ashen_portal_intro_seen"
@export var portal_banner_text: String = "ASHEN PORTAL OPENED!"
@export var portal_dialogue_1: String = "The Rootmother's seal shatters. A scorched gate opens toward the Ashen Canopy."
@export var portal_dialogue_2: String = "Ember-forged beasts stalk the fallen boughs. Fight through to face The Cinder Warden."

var _active: bool = false
var _player_in_range: Player = null
var _prompt_tween: Tween = null
var _anim_timer: float = 0.0
var _portrait_tex: Texture2D = null

@onready var _sprite: Sprite2D = $AltarSprite
@onready var _light: LampFlicker = $AltarLight
@onready var _particles: GPUParticles2D = $EmberParticles
@onready var _prompt_label: Label = $PromptLabel


func _ready() -> void:
	collision_layer = 64 # Layer 7: interactable
	collision_mask = 2   # Layer 2: player
	body_entered.connect(_on_body_entered)
	body_exited.connect(_on_body_exited)
	EventBus.boss_defeated.connect(_on_boss_defeated)

	if ResourceLoader.exists(PORTRAIT_PATH):
		_portrait_tex = load(PORTRAIT_PATH) as Texture2D

	if _prompt_label != null:
		_prompt_label.text = prompt_text
		_prompt_label.modulate.a = 0.0
		_prompt_label.visible = false

	if GameState.get_flag(boss_flag):
		_set_altar_active(true, false)
	else:
		_set_altar_active(false, false)


func _process(delta: float) -> void:
	if not _active:
		return

	_anim_timer += delta
	if _sprite != null and _sprite.hframes > 1:
		_sprite.frame = 1 if fmod(_anim_timer, 0.7) > 0.35 else 0

	if _player_in_range != null and Input.is_action_just_pressed(&"interact"):
		if is_portal and not portal_target_room.is_empty():
			_activate_portal()
		else:
			_activate_ending()


func _on_boss_defeated(defeated_id: StringName) -> void:
	if defeated_id != boss_id or _active:
		return
	await get_tree().create_timer(1.0).timeout
	if is_inside_tree():
		_set_altar_active(true, true)


func _set_altar_active(enabled: bool, with_fx: bool) -> void:
	_active = enabled
	visible = enabled
	set_deferred(&"monitoring", enabled)
	set_deferred(&"monitorable", enabled)
	if _particles != null:
		_particles.emitting = enabled
	if _light != null:
		_light.enabled = enabled

	if enabled and with_fx:
		modulate.a = 0.0
		var t: Tween = create_tween()
		t.tween_property(self, "modulate:a", 1.0, 0.8).set_trans(Tween.TRANS_SINE)
		Juice.spawn_ring_burst(get_parent(), global_position + Vector2(0.0, -8.0), Color(0.98, 0.88, 0.46, 0.95), 6.0, 32.0, 0.45, 0.45)
		if is_portal:
			Juice.spawn_floating_text(get_parent(), global_position + Vector2(0.0, -56.0), portal_banner_text, Color(1.0, 0.72, 0.34, 1.0))


func _activate_portal() -> void:
	if RoomManager.is_transitioning or portal_target_room.is_empty():
		return
	var game_ui: GameUI = get_tree().get_first_node_in_group(GameUI.GROUP_NAME) as GameUI
	if game_ui != null and game_ui.is_modal_ui_open():
		return

	if not portal_intro_flag.is_empty() and not GameState.get_flag(portal_intro_flag) and game_ui != null and game_ui.dialogue_box != null:
		GameState.set_flag(portal_intro_flag, true)
		SaveManager.save_game(SaveManager.active_slot)
		var lines: Array[Dictionary] = [
			{
				"speaker": SPEAKER_NAME,
				"text": portal_dialogue_1,
				"portrait": _portrait_tex,
				"voice_pitch": 1.06,
			},
			{
				"speaker": SPEAKER_NAME,
				"text": portal_dialogue_2,
				"portrait": _portrait_tex,
				"voice_pitch": 1.06,
			},
		]
		game_ui.dialogue_box.start_dialogue(lines, _perform_portal_warp)
		return

	_perform_portal_warp()


func _perform_portal_warp() -> void:
	if RoomManager.is_transitioning or portal_target_room.is_empty():
		return
	Juice.flash_screen(Color(1.0, 0.56, 0.22, 1.0), 0.24, 0.28)
	Juice.spawn_ring_burst(get_parent(), global_position + Vector2(0.0, -16.0), Color(1.0, 0.68, 0.30, 0.95), 8.0, 46.0, 0.42, 0.35)
	RoomManager.change_room(portal_target_room, portal_target_spawn, 0.4)


func _activate_ending() -> void:
	var game_ui: GameUI = get_tree().get_first_node_in_group(GameUI.GROUP_NAME) as GameUI
	if game_ui == null or game_ui.is_modal_ui_open() or RoomManager.is_transitioning:
		return

	GameState.set_flag(&"ending_reached", true)
	SaveManager.save_game(SaveManager.active_slot)

	var lines: Array[Dictionary] = _get_ending_lines()
	if game_ui.dialogue_box != null:
		game_ui.dialogue_box.start_dialogue(lines, _open_victory.bind(game_ui))
	else:
		_open_victory(game_ui)


func _open_victory(game_ui: GameUI) -> void:
	if game_ui != null and game_ui.victory_screen != null:
		game_ui.victory_screen.open_victory()


func _get_ending_lines() -> Array[Dictionary]:
	if boss_id == &"gantry_warden":
		var all_three: bool = (
			GameState.get_flag(&"boss_rootmother_defeated")
			and GameState.get_flag(&"cinder_warden_defeated")
			and GameState.get_flag(&"boss_gantry_defeated")
		)
		if all_three:
			return [
				{
					"speaker": SPEAKER_NAME,
					"text": "The Gantry Warden falls silent. The iron gears of the skyway finally rest.",
					"portrait": _portrait_tex,
					"voice_pitch": 1.04,
				},
				{
					"speaker": SPEAKER_NAME,
					"text": "Rootmother, Cinder Warden, and Gantry Warden — all three seals have been broken.",
					"portrait": _portrait_tex,
					"voice_pitch": 1.06,
				},
				{
					"speaker": SPEAKER_NAME,
					"text": "From moss to ash to iron heights, Mosswake is free at last. Your legend endures.",
					"portrait": _portrait_tex,
					"voice_pitch": 1.08,
				},
			]
		return [
			{
				"speaker": SPEAKER_NAME,
				"text": "The Gantry Warden collapses into stillness atop the Crane Yard.",
				"portrait": _portrait_tex,
				"voice_pitch": 1.05,
			},
			{
				"speaker": SPEAKER_NAME,
				"text": "The rusted skyway lies open — rest in victory, or seek any guardians still waiting below.",
				"portrait": _portrait_tex,
				"voice_pitch": 1.06,
			},
		]

	if GameState.ember_shards >= GameState.MAX_EMBER_SHARDS:
		return [
			{
				"speaker": SPEAKER_NAME,
				"text": "The Rootmother's blight recedes. All four Ember Shards answer the call.",
				"portrait": _portrait_tex,
				"voice_pitch": 1.08,
			},
			{
				"speaker": SPEAKER_NAME,
				"text": "Light returns to Mosswake's fractured boughs, and the long slumber ends.",
				"portrait": _portrait_tex,
				"voice_pitch": 1.08,
			},
			{
				"speaker": SPEAKER_NAME,
				"text": "Your vigil is complete, little vessel. Dawn breaks above the Wake.",
				"portrait": _portrait_tex,
				"voice_pitch": 1.08,
			},
		]

	var missing: int = GameState.MAX_EMBER_SHARDS - GameState.ember_shards
	return [
		{
			"speaker": SPEAKER_NAME,
			"text": "The Rootmother's grip is broken, and the Heartroot breathes anew.",
			"portrait": _portrait_tex,
			"voice_pitch": 1.08,
		},
		{
			"speaker": SPEAKER_NAME,
			"text": "Though %d of %d Ember Shards remain scattered in the dark, the Flame remembers you." % [missing, GameState.MAX_EMBER_SHARDS],
			"portrait": _portrait_tex,
			"voice_pitch": 1.08,
		},
		{
			"speaker": SPEAKER_NAME,
			"text": "Rest in this awakening, or return to gather what still sleeps below.",
			"portrait": _portrait_tex,
			"voice_pitch": 1.08,
		},
	]


func _on_body_entered(body: Node2D) -> void:
	if not _active:
		return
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
		0.2
	).set_trans(Tween.TRANS_SINE)
	if not show_prompt:
		_prompt_tween.tween_callback(_hide_prompt_label)


func _hide_prompt_label() -> void:
	if _prompt_label != null and _player_in_range == null:
		_prompt_label.visible = false
