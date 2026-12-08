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
@export var charge_speed: float = 520.0
@export var gravity: float = 1200.0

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
		_hitbox.collision_layer = 0
		_hitbox.collision_mask = 2
		_hitbox.body_entered.connect(_on_hitbox_body_entered)

	call_deferred("_start_encounter")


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
				if _body_poly != null:
					_body_poly.color = Color(0.95, 0.35, 0.15, 1)
		State.CHARGE:
			if is_on_wall() or _timer <= 0.0:
				_state = State.RECOVER
				_timer = 0.55
				velocity.x = 0.0
				if _body_poly != null:
					_body_poly.color = Color(0.55, 0.22, 0.16, 1)
		State.PARRY_STANCE:
			velocity.x = 0.0
			_face_player()
			if _timer <= 0.0:
				if _shield_poly != null:
					_shield_poly.visible = false
				_state = State.RECOVER
				_timer = 0.4
		State.COUNTER_SLASH:
			if _timer <= 0.0:
				_state = State.RECOVER
				_timer = 0.5
				velocity.x = 0.0
				if _body_poly != null:
					_body_poly.color = Color(0.55, 0.22, 0.16, 1)
		State.RECOVER:
			velocity.x = move_toward(velocity.x, 0.0, 900.0 * delta)
			if _timer <= 0.0:
				_state = State.IDLE
				_timer = 0.45

	move_and_slide()


func _pick_next_attack() -> void:
	var roll: float = randf()
	if roll < 0.62:
		_state = State.CHARGE_TELEGRAPH
		_timer = 0.45
		if _body_poly != null:
			_body_poly.color = Color(1.0, 0.65, 0.2, 1)
	else:
		_state = State.PARRY_STANCE
		_timer = 0.95
		if _shield_poly != null:
			_shield_poly.visible = true


func _face_player() -> void:
	if _player == null:
		return
	_facing = -1 if _player.global_position.x < global_position.x else 1
	if _visual != null:
		_visual.scale.x = _facing


func take_damage(amount: int, _source_pos: Vector2 = Vector2.ZERO) -> void:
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
		if _body_poly != null:
			_body_poly.color = Color(1.0, 0.2, 0.1, 1)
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
