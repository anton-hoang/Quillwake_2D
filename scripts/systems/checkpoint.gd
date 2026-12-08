class_name Checkpoint
extends Area2D
## Interactable lantern/bench checkpoint that heals the player, saves, and sets respawn.
##
## Automatically joins RoomManager's `"spawn_points"` group under `spawn_id` so the
## player respawns directly at this lantern without needing a separate Marker2D.

## Spawn identifier used by RoomManager when respawning at this checkpoint.
@export var spawn_id: StringName = &"checkpoint"
## Facing direction applied when respawning at this checkpoint (-1 = left, 1 = right).
@export_enum("Left:-1", "Right:1") var facing_direction: int = 1
## Save slot to write (`0` uses `SaveManager.active_slot`; `1..3` forces that slot).
@export_range(0, 3, 1) var save_slot: int = 0
## Prompt displayed above the lantern while the player is inside the interact area.
@export var prompt_text: String = "[E] Rest & Save  |  [C] Charms"
## Duration of the soft fade-in / fade-out when the player approaches or leaves.
@export_range(0.05, 1.0, 0.01) var prompt_fade_duration: float = 0.22

const REGION_DORMANT: Rect2 = Rect2(0.0, 0.0, 32.0, 48.0)
const REGION_LIT: Rect2 = Rect2(32.0, 0.0, 32.0, 48.0)

var _player_in_range: Player = null
var _feedback_timer: float = 0.0
var _prompt_tween: Tween = null
var _charm_menu: CharmMenu = null

@onready var _sprite: Sprite2D = $CheckpointSprite
@onready var _lantern_light: LampFlicker = $LanternLight
@onready var _prompt_label: Label = $PromptLabel


func _ready() -> void:
	collision_layer = 64 # Layer 7: interactable
	collision_mask = 2   # Layer 2: player

	if not is_in_group(RoomManager.SPAWN_POINT_GROUP):
		add_to_group(RoomManager.SPAWN_POINT_GROUP)

	body_entered.connect(_on_body_entered)
	body_exited.connect(_on_body_exited)
	EventBus.checkpoint_activated.connect(_on_checkpoint_activated)

	if _prompt_label != null:
		_prompt_label.text = prompt_text
		_prompt_label.modulate.a = 0.0
		_prompt_label.visible = false

	_refresh_lit_state()


func _process(delta: float) -> void:
	if _feedback_timer > 0.0:
		_feedback_timer -= delta
		if _feedback_timer <= 0.0 and _prompt_label != null:
			_prompt_label.text = prompt_text
			_fade_prompt(_player_in_range != null)

	if _player_in_range != null and Input.is_action_just_pressed(&"interact"):
		_activate_checkpoint()
	elif _player_in_range != null and Input.is_key_pressed(KEY_C):
		_open_charm_menu()


## Allows RoomManager to read spawn facing direction directly from this Checkpoint.
func get_facing_direction() -> int:
	return facing_direction


func _activate_checkpoint() -> void:
	if _player_in_range == null or RoomManager.is_transitioning:
		return

	# 1. Heal player to full masks and refill energy.
	_player_in_range.heal(maxi(GameState.max_hp, _player_in_range.stats.max_health))
	GameState.refill_energy()

	# 2. Set active checkpoint in GameState.
	var current_scene: Node = get_tree().current_scene
	var room_path: String = current_scene.scene_file_path if current_scene != null else GameState.current_room
	if room_path.is_empty():
		room_path = GameState.current_room
	GameState.set_checkpoint(room_path, spawn_id)

	# 3. Persist GameState to user://save.json.
	var target_slot: int = save_slot if save_slot > 0 else SaveManager.active_slot
	var saved_ok: bool = SaveManager.save_game(target_slot)

	_refresh_lit_state()
	_spawn_save_vfx()
	if _prompt_label != null:
		_prompt_label.text = "Rested & Saved! (Slot %d)" % target_slot if saved_ok else "Rested (Save Failed)"
		_fade_prompt(true)
		_feedback_timer = 1.6


func _spawn_save_vfx() -> void:
	var host: Node = get_parent()
	if host == null:
		return
	Juice.spawn_ring_burst(host, global_position + Vector2(0.0, -2.0), Color(0.56, 0.98, 0.80, 0.92), 6.0, 28.0, 0.35, 0.38)
	Juice.flash_screen(Color(0.56, 0.98, 0.80, 1.0), 0.14, 0.24)
	Juice.screen_shake(1.2, 0.12)

	var burst: CPUParticles2D = CPUParticles2D.new()
	burst.global_position = global_position + Vector2(0.0, -16.0)
	burst.z_index = 20
	burst.emitting = false
	burst.one_shot = true
	burst.explosiveness = 0.72
	burst.amount = 18
	burst.lifetime = 0.75
	burst.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
	burst.emission_rect_extents = Vector2(12.0, 16.0)
	burst.direction = Vector2(0.0, -1.0)
	burst.spread = 18.0
	burst.gravity = Vector2(0.0, -22.0)
	burst.initial_velocity_min = 24.0
	burst.initial_velocity_max = 58.0
	burst.scale_amount_min = 1.5
	burst.scale_amount_max = 3.0
	burst.color = Color(0.58, 1.0, 0.82, 0.92)
	host.add_child(burst)
	burst.emitting = true
	burst.finished.connect(burst.queue_free)


func _refresh_lit_state() -> void:
	var current_scene: Node = get_tree().current_scene
	var room_path: String = current_scene.scene_file_path if current_scene != null else ""
	var is_active: bool = (
		GameState.checkpoint_room == room_path
		and GameState.checkpoint_spawn_id == spawn_id
	)
	if _sprite != null:
		_sprite.region_rect = REGION_LIT if is_active else REGION_DORMANT
	if _lantern_light != null:
		_lantern_light.base_energy = 0.88 if is_active else 0.52


func _on_checkpoint_activated(_room_path: String, _spawn_point_id: StringName) -> void:
	_refresh_lit_state()


func _on_body_entered(body: Node2D) -> void:
	if body is Player:
		_player_in_range = body as Player
		if _prompt_label != null and _feedback_timer <= 0.0:
			_prompt_label.text = prompt_text
			_fade_prompt(true)


func _on_body_exited(body: Node2D) -> void:
	if body == _player_in_range:
		_player_in_range = null
		if _prompt_label != null and _feedback_timer <= 0.0:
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
	).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT if show_prompt else Tween.EASE_IN)
	if not show_prompt:
		_prompt_tween.tween_callback(_hide_prompt_label)


func _hide_prompt_label() -> void:
	if _prompt_label != null:
		_prompt_label.visible = false


func _open_charm_menu() -> void:
	if _charm_menu == null:
		var packed: PackedScene = load("res://scenes/ui/CharmMenu.tscn") as PackedScene
		if packed != null:
			_charm_menu = packed.instantiate() as CharmMenu
			add_child(_charm_menu)
	if _charm_menu != null and not _charm_menu.visible:
		_charm_menu.open_menu()
