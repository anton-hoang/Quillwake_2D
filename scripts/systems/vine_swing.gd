class_name VineSwing
extends Node2D
## Hangable canopy vine that lets the player swing across wide chasms.

## Length of the vine from anchor to grab point in pixels.
@export_range(60.0, 260.0, 8.0) var vine_length: float = 136.0
## Maximum swing angle in degrees.
@export_range(20.0, 80.0, 5.0) var max_angle_deg: float = 55.0
## Horizontal pump acceleration while swinging.
@export var pump_acceleration: float = 6.5
## Cooldown in seconds before the same vine can be grabbed again after release.
@export var regrab_cooldown: float = 0.35

var _angle: float = 0.0
var _angular_velocity: float = 0.0
var _attached_player: Player = null
var _player_in_zone: Player = null
var _cooldown: float = 0.0

@onready var _line: Line2D = $VineLine
@onready var _grab_area: Area2D = $GrabArea
@onready var _tip_visual: Node2D = $GrabArea/TipVisual


func _ready() -> void:
	if _grab_area != null:
		_grab_area.collision_layer = 0
		_grab_area.collision_mask = 2
		_grab_area.body_entered.connect(_on_grab_area_body_entered)
		_grab_area.body_exited.connect(_on_grab_area_body_exited)
	_update_vine_visual()


func _physics_process(delta: float) -> void:
	if _cooldown > 0.0:
		_cooldown = maxf(_cooldown - delta, 0.0)

	if _attached_player != null:
		if not is_instance_valid(_attached_player):
			_attached_player = null
			return

		var input_x: float = Input.get_axis(&"move_left", &"move_right")
		var gravity_restore: float = -18.0 * sin(_angle)
		_angular_velocity += (gravity_restore + input_x * pump_acceleration) * delta
		_angular_velocity *= 0.992
		_angle = clampf(_angle + _angular_velocity * delta, -deg_to_rad(max_angle_deg), deg_to_rad(max_angle_deg))

		_update_vine_visual()
		_attached_player.global_position = _grab_area.global_position
		_attached_player.velocity = Vector2.ZERO

		if Input.is_action_just_pressed(&"jump"):
			_release_player(true)
		elif Input.is_action_just_pressed(&"interact"):
			_release_player(false)
	else:
		# Gentle idle sway when unoccupied.
		var gravity_restore: float = -12.0 * sin(_angle)
		_angular_velocity += gravity_restore * delta
		_angular_velocity *= 0.97
		_angle += _angular_velocity * delta
		_update_vine_visual()

		if _player_in_zone != null and _cooldown <= 0.0:
			if not _player_in_zone.is_on_floor() and (Input.is_action_just_pressed(&"jump") or Input.is_action_just_pressed(&"interact")):
				_attach_player(_player_in_zone)


func _attach_player(player: Player) -> void:
	_attached_player = player
	# Convert player's incoming horizontal velocity into initial angular velocity.
	_angular_velocity = clampf(player.velocity.x / maxf(vine_length, 1.0), -3.5, 3.5)
	player.velocity = Vector2.ZERO
	player.set_physics_process(false)
	if Juice != null:
		Juice.camera_shake(1.5, 0.08)


func _release_player(with_jump_boost: bool) -> void:
	if _attached_player == null:
		return
	var player := _attached_player
	_attached_player = null
	_cooldown = regrab_cooldown
	player.set_physics_process(true)
	var tangential_speed: float = _angular_velocity * vine_length * 1.25
	if with_jump_boost:
		player.velocity = Vector2(tangential_speed, -440.0)
	else:
		player.velocity = Vector2(tangential_speed * 0.7, 40.0)


func _update_vine_visual() -> void:
	var tip_offset := Vector2(sin(_angle), cos(_angle)) * vine_length
	if _grab_area != null:
		_grab_area.position = tip_offset
	if _line != null:
		var mid := tip_offset * 0.5 + Vector2(sin(_angle) * -6.0, 0.0)
		_line.points = PackedVector2Array([Vector2.ZERO, mid, tip_offset])
	if _tip_visual != null:
		_tip_visual.rotation = -_angle


func _on_grab_area_body_entered(body: Node2D) -> void:
	if body is Player:
		_player_in_zone = body as Player


func _on_grab_area_body_exited(body: Node2D) -> void:
	if body == _player_in_zone:
		_player_in_zone = null
