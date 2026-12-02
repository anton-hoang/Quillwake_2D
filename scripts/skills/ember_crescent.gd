class_name EmberCrescent
extends Area2D
## Special Skill "Ember Crescent": fast fiery crescent projectile that pierces up to 3 enemies,
## arcs slightly upward when Up is held, illuminates surroundings with flickering amber light,
## leaves a fading trail, and ignites objects in group `"burnable"`.

const BURNABLE_GROUP: StringName = &"burnable"
const CRESCENT_FRAMES: SpriteFrames = preload("res://resources/EmberCrescentSpriteFrames.tres")

@export_group("Flight & Arc")
## Projectile travel speed in pixels per second.
@export_range(100.0, 900.0, 10.0) var speed: float = 420.0
## Maximum travel distance in pixels before fading out.
@export_range(64.0, 640.0, 8.0) var max_distance: float = 280.0
## Upward launch angle in degrees when holding `move_up` at cast time.
@export_range(4.0, 45.0, 1.0) var upward_arc_angle_deg: float = 18.0
## Gentle gravity applied only during an upward-arc throw so the crescent curves gracefully.
@export_range(0.0, 600.0, 10.0) var upward_arc_gravity: float = 230.0

@export_group("Combat & Burn")
## Damage dealt to each enemy pierced (player melee = 1).
@export_range(1, 20, 1) var damage: int = 2
## Maximum number of unique enemies pierced before dissipating.
@export_range(1, 10, 1) var max_pierce_hits: int = 3
## Knockback vector applied to struck enemies (X flips with travel direction).
@export var knockback_force: Vector2 = Vector2(145.0, -70.0)
## Hit-stop freeze duration in seconds on enemy impact.
@export_range(0.0, 0.15, 0.01) var hit_stop_duration: float = 0.04
## Screen shake applied on launch and wall impact.
@export_range(0.0, 6.0, 0.25) var cast_shake_strength: float = 1.5
@export_range(0.0, 0.4, 0.01) var cast_shake_duration: float = 0.08
## If true, stops and bursts after igniting a solid burnable object.
@export var stop_on_burnable: bool = true

@export_group("Trail & Fade")
## Seconds each point in the Line2D trail persists before fading away.
@export_range(0.05, 1.0, 0.01) var trail_fade_time: float = 0.25
## Interval in seconds between spawned `trail_fade` pixel afterimage sprites.
@export_range(0.02, 0.2, 0.01) var trail_ghost_interval: float = 0.05
## Seconds the crescent visual and light take to fade out upon dissipating.
@export_range(0.04, 0.4, 0.01) var fade_out_duration: float = 0.12
## Number of 1-2px ember spark particles emitted per hit or wall burst.
@export_range(4, 32, 1) var spark_burst_count: int = 14

var _direction: int = 1
var _velocity: Vector2 = Vector2.ZERO
var _is_arcing: bool = false
var _distance_traveled: float = 0.0
var _dissipating: bool = false
var _hit_enemies: Array[Node] = []
var _burned_objects: Array[Node] = []
var _trail_points: Array[Vector2] = []
var _trail_ages: Array[float] = []
var _trail_ghost_timer: float = 0.0

@onready var _visual_pivot: Node2D = $VisualPivot
@onready var _crescent_sprite: AnimatedSprite2D = $VisualPivot/CrescentSprite
@onready var _shape: CollisionShape2D = $CollisionShape2D
@onready var _light: LampFlicker = $PointLight2D
@onready var _trail: Line2D = $TrailLine
@onready var _spark_template: GPUParticles2D = $EmberSparks


func _ready() -> void:
	body_entered.connect(_on_target_entered)
	area_entered.connect(_on_target_entered)
	if _trail != null:
		_trail.top_level = true
		_trail.clear_points()
	if _spark_template != null:
		_spark_template.emitting = false
	# Fallback default velocity if spawned directly in a test scene without setup_skill().
	if _velocity.is_zero_approx():
		_velocity = Vector2(speed, 0.0)


func setup_skill(_caster: Node2D, facing_dir: int, _skill_data: SkillData) -> void:
	_direction = -1 if facing_dir < 0 else 1
	_is_arcing = Input.is_action_pressed(&"move_up")

	if _is_arcing:
		var rad: float = deg_to_rad(upward_arc_angle_deg)
		_velocity = Vector2(float(_direction) * cos(rad) * speed, -sin(rad) * speed)
	else:
		_velocity = Vector2(float(_direction) * speed, 0.0)

	_update_visual_orientation()
	_push_trail_point(global_position)
	Juice.screen_shake(cast_shake_strength, cast_shake_duration)


func _physics_process(delta: float) -> void:
	_update_trail(delta)

	if _dissipating:
		return

	if _is_arcing and upward_arc_gravity > 0.0:
		_velocity.y += upward_arc_gravity * delta

	var step: Vector2 = _velocity * delta
	global_position += step
	_distance_traveled += step.length()
	_update_visual_orientation()
	_push_trail_point(global_position)

	_trail_ghost_timer += delta
	if _trail_ghost_timer >= trail_ghost_interval:
		_trail_ghost_timer = 0.0
		_spawn_trail_fade_ghost()

	if _distance_traveled >= max_distance:
		_begin_dissipate(false)


func _update_visual_orientation() -> void:
	if _visual_pivot == null:
		return
	if _is_arcing and not _velocity.is_zero_approx():
		_visual_pivot.scale.x = 1.0
		_visual_pivot.rotation = _velocity.angle()
	else:
		_visual_pivot.rotation = 0.0
		_visual_pivot.scale.x = float(_direction)


func _push_trail_point(pos: Vector2) -> void:
	_trail_points.append(pos)
	_trail_ages.append(0.0)


func _update_trail(delta: float) -> void:
	if _trail == null:
		return

	var i: int = 0
	while i < _trail_ages.size():
		_trail_ages[i] += delta
		if _trail_ages[i] >= trail_fade_time:
			_trail_ages.remove_at(i)
			_trail_points.remove_at(i)
		else:
			i += 1

	_trail.clear_points()
	for pt: Vector2 in _trail_points:
		_trail.add_point(pt)

	if _dissipating and _trail_points.is_empty():
		queue_free()


func _on_target_entered(target: Node) -> void:
	if _dissipating or target == null:
		return

	# 1. Ignite wooden / burnable objects first (even if they are StaticBody2D on world layer).
	var burnable: Node = _resolve_burnable(target)
	if burnable != null and not _burned_objects.has(burnable):
		_burned_objects.append(burnable)
		burnable.call("burn")
		_spawn_ember_sparks(global_position)
		Juice.hit_stop(hit_stop_duration * 0.75)
		if stop_on_burnable:
			_begin_dissipate(true)
			return

	# 2. World / wall collision -> small burst and fade.
	if target is TileMap or target is TileMapLayer or target is StaticBody2D:
		_begin_dissipate(true)
		return

	# 3. Enemy hit -> pierce up to max_pierce_hits, once per enemy.
	var receiver: Node = _resolve_damage_receiver(target)
	if receiver == null or _hit_enemies.has(receiver):
		return

	_hit_enemies.append(receiver)
	var kb: Vector2 = Vector2(float(_direction) * knockback_force.x, knockback_force.y)
	receiver.call("take_damage", damage, kb, global_position)
	_ensure_pixel_outline_flash(receiver)
	GameState.notify_combat_activity()

	var hit_pos: Vector2 = global_position
	if receiver is Node2D:
		hit_pos = global_position.lerp((receiver as Node2D).global_position + Vector2(0.0, -8.0), 0.5)
	_spawn_ember_sparks(hit_pos)
	Juice.hit_stop(hit_stop_duration)

	if _hit_enemies.size() >= max_pierce_hits:
		_begin_dissipate(true)


func _begin_dissipate(spawn_burst: bool) -> void:
	if _dissipating:
		return
	_dissipating = true
	_velocity = Vector2.ZERO
	set_deferred(&"monitoring", false)
	if _shape != null:
		_shape.set_deferred(&"disabled", true)

	if spawn_burst:
		_spawn_wall_impact_burst(global_position)
		_spawn_ember_sparks(global_position)
		Juice.screen_shake(cast_shake_strength * 0.85, cast_shake_duration)

	var tween: Tween = create_tween()
	tween.set_parallel(true)
	if _visual_pivot != null:
		tween.tween_property(_visual_pivot, "modulate:a", 0.0, fade_out_duration)
	if _light != null:
		tween.tween_property(_light, "base_energy", 0.0, fade_out_duration)

	# Safety cleanup even if trail already emptied.
	var cleanup_delay: float = maxf(trail_fade_time, fade_out_duration) + 0.05
	get_tree().create_timer(cleanup_delay).timeout.connect(_safe_free)


func _safe_free() -> void:
	if is_inside_tree():
		queue_free()


func _spawn_ember_sparks(world_pos: Vector2) -> void:
	if _spark_template == null or get_parent() == null:
		return
	var burst: GPUParticles2D = _spark_template.duplicate() as GPUParticles2D
	if burst == null:
		return
	burst.name = "EmberSparkBurst"
	burst.global_position = world_pos.round()
	burst.amount = spark_burst_count
	burst.one_shot = true
	burst.emitting = true
	get_parent().add_child(burst)
	get_tree().create_timer(burst.lifetime + 0.1).timeout.connect(burst.queue_free)


func _spawn_trail_fade_ghost() -> void:
	var host: Node = get_parent()
	if host == null:
		return
	var ghost: AnimatedSprite2D = AnimatedSprite2D.new()
	ghost.name = "EmberTrailGhost"
	ghost.z_index = z_index - 1
	ghost.sprite_frames = CRESCENT_FRAMES
	ghost.global_position = global_position.round()
	if _visual_pivot != null:
		ghost.rotation = _visual_pivot.rotation
		ghost.scale = _visual_pivot.scale
	if _crescent_sprite != null and _crescent_sprite.material != null:
		ghost.material = _crescent_sprite.material
	host.add_child(ghost)
	ghost.play(&"trail_fade")
	ghost.animation_finished.connect(ghost.queue_free)


func _spawn_wall_impact_burst(world_pos: Vector2) -> void:
	var host: Node = get_parent()
	if host == null:
		return
	var burst_sprite: AnimatedSprite2D = AnimatedSprite2D.new()
	burst_sprite.name = "EmberWallBurst"
	burst_sprite.z_index = z_index + 1
	burst_sprite.sprite_frames = CRESCENT_FRAMES
	burst_sprite.global_position = world_pos.round()
	if _crescent_sprite != null and _crescent_sprite.material != null:
		burst_sprite.material = _crescent_sprite.material
	host.add_child(burst_sprite)
	burst_sprite.play(&"wall_burst")
	burst_sprite.animation_finished.connect(burst_sprite.queue_free)


func _resolve_burnable(target: Node) -> Node:
	if target.is_in_group(BURNABLE_GROUP) and target.has_method("burn"):
		return target
	var parent_node: Node = target.get_parent()
	if parent_node != null and parent_node.is_in_group(BURNABLE_GROUP) and parent_node.has_method("burn"):
		return parent_node
	return null


func _resolve_damage_receiver(target: Node) -> Node:
	if target.is_in_group(RoomManager.PLAYER_GROUP):
		return null
	if target.has_method("take_damage"):
		return target
	var parent_node: Node = target.get_parent()
	if parent_node != null and not parent_node.is_in_group(RoomManager.PLAYER_GROUP) and parent_node.has_method("take_damage"):
		return parent_node
	return null


func _ensure_pixel_outline_flash(receiver: Node) -> void:
	# BaseEnemy.take_damage() already runs the pixel_outline flash tween; fallback for custom enemies.
	if receiver is BaseEnemy:
		return
	for child: Node in receiver.get_children():
		if child is CanvasItem and (child as CanvasItem).material is ShaderMaterial:
			var mat: ShaderMaterial = (child as CanvasItem).material as ShaderMaterial
			mat.set_shader_parameter(&"flash", 1.0)
			var tween: Tween = receiver.create_tween()
			tween.set_ignore_time_scale(true)
			tween.tween_property(mat, "shader_parameter/flash", 0.0, 0.12)
			return
