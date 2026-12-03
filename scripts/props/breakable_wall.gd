class_name BreakableWall
extends StaticBody2D
## Cracked secret wall that shatters after a few melee or skill hits, revealing hidden alcoves.

@export var wall_id: StringName = &"secret_wall_01"
@export_range(1, 10, 1) var max_hits: int = 3
@export var hit_sfx: AudioStream = null
@export var break_sfx: AudioStream = null

const DEFAULT_HIT_SFX: String = "res://assets/audio/sfx/sfx_shield_block.wav"
const DEFAULT_BREAK_SFX: String = "res://assets/audio/sfx/sfx_shield_break.wav"

var _hits_remaining: int = 3
var _base_visual_pos: Vector2 = Vector2.ZERO

@onready var _visual: Node2D = $Visual
@onready var _crack_overlay: ColorRect = $Visual/CrackOverlay


func _ready() -> void:
	collision_layer = 1 # Layer 1: world
	collision_mask = 0
	_hits_remaining = max_hits
	if _visual != null:
		_base_visual_pos = _visual.position

	if hit_sfx == null and ResourceLoader.exists(DEFAULT_HIT_SFX):
		hit_sfx = load(DEFAULT_HIT_SFX) as AudioStream
	if break_sfx == null and ResourceLoader.exists(DEFAULT_BREAK_SFX):
		break_sfx = load(DEFAULT_BREAK_SFX) as AudioStream

	var flag_key: StringName = _get_flag_key()
	if not String(wall_id).is_empty() and GameState.get_flag(flag_key):
		queue_free()
		return

	var hurtbox: Area2D = get_node_or_null("Hurtbox") as Area2D
	if hurtbox != null:
		hurtbox.collision_layer = 4 # Layer 3: enemy (hittable by player melee & skills)
		hurtbox.collision_mask = 8  # Layer 4: player_hitbox


func take_damage(amount: int, _knockback: Vector2 = Vector2.ZERO, _source_position: Vector2 = Vector2.ZERO) -> void:
	if amount <= 0 or _hits_remaining <= 0:
		return

	_hits_remaining = maxi(_hits_remaining - amount, 0)
	_spawn_rubble(6 if _hits_remaining > 0 else 18)

	if _hits_remaining <= 0:
		_play_sfx(break_sfx, 0.0)
		Juice.hit_stop(0.05)
		Juice.screen_shake(3.0, 0.20)
		if not String(wall_id).is_empty():
			GameState.set_flag(_get_flag_key(), true)
			if SaveManager != null:
				SaveManager.save_game(SaveManager.active_slot)
		queue_free()
	else:
		_play_sfx(hit_sfx, -2.0)
		Juice.screen_shake(1.4, 0.10)
		if _crack_overlay != null:
			_crack_overlay.color.a = minf(_crack_overlay.color.a + 0.28, 0.95)
		if _visual != null:
			var t: Tween = create_tween()
			t.tween_property(_visual, "position:x", _base_visual_pos.x + 2.0, 0.03)
			t.tween_property(_visual, "position:x", _base_visual_pos.x - 2.0, 0.04)
			t.tween_property(_visual, "position:x", _base_visual_pos.x, 0.03)


func _get_flag_key() -> StringName:
	return StringName("breakable_wall_" + String(wall_id))


func _play_sfx(stream: AudioStream, volume_db: float) -> void:
	if stream == null:
		return
	var host: Node = get_parent() if get_parent() != null else self
	var p: AudioStreamPlayer2D = AudioStreamPlayer2D.new()
	p.stream = stream
	p.volume_db = volume_db
	p.global_position = global_position
	host.add_child(p)
	p.finished.connect(p.queue_free)
	p.play()


func _spawn_rubble(count: int) -> void:
	var host: Node = get_parent()
	if host == null:
		return
	var burst: CPUParticles2D = CPUParticles2D.new()
	burst.global_position = global_position
	burst.emitting = false
	burst.one_shot = true
	burst.explosiveness = 0.95
	burst.amount = count
	burst.lifetime = 0.50
	burst.spread = 170.0
	burst.initial_velocity_min = 45.0
	burst.initial_velocity_max = 125.0
	burst.gravity = Vector2(0.0, 320.0)
	burst.scale_amount_min = 2.0
	burst.scale_amount_max = 4.0
	burst.color = Color(0.42, 0.40, 0.36, 1.0)
	host.add_child(burst)
	burst.emitting = true
	burst.finished.connect(burst.queue_free)
