class_name EnemySporeProjectile
extends Area2D
## Slow glowing spore projectile fired by Spore Drifters and The Rootmother.

@export var damage: int = 1
@export var speed: float = 82.0
@export var lifetime: float = 4.5
## Optional gentle homing turn rate in radians/sec (0.0 = straight line).
@export var homing_strength: float = 0.0

var direction: Vector2 = Vector2.LEFT
var _age: float = 0.0
var _target: Node2D = null


func _ready() -> void:
	collision_layer = 16 # Layer 5: enemy_hitbox
	collision_mask = 3   # Layer 1 (world) + Layer 2 (player)
	body_entered.connect(_on_body_entered)


func _physics_process(delta: float) -> void:
	_age += delta
	if _age >= lifetime:
		queue_free()
		return

	if homing_strength > 0.0:
		_steer_toward_player(delta)

	global_position += direction.normalized() * speed * delta


## Initializes travel direction and optional speed/homing overrides.
func launch(dir: Vector2, custom_speed: float = -1.0, custom_homing: float = -1.0) -> void:
	direction = dir.normalized() if not dir.is_zero_approx() else Vector2.LEFT
	if custom_speed > 0.0:
		speed = custom_speed
	if custom_homing >= 0.0:
		homing_strength = custom_homing


func _steer_toward_player(delta: float) -> void:
	if _target == null or not is_instance_valid(_target):
		var players: Array[Node] = get_tree().get_nodes_in_group(RoomManager.PLAYER_GROUP)
		if not players.is_empty() and players[0] is Node2D:
			_target = players[0] as Node2D
	if _target == null:
		return

	var desired: Vector2 = (_target.global_position + Vector2(0.0, -8.0) - global_position).normalized()
	if not desired.is_zero_approx():
		direction = direction.lerp(desired, clampf(homing_strength * delta, 0.0, 1.0)).normalized()


func _on_body_entered(body: Node2D) -> void:
	if body is Player:
		(body as Player).take_damage(damage, global_position)
	queue_free()
