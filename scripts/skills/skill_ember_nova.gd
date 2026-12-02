class_name SkillEmberNova
extends Area2D
## Special Skill 4 ("Ember Nova"): 360-degree amber shockwave blasting surrounding enemies.

@export_range(1, 25, 1) var damage: int = 4
@export_range(50.0, 360.0, 10.0) var radial_knockback_x: float = 190.0
@export_range(-260.0, -40.0, 10.0) var radial_knockback_y: float = -135.0
@export_range(0.05, 0.5, 0.01) var active_duration: float = 0.16
@export_range(0.0, 0.15, 0.01) var hit_stop_duration: float = 0.05
@export_range(0.0, 10.0, 0.5) var shake_strength: float = 4.0
@export_range(0.0, 0.5, 0.02) var shake_duration: float = 0.22
@export var flash_color: Color = Color(1.0, 0.78, 0.36, 1.0)
@export_range(0.0, 0.6, 0.02) var flash_alpha: float = 0.20
@export_range(0.05, 0.5, 0.02) var flash_duration: float = 0.18

var _hit_receivers: Array[Node] = []

@onready var _sprite: AnimatedSprite2D = $AnimatedSprite2D
@onready var _shape: CollisionShape2D = $CollisionShape2D
@onready var _light: PointLight2D = $PointLight2D


func _ready() -> void:
	body_entered.connect(_on_target_entered)
	area_entered.connect(_on_target_entered)
	if _sprite != null:
		_sprite.play(&"spore_burst")
		_sprite.animation_finished.connect(queue_free)
	if _light != null:
		var tween: Tween = create_tween()
		tween.tween_property(_light, "energy", 0.0, 0.32)
	_disable_hitbox_after_burst()


func setup_skill(caster: Node2D, _facing_dir: int, _skill_data: SkillData) -> void:
	if caster != null:
		global_position = (caster.global_position + Vector2(0.0, -10.0)).round()
	Juice.hit_stop(hit_stop_duration)
	Juice.screen_shake(shake_strength, shake_duration)
	Juice.flash_screen(flash_color, flash_alpha, flash_duration)


func _disable_hitbox_after_burst() -> void:
	await get_tree().create_timer(active_duration).timeout
	if not is_inside_tree():
		return
	set_deferred(&"monitoring", false)
	if _shape != null:
		_shape.set_deferred(&"disabled", true)


func _on_target_entered(target: Node) -> void:
	var receiver: Node = _resolve_damage_receiver(target)
	if receiver == null or _hit_receivers.has(receiver):
		return

	_hit_receivers.append(receiver)
	var dir_x: float = 1.0
	if receiver is Node2D and (receiver as Node2D).global_position.x < global_position.x:
		dir_x = -1.0
	var kb: Vector2 = Vector2(dir_x * radial_knockback_x, radial_knockback_y)
	receiver.call("take_damage", damage, kb, global_position)
	GameState.notify_combat_activity()


func _resolve_damage_receiver(target: Node) -> Node:
	if target == null or target.is_in_group(RoomManager.PLAYER_GROUP):
		return null
	if target.has_method("take_damage"):
		return target
	var parent_node: Node = target.get_parent()
	if parent_node != null and not parent_node.is_in_group(RoomManager.PLAYER_GROUP) and parent_node.has_method("take_damage"):
		return parent_node
	return null
