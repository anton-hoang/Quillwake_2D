class_name GantryArenaHazards
extends Node2D
## Handles Phase 2 and Phase 3 arena changes (overhead sparks & steam vents) for GantryWarden.

@export var boss_path: NodePath
@export var floor_y: float = 224.0
@export var telegraph_duration: float = 0.65
@export var active_duration: float = 0.45
@export var hazard_damage: int = 1

var _boss: GantryWarden = null


func _ready() -> void:
	_boss = get_node_or_null(boss_path) as GantryWarden
	if _boss != null:
		_boss.phase_changed.connect(_on_phase_changed)
		_boss.arena_hazard_pulse.connect(_on_arena_hazard_pulse)


func _on_phase_changed(new_phase: int) -> void:
	if new_phase == 2:
		Juice.flash_screen(Color(1.0, 0.72, 0.28, 1.0), 0.25, 0.28)
	elif new_phase >= 3:
		Juice.flash_screen(Color(1.0, 0.36, 0.2, 1.0), 0.32, 0.32)


func _on_arena_hazard_pulse(phase: int, world_x: float) -> void:
	_spawn_steam_column(world_x, phase >= 3)


func _spawn_steam_column(world_x: float, electrified: bool) -> void:
	var root := Node2D.new()
	root.global_position = Vector2(world_x, floor_y)
	add_child(root)

	var telegraph_rect := ColorRect.new()
	telegraph_rect.offset_left = -14.0
	telegraph_rect.offset_top = -120.0
	telegraph_rect.offset_right = 14.0
	telegraph_rect.offset_bottom = 0.0
	telegraph_rect.color = Color(1.0, 0.55, 0.2, 0.28) if electrified else Color(0.95, 0.85, 0.65, 0.24)
	root.add_child(telegraph_rect)

	var hit_area := Area2D.new()
	hit_area.collision_layer = 16
	hit_area.collision_mask = 0
	hit_area.set_meta(&"damage", hazard_damage)
	var shape := CollisionShape2D.new()
	var rect_shape := RectangleShape2D.new()
	rect_shape.size = Vector2(24.0, 116.0)
	shape.shape = rect_shape
	shape.position = Vector2(0.0, -58.0)
	shape.disabled = true
	hit_area.add_child(shape)
	root.add_child(hit_area)

	var tween := create_tween()
	tween.tween_interval(telegraph_duration)
	tween.tween_callback(func() -> void:
		if not is_instance_valid(root):
			return
		telegraph_rect.color = Color(1.0, 0.78, 0.25, 0.85) if electrified else Color(0.92, 0.94, 0.98, 0.8)
		shape.set_deferred(&"disabled", false)
		Juice.screen_shake(2.0, 0.14)
	)
	tween.tween_interval(active_duration)
	tween.tween_callback(func() -> void:
		if is_instance_valid(root):
			root.queue_free()
	)
