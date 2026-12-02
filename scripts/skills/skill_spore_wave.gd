class_name SkillSporeWave
extends Area2D
## Special Skill 1 ("Spore Wave"): piercing mint energy crescent launched ahead of the player.

@export_range(40.0, 500.0, 5.0) var speed: float = 190.0
@export_range(0.1, 3.0, 0.05) var lifetime: float = 0.72
@export_range(1, 20, 1) var damage: int = 2
@export_range(1, 10, 1) var max_pierce_hits: int = 3
@export var knockback_force: Vector2 = Vector2(130.0, -75.0)
@export_range(0.0, 8.0, 0.5) var cast_shake_strength: float = 1.5
@export_range(0.0, 0.5, 0.01) var cast_shake_duration: float = 0.08
@export_range(0.0, 0.15, 0.01) var hit_stop_duration: float = 0.03

var _direction: int = 1
var _timer: float = 0.0
var _hit_receivers: Array[Node] = []

@onready var _sprite: AnimatedSprite2D = $AnimatedSprite2D


func _ready() -> void:
	_timer = lifetime
	body_entered.connect(_on_target_entered)
	area_entered.connect(_on_target_entered)
	if _sprite != null:
		_sprite.play(&"dash_trail")
		_sprite.animation_finished.connect(_on_anim_finished)


func setup_skill(_caster: Node2D, facing_dir: int, _skill_data: SkillData) -> void:
	_direction = -1 if facing_dir < 0 else 1
	if _sprite != null:
		_sprite.flip_h = _direction < 0
	Juice.screen_shake(cast_shake_strength, cast_shake_duration)


func _physics_process(delta: float) -> void:
	global_position.x += float(_direction) * speed * delta
	_timer -= delta
	if _timer <= 0.0:
		queue_free()


func _on_anim_finished() -> void:
	if _sprite != null and is_inside_tree():
		_sprite.play(&"dash_trail")


func _on_target_entered(target: Node) -> void:
	if target is TileMap or target is TileMapLayer or target is StaticBody2D:
		queue_free()
		return

	var receiver: Node = _resolve_damage_receiver(target)
	if receiver == null or _hit_receivers.has(receiver):
		return

	_hit_receivers.append(receiver)
	var kb: Vector2 = Vector2(float(_direction) * knockback_force.x, knockback_force.y)
	receiver.call("take_damage", damage, kb, global_position)
	GameState.notify_combat_activity()
	Juice.hit_stop(hit_stop_duration)

	if _hit_receivers.size() >= max_pierce_hits:
		queue_free()


func _resolve_damage_receiver(target: Node) -> Node:
	if target == null or target.is_in_group(RoomManager.PLAYER_GROUP):
		return null
	if target.has_method("take_damage"):
		return target
	var parent_node: Node = target.get_parent()
	if parent_node != null and not parent_node.is_in_group(RoomManager.PLAYER_GROUP) and parent_node.has_method("take_damage"):
		return parent_node
	return null
