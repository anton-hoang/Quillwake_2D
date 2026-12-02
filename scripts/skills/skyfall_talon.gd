class_name SkyfallTalon
extends Node2D
## Special Skill "Skyfall Talon" (Plunge Attack):
## - Castable in air only (`can_cast_on_ground = false`, `min_height_above_ground = 24px`).
## - After 0.1s mid-air hang windup, dives straight down at 700 px/s with dive invulnerability
##   and fall-damage immunity.
## - Enemy contact during dive: deals 3 damage + pogo-bounces the player upward to allow air chains.
## - Breakable floor contact (`"breakable_floor"`): calls `break_floor()` immediately during dive or shockwave.
## - On landing: 96x24 shockwave Area2D expanding over 0.12s, dust particles, screen shake (0.25 strength, 0.15s),
##   hit-stop 0.06s, and 0.2s landing recovery.

const BREAKABLE_FLOOR_GROUP: StringName = &"breakable_floor"
const OUTLINE_MATERIAL_RES: ShaderMaterial = preload("res://resources/SpriteOutline.tres")
const VFX_BURST_SCENE: PackedScene = preload("res://scenes/props/VfxBurst.tscn")

@export_group("Dive & Pogo")
## Straight-down plunge speed in pixels per second.
@export_range(300.0, 1200.0, 10.0) var dive_speed: float = 700.0
## Damage dealt on direct contact with an enemy during the dive.
@export_range(1, 20, 1) var dive_damage: int = 3
## Upward pogo bounce velocity applied when striking an enemy mid-dive.
@export_range(-420.0, -140.0, 5.0) var pogo_bounce_velocity: float = -270.0
## Brief hit-stop on mid-dive pogo strike.
@export_range(0.0, 0.12, 0.01) var pogo_hit_stop: float = 0.04
## Safety timeout in seconds so a dive can never hang forever if falling off-map.
@export_range(0.5, 5.0, 0.1) var max_dive_duration: float = 2.0

@export_group("Landing Shockwave")
## Final shockwave rectangle size (width x height in pixels).
@export var shockwave_size: Vector2 = Vector2(96.0, 24.0)
## Duration in seconds over which the shockwave width expands to full size.
@export_range(0.04, 0.4, 0.01) var shockwave_expand_duration: float = 0.12
## Damage dealt to ground enemies caught in the landing shockwave.
@export_range(1, 15, 1) var shockwave_damage: int = 2
## Outward knockback applied by the landing shockwave.
@export_range(60.0, 320.0, 5.0) var shockwave_knockback_x: float = 185.0
@export_range(-240.0, -30.0, 5.0) var shockwave_knockback_y: float = -115.0
## Normalized screen shake strength (0.25 -> scaled into crisp virtual pixels via `shake_pixel_scale`).
@export_range(0.0, 1.0, 0.05) var landing_shake_strength: float = 0.25
@export_range(4.0, 24.0, 1.0) var shake_pixel_scale: float = 12.0
@export_range(0.04, 0.5, 0.01) var landing_shake_duration: float = 0.15
## Landing hit-stop freeze duration in seconds.
@export_range(0.0, 0.15, 0.01) var landing_hit_stop: float = 0.06
## Landing recovery duration in seconds before returning control to the player.
@export_range(0.05, 0.6, 0.01) var landing_recovery_time: float = 0.2

@export_group("Visuals")
@export var outline_color: Color = Color(0.08, 0.14, 0.22, 1.0)

@export_group("Audio")
## Heavy ground impact shockwave sound played on Skyfall Talon landing.
@export var landing_impact_sfx: AudioStream = null
@export_range(-24.0, 6.0, 0.5) var landing_impact_volume_db: float = 0.0

var _player: Player = null
var _caster: SkillCaster = null
var _phase: int = 0 # 0 = diving, 1 = landed/shockwave, 2 = finished
var _dive_elapsed: float = 0.0
var _shockwave_elapsed: float = 0.0
var _dive_hit_enemies: Array[Node] = []
var _shockwave_hit_enemies: Array[Node] = []
var _broken_floors: Array[Node] = []

@onready var _dive_lines: AnimatedSprite2D = $DiveSpeedLines
@onready var _shockwave_ring: AnimatedSprite2D = $ShockwaveRing
@onready var _dust_pair: AnimatedSprite2D = get_node_or_null("LandingDustPair") as AnimatedSprite2D
@onready var _dive_hitbox: Area2D = $DiveHitbox
@onready var _dive_shape: CollisionShape2D = $DiveHitbox/CollisionShape2D
@onready var _shockwave_area: Area2D = $ShockwaveArea
@onready var _shockwave_shape: CollisionShape2D = $ShockwaveArea/CollisionShape2D
@onready var _dust_particles: GPUParticles2D = $LandingDust
@onready var _rim_light: PointLight2D = $RimLight
@onready var _sfx_player: AudioStreamPlayer2D = get_node_or_null("SfxPlayer") as AudioStreamPlayer2D


func _ready() -> void:
	_apply_outline(_dive_lines)
	_apply_outline(_shockwave_ring)
	_dive_hitbox.body_entered.connect(_on_dive_target_entered)
	_dive_hitbox.area_entered.connect(_on_dive_target_entered)
	_shockwave_area.body_entered.connect(_on_shockwave_target_entered)
	_shockwave_area.area_entered.connect(_on_shockwave_target_entered)
	_set_shockwave_active(false)
	if _shockwave_ring != null:
		_shockwave_ring.visible = false
	if _dust_pair != null:
		_dust_pair.visible = false
	if _dust_particles != null:
		_dust_particles.emitting = false


func bind_skill_caster(caster_component: SkillCaster) -> void:
	_caster = caster_component


func setup_skill(caster_node: Node2D, _facing_dir: int, skill_data: SkillData) -> void:
	_player = caster_node as Player
	if skill_data != null and skill_data.recovery_time > 0.0:
		landing_recovery_time = skill_data.recovery_time
	if _player == null:
		queue_free()
		return

	global_position = _player.global_position.round()
	_player.set_skill_invulnerable(true)
	_player.set_skill_velocity_override(true, Vector2(0.0, dive_speed))
	if _dive_lines != null:
		_dive_lines.visible = true
		_dive_lines.play(&"dive_lines")
	_phase = 0


func _exit_tree() -> void:
	if _player != null and is_instance_valid(_player) and _phase == 0:
		_player.set_skill_invulnerable(false)
		_player.set_skill_velocity_override(false)


func _physics_process(delta: float) -> void:
	if _phase == 0:
		_process_dive(delta)
	elif _phase == 1:
		_process_shockwave(delta)


func _process_dive(delta: float) -> void:
	if _player == null or not is_instance_valid(_player) or _player.current_state != Player.State.CAST_SKILL:
		_cleanup_and_free()
		return

	_dive_elapsed += delta
	global_position = _player.global_position.round()
	_player.set_skill_velocity_override(true, Vector2(0.0, dive_speed))

	# Look slightly ahead below the player's feet so breakable floors shatter cleanly without stopping the plunge.
	if _check_and_break_floor_ahead(14.0):
		return

	if _player.is_on_floor():
		# Check if the floor we just landed on is breakable; if so, shatter it and keep plunging!
		if _check_and_break_floor_ahead(8.0):
			return
		_trigger_landing()
		return

	if _dive_elapsed >= max_dive_duration:
		_finish_move_cleanly()


func _process_shockwave(delta: float) -> void:
	_shockwave_elapsed += delta
	var t: float = clampf(_shockwave_elapsed / maxf(shockwave_expand_duration, 0.01), 0.0, 1.0)

	# Expand shockwave collision rectangle smoothly to 96x24 over 0.12s.
	if _shockwave_shape != null and _shockwave_shape.shape is RectangleShape2D:
		var rect_shape: RectangleShape2D = _shockwave_shape.shape as RectangleShape2D
		rect_shape.size = Vector2(roundf(lerpf(24.0, shockwave_size.x, t)), shockwave_size.y)

	if _shockwave_elapsed >= shockwave_expand_duration:
		_set_shockwave_active(false)


func _on_dive_target_entered(target: Node) -> void:
	if _phase != 0 or target == null:
		return

	# Shatter breakable floors touched during the dive.
	var breakable: Node = _resolve_breakable_floor(target)
	if breakable != null and not _broken_floors.has(breakable):
		_break_floor_node(breakable)
		return

	# Enemy contact mid-dive -> 3 damage + pogo bounce upward to allow chains!
	var enemy: Node = _resolve_enemy(target)
	if enemy == null or _dive_hit_enemies.has(enemy):
		return

	_dive_hit_enemies.append(enemy)
	enemy.call("take_damage", dive_damage, Vector2(0.0, 60.0), global_position)
	GameState.notify_combat_activity()
	_spawn_hit_spark((enemy as Node2D).global_position + Vector2(0.0, -8.0) if enemy is Node2D else global_position)
	Juice.hit_stop(pogo_hit_stop)
	Juice.screen_shake(2.0, 0.10)

	_phase = 2
	_set_dive_hitbox_active(false)
	if _dive_lines != null:
		_dive_lines.visible = false
	if _player != null and is_instance_valid(_player):
		_player.apply_skill_pogo_bounce(pogo_bounce_velocity)
	if _caster != null and is_instance_valid(_caster):
		_caster.finish_custom_cast()
	_fade_out_light_and_free()


func _trigger_landing() -> void:
	_phase = 1
	_shockwave_elapsed = 0.0
	_set_dive_hitbox_active(false)
	if _dive_lines != null:
		_dive_lines.visible = false

	if _player != null and is_instance_valid(_player):
		global_position = _player.global_position.round()
		_player.set_skill_velocity_override(true, Vector2.ZERO)
		_player.set_skill_invulnerable(false)
		_player.play_skill_landing_pose(landing_recovery_time)

	# Activate expanding 96x24 shockwave hitbox and visual ring.
	if _shockwave_shape != null and _shockwave_shape.shape is RectangleShape2D:
		var duplicated: RectangleShape2D = (_shockwave_shape.shape as RectangleShape2D).duplicate() as RectangleShape2D
		duplicated.size = Vector2(24.0, shockwave_size.y)
		_shockwave_shape.shape = duplicated
	_set_shockwave_active(true)

	if _shockwave_ring != null:
		_shockwave_ring.visible = true
		_shockwave_ring.modulate = Color.WHITE
		_shockwave_ring.play(&"shockwave")
		_shockwave_ring.animation_finished.connect(_on_shockwave_anim_finished, CONNECT_ONE_SHOT)

	if _dust_pair != null:
		_dust_pair.visible = true
		_dust_pair.play(&"dust_pair")
		_dust_pair.animation_finished.connect(_on_dust_pair_finished, CONNECT_ONE_SHOT)

	if _dust_particles != null:
		_dust_particles.emitting = true
	_play_landing_impact_sfx()

	var pixel_shake: float = maxf(landing_shake_strength * shake_pixel_scale, 1.0)
	Juice.screen_shake(pixel_shake, landing_shake_duration)
	Juice.hit_stop(landing_hit_stop)
	Juice.flash_screen(Color(0.75, 0.90, 1.0, 1.0), 0.12, 0.12)

	call_deferred("_sweep_shockwave_overlaps")
	get_tree().create_timer(landing_recovery_time).timeout.connect(_finish_move_cleanly)


func _sweep_shockwave_overlaps() -> void:
	if not is_inside_tree() or _phase != 1:
		return
	for body: Node2D in _shockwave_area.get_overlapping_bodies():
		_on_shockwave_target_entered(body)
	for area: Area2D in _shockwave_area.get_overlapping_areas():
		_on_shockwave_target_entered(area)


func _on_shockwave_target_entered(target: Node) -> void:
	if _phase != 1 or target == null:
		return

	var breakable: Node = _resolve_breakable_floor(target)
	if breakable != null and not _broken_floors.has(breakable):
		_break_floor_node(breakable)
		return

	var enemy: Node = _resolve_enemy(target)
	if enemy == null or _shockwave_hit_enemies.has(enemy):
		return

	_shockwave_hit_enemies.append(enemy)
	var dir_x: float = 1.0
	if enemy is Node2D and (enemy as Node2D).global_position.x < global_position.x:
		dir_x = -1.0
	var kb: Vector2 = Vector2(dir_x * shockwave_knockback_x, shockwave_knockback_y)
	enemy.call("take_damage", shockwave_damage, kb, global_position)
	GameState.notify_combat_activity()


func _check_and_break_floor_ahead(ray_length: float) -> bool:
	var space_state: PhysicsDirectSpaceState2D = get_world_2d().direct_space_state
	if space_state == null:
		return false
	var query: PhysicsRayQueryParameters2D = PhysicsRayQueryParameters2D.create(
		global_position + Vector2(0.0, -4.0),
		global_position + Vector2(0.0, ray_length),
		1 # Layer 1: world floors
	)
	query.collide_with_areas = false
	query.collide_with_bodies = true
	var hit: Dictionary = space_state.intersect_ray(query)
	if hit.is_empty():
		return false
	var collider: Object = hit.get("collider", null)
	if collider is Node:
		var breakable: Node = _resolve_breakable_floor(collider as Node)
		if breakable != null and not _broken_floors.has(breakable):
			_break_floor_node(breakable)
			return true
	return false


func _break_floor_node(breakable: Node) -> void:
	_broken_floors.append(breakable)
	breakable.call("break_floor")
	Juice.hit_stop(landing_hit_stop * 0.75)
	Juice.screen_shake(maxf(landing_shake_strength * shake_pixel_scale, 2.0), landing_shake_duration)


func _finish_move_cleanly() -> void:
	if _phase == 2:
		return
	_phase = 2
	_set_dive_hitbox_active(false)
	_set_shockwave_active(false)
	if _player != null and is_instance_valid(_player):
		_player.set_skill_invulnerable(false)
		_player.set_skill_velocity_override(false)
	if _caster != null and is_instance_valid(_caster):
		_caster.finish_custom_cast()
	elif _player != null and is_instance_valid(_player):
		_player.end_skill_cast()
	_fade_out_light_and_free()


func _cleanup_and_free() -> void:
	_phase = 2
	_set_dive_hitbox_active(false)
	_set_shockwave_active(false)
	if _dive_lines != null:
		_dive_lines.visible = false
	_fade_out_light_and_free()


func _fade_out_light_and_free() -> void:
	if _rim_light != null:
		var tween: Tween = create_tween()
		tween.tween_property(_rim_light, "energy", 0.0, 0.16)
	get_tree().create_timer(1.15).timeout.connect(_safe_free)


func _safe_free() -> void:
	if is_inside_tree():
		queue_free()


func _set_dive_hitbox_active(active: bool) -> void:
	if _dive_hitbox != null:
		_dive_hitbox.set_deferred(&"monitoring", active)
	if _dive_shape != null:
		_dive_shape.set_deferred(&"disabled", not active)


func _set_shockwave_active(active: bool) -> void:
	if _shockwave_area != null:
		_shockwave_area.set_deferred(&"monitoring", active)
	if _shockwave_shape != null:
		_shockwave_shape.set_deferred(&"disabled", not active)


func _resolve_breakable_floor(target: Node) -> Node:
	if target.is_in_group(BREAKABLE_FLOOR_GROUP) and target.has_method("break_floor"):
		return target
	var parent_node: Node = target.get_parent()
	if parent_node != null and parent_node.is_in_group(BREAKABLE_FLOOR_GROUP) and parent_node.has_method("break_floor"):
		return parent_node
	return null


func _resolve_enemy(target: Node) -> Node:
	if target.is_in_group(RoomManager.PLAYER_GROUP):
		return null
	if target is BaseEnemy:
		return target
	var parent_node: Node = target.get_parent()
	if parent_node is BaseEnemy:
		return parent_node
	if target.has_method("take_damage") and not target.is_in_group(BREAKABLE_FLOOR_GROUP):
		return target
	return null


func _apply_outline(sprite: CanvasItem) -> void:
	if sprite == null:
		return
	var mat: ShaderMaterial = OUTLINE_MATERIAL_RES.duplicate() as ShaderMaterial
	mat.set_shader_parameter(&"outline_color", outline_color)
	mat.set_shader_parameter(&"outline_width", 1.0)
	mat.set_shader_parameter(&"outline_enabled", true)
	mat.set_shader_parameter(&"flash", 0.0)
	sprite.material = mat


func _on_shockwave_anim_finished() -> void:
	if _shockwave_ring != null and is_instance_valid(_shockwave_ring):
		_shockwave_ring.visible = false


func _on_dust_pair_finished() -> void:
	if _dust_pair != null and is_instance_valid(_dust_pair):
		_dust_pair.visible = false


func _play_landing_impact_sfx() -> void:
	if landing_impact_sfx == null:
		return
	if _sfx_player == null:
		_sfx_player = AudioStreamPlayer2D.new()
		_sfx_player.name = "SfxPlayer"
		add_child(_sfx_player)
	if landing_impact_sfx is AudioStreamMP3:
		(landing_impact_sfx as AudioStreamMP3).loop = false
	_sfx_player.stream = landing_impact_sfx
	_sfx_player.volume_db = landing_impact_volume_db
	_sfx_player.play()


func _spawn_hit_spark(world_pos: Vector2) -> void:
	var host: Node = get_parent()
	if host == null:
		return
	var vfx: VfxBurst = VFX_BURST_SCENE.instantiate() as VfxBurst
	if vfx == null:
		return
	vfx.global_position = world_pos.round()
	vfx.setup(&"hit_spark")
	host.add_child(vfx)
