class_name CinderWarden
extends CharacterBody2D
## Boss #2: The Cinder Warden — agile pixel-art Stag Knight with charge, parry-counter, and ember VFX.

enum State {
	IDLE,
	CHARGE_TELEGRAPH,
	CHARGE,
	PARRY_STANCE,
	COUNTER_SLASH,
	RECOVER,
	DEFEATED,
}

const VFX_BURST_SCENE: PackedScene = preload("res://scenes/props/VfxBurst.tscn")

@export var boss_id: StringName = &"cinder_warden"
@export var boss_name: String = "The Cinder Warden"
@export var base_max_hp: int = 26
@export var charge_speed: float = 340.0
@export var gravity: float = 1200.0
@export var arena_left_x: float = 48.0
@export var arena_right_x: float = 560.0

var max_hp: int = 26
var current_hp: int = 26
var _state: State = State.IDLE
var _timer: float = 0.8
var _trail_timer: float = 0.0
var _facing: int = -1
var _started: bool = false
var _player: Player = null

@onready var _sprite: AnimatedSprite2D = $Sprite
@onready var _aura_particles: CPUParticles2D = $EmberAuraParticles
@onready var _burst_particles: CPUParticles2D = $BurstParticles
@onready var _core_light: PointLight2D = $CoreLight
@onready var _hitbox: Area2D = $Hitbox


func _ready() -> void:
	add_to_group(&"enemies")
	add_to_group(&"bosses")
	collision_layer = 4
	collision_mask = 1

	if GameState.get_flag(&"cinder_warden_defeated") and not GameState.challenge_mode_active:
		queue_free()
		return

	max_hp = base_max_hp + (10 if GameState.challenge_mode_active else 0)
	current_hp = max_hp

	if _hitbox != null:
		_hitbox.collision_layer = 16
		_hitbox.collision_mask = 2
		_hitbox.body_entered.connect(_on_hitbox_body_entered)

	_play_anim(&"idle")
	EventBus.room_entered.connect(_on_room_entered, CONNECT_ONE_SHOT)
	call_deferred("_check_player_ready")


func _on_room_entered(_room_path: String, _spawn_id: StringName) -> void:
	_start_encounter()


func _check_player_ready() -> void:
	await get_tree().process_frame
	if not _started and get_tree().get_first_node_in_group(RoomManager.PLAYER_GROUP) != null:
		_start_encounter()


func _start_encounter() -> void:
	if _started:
		return
	_started = true
	_player = get_tree().get_first_node_in_group(RoomManager.PLAYER_GROUP) as Player
	EventBus.boss_started.emit(boss_id, boss_name, max_hp)


func _physics_process(delta: float) -> void:
	if _state == State.DEFEATED:
		return

	if not is_on_floor():
		velocity.y += gravity * delta

	if _player == null or not is_instance_valid(_player):
		_player = get_tree().get_first_node_in_group(RoomManager.PLAYER_GROUP) as Player

	_timer -= delta
	match _state:
		State.IDLE:
			velocity.x = move_toward(velocity.x, 0.0, 900.0 * delta)
			_face_player()
			if _timer <= 0.0:
				_pick_next_attack()
		State.CHARGE_TELEGRAPH:
			velocity.x = 0.0
			_face_player()
			if _timer <= 0.0:
				_state = State.CHARGE
				_timer = 0.55
				_trail_timer = 0.0
				velocity.x = _facing * charge_speed * (1.2 if GameState.challenge_mode_active else 1.0)
				_play_anim(&"charge")
				_spawn_vfx(&"dust_puff", global_position + Vector2(-_facing * 12.0, -6.0), _facing < 0, Color(1.0, 0.65, 0.35, 1.0))
				_trigger_burst(Color(1.0, 0.55, 0.15, 1.0))
		State.CHARGE:
			_trail_timer -= delta
			if _trail_timer <= 0.0:
				_trail_timer = 0.09
				_spawn_vfx(&"dash_trail", global_position + Vector2(-_facing * 14.0, -22.0), _facing < 0, Color(1.0, 0.45, 0.15, 0.85))
			if is_on_wall() or _timer <= 0.0 or global_position.x <= arena_left_x or global_position.x >= arena_right_x:
				global_position.x = clampf(global_position.x, arena_left_x, arena_right_x)
				_state = State.RECOVER
				_timer = 0.5
				velocity.x = 0.0
				_play_anim(&"idle")
		State.PARRY_STANCE:
			velocity.x = 0.0
			_face_player()
			if _timer <= 0.0:
				_state = State.RECOVER
				_timer = 0.4
				_play_anim(&"idle")
		State.COUNTER_SLASH:
			if _timer <= 0.0 or global_position.x <= arena_left_x or global_position.x >= arena_right_x:
				global_position.x = clampf(global_position.x, arena_left_x, arena_right_x)
				_state = State.RECOVER
				_timer = 0.45
				velocity.x = 0.0
				_play_anim(&"idle")
		State.RECOVER:
			velocity.x = move_toward(velocity.x, 0.0, 900.0 * delta)
			if _timer <= 0.0:
				_state = State.IDLE
				_timer = 0.42
				_play_anim(&"idle")

	move_and_slide()


func _pick_next_attack() -> void:
	var roll: float = randf()
	if roll < 0.62:
		_state = State.CHARGE_TELEGRAPH
		_timer = 0.45
		_play_anim(&"charge_telegraph")
		_trigger_burst(Color(1.0, 0.82, 0.3, 1.0))
	else:
		_state = State.PARRY_STANCE
		_timer = 0.95
		_play_anim(&"parry_stance")
		_spawn_vfx(&"hit_spark", global_position + Vector2(_facing * 14.0, -26.0), _facing < 0, Color(1.0, 0.8, 0.3, 1.0))


func _face_player() -> void:
	if _player == null:
		return
	_facing = -1 if _player.global_position.x < global_position.x else 1
	if _sprite != null:
		_sprite.flip_h = (_facing < 0)


func take_damage(amount: int, _knockback: Vector2 = Vector2.ZERO, _source_pos: Vector2 = Vector2.ZERO) -> void:
	if _state == State.DEFEATED:
		return

	if _state == State.PARRY_STANCE:
		_state = State.COUNTER_SLASH
		_timer = 0.34
		_face_player()
		velocity.x = _facing * charge_speed * 1.15
		_play_anim(&"counter_slash")
		_spawn_vfx(&"hit_spark", global_position + Vector2(_facing * 16.0, -24.0), _facing < 0, Color(1.0, 0.88, 0.35, 1.0), Vector2(1.4, 1.4))
		_spawn_vfx(&"sword_slash", global_position + Vector2(_facing * 24.0, -24.0), _facing < 0, Color(1.0, 0.5, 0.15, 1.0), Vector2(1.3, 1.3))
		_trigger_burst(Color(1.0, 0.72, 0.25, 1.0))
		if Juice != null:
			Juice.camera_shake(4.5, 0.16)
		return

	current_hp = maxi(current_hp - amount, 0)
	EventBus.boss_health_changed.emit(boss_id, current_hp, max_hp)
	_flash_hit()
	_spawn_vfx(&"hit_spark", global_position + Vector2(0.0, -26.0), _facing < 0, Color(1.0, 0.65, 0.25, 1.0))
	if Juice != null:
		Juice.camera_shake(2.5, 0.1)

	if current_hp <= 0:
		_defeat()


func _defeat() -> void:
	_state = State.DEFEATED
	velocity = Vector2.ZERO
	_play_anim(&"defeated")
	if _aura_particles != null:
		_aura_particles.emitting = false
	if _core_light != null:
		_core_light.energy = 0.2
	_spawn_vfx(&"spore_burst", global_position + Vector2(0.0, -26.0), false, Color(1.0, 0.55, 0.18, 1.0), Vector2(1.6, 1.6))
	_trigger_burst(Color(1.0, 0.6, 0.2, 1.0))
	GameState.set_flag(&"cinder_warden_defeated", true)
	GameState.challenge_mode_unlocked = true
	GameState.add_moss_orbs(50)
	EventBus.boss_defeated.emit(boss_id)
	if Juice != null:
		Juice.camera_shake(6.0, 0.35)
	var tween := create_tween()
	tween.tween_interval(0.55)
	tween.tween_property(self, "modulate:a", 0.0, 0.6)
	tween.tween_callback(queue_free)


func _on_hitbox_body_entered(body: Node2D) -> void:
	if _state == State.DEFEATED:
		return
	if body is Player:
		var dmg: int = 2 if GameState.challenge_mode_active else 1
		if body.has_method("take_damage"):
			body.take_damage(dmg, global_position)


func _play_anim(anim_name: StringName) -> void:
	if _sprite != null and _sprite.sprite_frames != null and _sprite.sprite_frames.has_animation(anim_name):
		_sprite.play(anim_name)


func _flash_hit() -> void:
	if _sprite == null:
		return
	_sprite.modulate = Color(2.2, 1.3, 0.85, 1.0)
	var tween := create_tween()
	tween.tween_property(_sprite, "modulate", Color.WHITE, 0.12)


func _trigger_burst(col: Color) -> void:
	if _burst_particles == null:
		return
	_burst_particles.color = col
	_burst_particles.restart()
	_burst_particles.emitting = true


func _spawn_vfx(anim_name: StringName, pos: Vector2, flip_h: bool = false, tint: Color = Color.WHITE, effect_scale: Vector2 = Vector2.ONE) -> void:
	if VFX_BURST_SCENE == null:
		return
	var parent_node: Node = get_parent() if get_parent() != null else get_tree().current_scene
	if parent_node == null:
		return
	var vfx: VfxBurst = VFX_BURST_SCENE.instantiate() as VfxBurst
	if vfx == null:
		return
	vfx.global_position = pos
	vfx.modulate = tint
	parent_node.add_child(vfx)
	vfx.setup(anim_name, flip_h, effect_scale)
