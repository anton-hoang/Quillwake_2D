class_name CinderWarden
extends CharacterBody2D
## Boss #2: The Cinder Warden — agile charger with a parry-counter stance.

enum State {
	IDLE,
	CHARGE_TELEGRAPH,
	CHARGE,
	PARRY_STANCE,
	COUNTER_SLASH,
	RECOVER,
	DEFEATED,
}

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
var _facing: int = -1
var _started: bool = false
var _player: Player = null

@onready var _visual: Node2D = $Visual
@onready var _body_poly: Polygon2D = $Visual/BodyPoly
@onready var _shield_poly: Polygon2D = $Visual/ShieldPoly
@onready var _hitbox: Area2D = $Hitbox
@onready var _anim_player: AnimationPlayer = $AnimationPlayer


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

	_setup_animations()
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
				velocity.x = _facing * charge_speed * (1.2 if GameState.challenge_mode_active else 1.0)
				_play_anim(&"charge")
		State.CHARGE:
			if is_on_wall() or _timer <= 0.0 or global_position.x <= arena_left_x or global_position.x >= arena_right_x:
				global_position.x = clampf(global_position.x, arena_left_x, arena_right_x)
				_state = State.RECOVER
				_timer = 0.55
				velocity.x = 0.0
				_play_anim(&"recover")
		State.PARRY_STANCE:
			velocity.x = 0.0
			_face_player()
			if _timer <= 0.0:
				if _shield_poly != null:
					_shield_poly.visible = false
				_state = State.RECOVER
				_timer = 0.4
				_play_anim(&"recover")
		State.COUNTER_SLASH:
			if _timer <= 0.0 or global_position.x <= arena_left_x or global_position.x >= arena_right_x:
				global_position.x = clampf(global_position.x, arena_left_x, arena_right_x)
				_state = State.RECOVER
				_timer = 0.5
				velocity.x = 0.0
				_play_anim(&"recover")
		State.RECOVER:
			velocity.x = move_toward(velocity.x, 0.0, 900.0 * delta)
			if _timer <= 0.0:
				_state = State.IDLE
				_timer = 0.45
				_play_anim(&"idle")

	move_and_slide()


func _pick_next_attack() -> void:
	var roll: float = randf()
	if roll < 0.62:
		_state = State.CHARGE_TELEGRAPH
		_timer = 0.45
		_play_anim(&"charge_telegraph")
	else:
		_state = State.PARRY_STANCE
		_timer = 0.95
		if _shield_poly != null:
			_shield_poly.visible = true
		_play_anim(&"parry_stance")


func _face_player() -> void:
	if _player == null:
		return
	_facing = -1 if _player.global_position.x < global_position.x else 1
	if _visual != null:
		_visual.scale.x = _facing


func take_damage(amount: int, _knockback: Vector2 = Vector2.ZERO, _source_pos: Vector2 = Vector2.ZERO) -> void:
	if _state == State.DEFEATED:
		return

	if _state == State.PARRY_STANCE:
		# Parry triggered! Counter-slash toward the player.
		if _shield_poly != null:
			_shield_poly.visible = false
		_state = State.COUNTER_SLASH
		_timer = 0.32
		_face_player()
		velocity.x = _facing * charge_speed * 1.15
		_play_anim(&"counter_slash")
		if Juice != null:
			Juice.camera_shake(4.0, 0.15)
		return

	current_hp = maxi(current_hp - amount, 0)
	EventBus.boss_health_changed.emit(boss_id, current_hp, max_hp)
	if Juice != null:
		Juice.camera_shake(2.5, 0.1)

	if current_hp <= 0:
		_defeat()


func _defeat() -> void:
	_state = State.DEFEATED
	velocity = Vector2.ZERO
	GameState.set_flag(&"cinder_warden_defeated", true)
	GameState.challenge_mode_unlocked = true
	GameState.add_moss_orbs(50)
	EventBus.boss_defeated.emit(boss_id)
	if Juice != null:
		Juice.camera_shake(6.0, 0.35)
	var tween := create_tween()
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
	if _anim_player != null and _anim_player.has_animation(anim_name):
		_anim_player.play(anim_name)


func _setup_animations() -> void:
	if _anim_player == null:
		return
	var lib := AnimationLibrary.new()

	# 1. Idle: subtle breathing bob
	var idle := Animation.new()
	idle.length = 1.2
	idle.loop_mode = Animation.LOOP_LINEAR
	var t_idle_scale := idle.add_track(Animation.TYPE_VALUE)
	idle.track_set_path(t_idle_scale, NodePath("Visual:scale:y"))
	idle.track_insert_key(t_idle_scale, 0.0, 1.0)
	idle.track_insert_key(t_idle_scale, 0.6, 1.05)
	idle.track_insert_key(t_idle_scale, 1.2, 1.0)
	lib.add_animation(&"idle", idle)

	# 2. Charge Telegraph: crouch & glow
	var tele := Animation.new()
	tele.length = 0.45
	var t_tele_rot := tele.add_track(Animation.TYPE_VALUE)
	tele.track_set_path(t_tele_rot, NodePath("Visual:rotation"))
	tele.track_insert_key(t_tele_rot, 0.0, 0.0)
	tele.track_insert_key(t_tele_rot, 0.45, -0.14)
	var t_tele_col := tele.add_track(Animation.TYPE_VALUE)
	tele.track_set_path(t_tele_col, NodePath("Visual/ChestCore:color"))
	tele.track_insert_key(t_tele_col, 0.0, Color(1.0, 0.45, 0.12, 1))
	tele.track_insert_key(t_tele_col, 0.45, Color(1.0, 0.85, 0.3, 1))
	lib.add_animation(&"charge_telegraph", tele)

	# 3. Charge: aggressive forward lean
	var charge := Animation.new()
	charge.length = 0.3
	var t_chg_rot := charge.add_track(Animation.TYPE_VALUE)
	charge.track_set_path(t_chg_rot, NodePath("Visual:rotation"))
	charge.track_insert_key(t_chg_rot, 0.0, -0.14)
	charge.track_insert_key(t_chg_rot, 0.12, 0.16)
	var t_chg_col := charge.add_track(Animation.TYPE_VALUE)
	charge.track_set_path(t_chg_col, NodePath("Visual/ChestCore:color"))
	charge.track_insert_key(t_chg_col, 0.0, Color(1.0, 0.35, 0.12, 1))
	lib.add_animation(&"charge", charge)

	# 4. Parry Stance: upright brace + shield pulse
	var parry := Animation.new()
	parry.length = 0.5
	parry.loop_mode = Animation.LOOP_LINEAR
	var t_parry_rot := parry.add_track(Animation.TYPE_VALUE)
	parry.track_set_path(t_parry_rot, NodePath("Visual:rotation"))
	parry.track_insert_key(t_parry_rot, 0.0, 0.0)
	var t_parry_shield := parry.add_track(Animation.TYPE_VALUE)
	parry.track_set_path(t_parry_shield, NodePath("Visual/ShieldPoly:scale"))
	parry.track_insert_key(t_parry_shield, 0.0, Vector2(1.0, 1.0))
	parry.track_insert_key(t_parry_shield, 0.25, Vector2(1.15, 1.08))
	parry.track_insert_key(t_parry_shield, 0.5, Vector2(1.0, 1.0))
	lib.add_animation(&"parry_stance", parry)

	# 5. Counter Slash: fast lunge
	var counter := Animation.new()
	counter.length = 0.32
	var t_cnt_rot := counter.add_track(Animation.TYPE_VALUE)
	counter.track_set_path(t_cnt_rot, NodePath("Visual:rotation"))
	counter.track_insert_key(t_cnt_rot, 0.0, -0.1)
	counter.track_insert_key(t_cnt_rot, 0.15, 0.2)
	var t_cnt_col := counter.add_track(Animation.TYPE_VALUE)
	counter.track_set_path(t_cnt_col, NodePath("Visual/ChestCore:color"))
	counter.track_insert_key(t_cnt_col, 0.0, Color(1.0, 0.25, 0.1, 1))
	lib.add_animation(&"counter_slash", counter)

	# 6. Recover: return to neutral
	var rec := Animation.new()
	rec.length = 0.4
	var t_rec_rot := rec.add_track(Animation.TYPE_VALUE)
	rec.track_set_path(t_rec_rot, NodePath("Visual:rotation"))
	rec.track_insert_key(t_rec_rot, 0.0, 0.12)
	rec.track_insert_key(t_rec_rot, 0.4, 0.0)
	var t_rec_col := rec.add_track(Animation.TYPE_VALUE)
	rec.track_set_path(t_rec_col, NodePath("Visual/ChestCore:color"))
	rec.track_insert_key(t_rec_col, 0.0, Color(1.0, 0.45, 0.12, 1))
	lib.add_animation(&"recover", rec)

	_anim_player.add_animation_library(&"", lib)
