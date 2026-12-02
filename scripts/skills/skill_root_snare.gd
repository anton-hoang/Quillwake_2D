class_name SkillRootSnare
extends Area2D
## Special Skill 3 ("Root Snare"): erupts jagged roots from the ground ahead of the player.

@export_range(12.0, 96.0, 2.0) var forward_offset: float = 28.0
@export_range(1, 20, 1) var damage: int = 3
@export var knockback_force: Vector2 = Vector2(70.0, -175.0)
@export_range(0.0, 0.3, 0.01) var active_delay: float = 0.06
@export_range(0.05, 0.6, 0.01) var active_duration: float = 0.24
@export_range(0.0, 8.0, 0.5) var shake_strength: float = 2.5
@export_range(0.0, 0.4, 0.01) var shake_duration: float = 0.14
@export_range(0.0, 0.15, 0.01) var hit_stop_duration: float = 0.04

var _direction: int = 1
var _hit_receivers: Array[Node] = []

@onready var _sprite: AnimatedSprite2D = $AnimatedSprite2D
@onready var _shape: CollisionShape2D = $CollisionShape2D


func _ready() -> void:
	body_entered.connect(_on_target_entered)
	area_entered.connect(_on_target_entered)
	_set_hitbox_active(false)
	if _sprite != null:
		_sprite.play(&"root_spike_eruption")
		_sprite.animation_finished.connect(queue_free)
	_run_eruption_sequence()


func setup_skill(caster: Node2D, facing_dir: int, _skill_data: SkillData) -> void:
	_direction = -1 if facing_dir < 0 else 1
	if caster != null:
		global_position = (caster.global_position + Vector2(float(_direction) * forward_offset, 0.0)).round()
	if _sprite != null:
		_sprite.flip_h = _direction < 0
	Juice.screen_shake(shake_strength, shake_duration)


func _run_eruption_sequence() -> void:
	if active_delay > 0.0:
		await get_tree().create_timer(active_delay).timeout
	if not is_inside_tree():
		return
	_set_hitbox_active(true)
	await get_tree().create_timer(active_duration).timeout
	if not is_inside_tree():
		return
	_set_hitbox_active(false)


func _set_hitbox_active(active: bool) -> void:
	set_deferred(&"monitoring", active)
	if _shape != null:
		_shape.set_deferred(&"disabled", not active)


func _on_target_entered(target: Node) -> void:
	var receiver: Node = _resolve_damage_receiver(target)
	if receiver == null or _hit_receivers.has(receiver):
		return

	_hit_receivers.append(receiver)
	var kb: Vector2 = Vector2(float(_direction) * knockback_force.x, knockback_force.y)
	receiver.call("take_damage", damage, kb, global_position)
	GameState.notify_combat_activity()
	Juice.hit_stop(hit_stop_duration)


func _resolve_damage_receiver(target: Node) -> Node:
	if target == null or target.is_in_group(RoomManager.PLAYER_GROUP):
		return null
	if target.has_method("take_damage"):
		return target
	var parent_node: Node = target.get_parent()
	if parent_node != null and not parent_node.is_in_group(RoomManager.PLAYER_GROUP) and parent_node.has_method("take_damage"):
		return parent_node
	return null
