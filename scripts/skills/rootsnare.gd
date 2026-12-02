class_name Rootsnare
extends Node2D
## Special Skill "Rootsnare":
## - Auto-targets the nearest enemy within 220px in the facing direction; if none, erupts 120px ahead
##   on the ground (via downward floor raycast) in Platform Mode.
## - Telegraph: thin dirt cracks + dust puff for 0.5s before 3 roots erupt (AnimationPlayer: grow/hold/retract).
## - Combat Mode: deals 1 damage and roots enemies for 2.5s (cancelling active attacks); bosses with
##   `boss_immune = true` take damage + brief stagger instead.
## - Platform Mode: central root pillar (28px tall) acts as a one-way StaticBody2D platform for 4s,
##   shaking and fading during the last 0.6s.
## - Cap: max 2 active root groups at once.

const ROOT_EFFECT_PREFIX: StringName = &"rootsnare"
const OUTLINE_MATERIAL_RES: ShaderMaterial = preload("res://resources/SpriteOutline.tres")

static var _active_groups: Array[Rootsnare] = []
static var _cached_crack_sfx: AudioStreamWAV = null
static var _cached_rumble_sfx: AudioStreamWAV = null
static var _cached_creak_sfx: AudioStreamWAV = null

@export_group("Targeting & Cap")
## Maximum active Rootsnare groups allowed simultaneously.
@export_range(1, 5, 1) var max_active_groups: int = 2
## Auto-target search radius in the facing direction (pixels).
@export_range(64.0, 400.0, 4.0) var target_range: float = 220.0
## Maximum vertical offset from the player when auto-targeting enemies.
@export_range(24.0, 200.0, 4.0) var target_vertical_tolerance: float = 96.0
## Fixed forward distance in pixels when no enemy is in range (Platform Mode).
@export_range(32.0, 240.0, 4.0) var fallback_distance: float = 120.0
## Downward raycast distance used to snap eruption onto the floor.
@export_range(32.0, 256.0, 8.0) var floor_raycast_distance: float = 160.0

@export_group("Timing & Combat")
## Dirt crack telegraph duration before roots erupt.
@export_range(0.1, 1.5, 0.05) var telegraph_duration: float = 0.5
## Damage dealt to enemies caught by the eruption.
@export_range(1, 10, 1) var eruption_damage: int = 1
## Duration in seconds enemies are rooted (cannot move, active attack cancelled).
@export_range(0.5, 6.0, 0.1) var root_duration: float = 2.5
## Brief stagger duration applied to bosses (`boss_immune = true`).
@export_range(0.1, 1.5, 0.05) var boss_stagger_duration: float = 0.35

@export_group("Platform Mode")
## Duration in seconds the central root pillar stays as a one-way platform when no enemy is targeted.
@export_range(1.0, 10.0, 0.25) var platform_duration: float = 4.0
## Final seconds during which the platform shakes and fades out.
@export_range(0.2, 2.0, 0.05) var platform_warning_duration: float = 0.6

@export_group("Visuals & Juice")
@export var outline_color: Color = Color(0.10, 0.07, 0.05, 1.0)
@export_range(0.0, 6.0, 0.25) var erupt_shake_strength: float = 2.5
@export_range(0.0, 0.4, 0.02) var erupt_shake_duration: float = 0.14
@export_range(0.0, 0.12, 0.01) var hit_stop_duration: float = 0.03

@export_group("Audio (Optional Overrides)")
@export var sfx_crack: AudioStream = null
@export var sfx_rumble: AudioStream = null
@export var sfx_creak: AudioStream = null

var _is_platform_mode: bool = true
var _effect_id: StringName = ROOT_EFFECT_PREFIX
var _retracting: bool = false
var _hit_enemies: Array[Node] = []
var _rooted_enemies: Array[Node] = []
var _phase_elapsed: float = 0.0
var _active_hold_phase: bool = false
var _hold_duration: float = 2.5
var _creak_played: bool = false
var _roots_base_x: float = 0.0
var _light_base_energy: float = 0.42

@onready var _anim_player: AnimationPlayer = $AnimationPlayer
@onready var _dirt_cracks: Node2D = $DirtCracks
@onready var _crack_sprite: AnimatedSprite2D = get_node_or_null("DirtCracks/CrackSprite") as AnimatedSprite2D
@onready var _roots_clip: Control = $RootsClip
@onready var _roots_group: Node2D = $RootsClip/RootsGroup
@onready var _root_left: AnimatedSprite2D = $RootsClip/RootsGroup/RootLeft
@onready var _root_center: AnimatedSprite2D = $RootsClip/RootsGroup/RootCenter
@onready var _root_right: AnimatedSprite2D = $RootsClip/RootsGroup/RootRight
@onready var _eruption_hitbox: Area2D = $EruptionHitbox
@onready var _eruption_shape: CollisionShape2D = $EruptionHitbox/CollisionShape2D
@onready var _platform_body: StaticBody2D = $PlatformBody
@onready var _platform_shape: CollisionShape2D = $PlatformBody/CollisionShape2D
@onready var _dust_particles: GPUParticles2D = $DustParticles
@onready var _bark_particles: GPUParticles2D = $BarkParticles
@onready var _rim_light: PointLight2D = $RimLight
@onready var _sfx_player: AudioStreamPlayer2D = $SfxPlayer


func _ready() -> void:
	_prune_and_register_active_group()
	_effect_id = StringName("%s_%d" % [String(ROOT_EFFECT_PREFIX), get_instance_id()])
	_roots_base_x = _roots_group.position.x
	if _rim_light != null:
		_light_base_energy = _rim_light.energy
		_rim_light.energy = 0.0

	_apply_outline_to_roots()
	_set_hitbox_active(false)
	_set_platform_active(false)
	_eruption_hitbox.body_entered.connect(_on_eruption_target_entered)
	_eruption_hitbox.area_entered.connect(_on_eruption_target_entered)

	# Begin telegraph immediately after setup_skill positions the node.
	call_deferred("_begin_sequence")


func _exit_tree() -> void:
	_release_all_roots()
	_active_groups.erase(self)


func setup_skill(caster: Node2D, facing_dir: int, _skill_data: SkillData) -> void:
	var dir: int = -1 if facing_dir < 0 else 1
	var target_enemy: BaseEnemy = _find_nearest_enemy_ahead(caster, dir)

	if target_enemy != null:
		_is_platform_mode = false
		global_position = _snap_to_floor(target_enemy.global_position, target_enemy.global_position).round()
	else:
		_is_platform_mode = true
		var probe_origin: Vector2 = caster.global_position + Vector2(float(dir) * fallback_distance, -24.0)
		var fallback_pos: Vector2 = caster.global_position + Vector2(float(dir) * fallback_distance, 0.0)
		global_position = _snap_to_floor(probe_origin, fallback_pos).round()


## Forces immediate retraction (called when exceeding `max_active_groups`).
func force_retract_and_free() -> void:
	if _retracting:
		return
	_retracting = true
	_active_hold_phase = false
	_set_hitbox_active(false)
	_set_platform_active(false)
	_release_all_roots()
	_active_groups.erase(self)
	if _anim_player != null and _anim_player.has_animation(&"retract"):
		_anim_player.play(&"retract")
		if not _anim_player.animation_finished.is_connected(_on_retract_finished):
			_anim_player.animation_finished.connect(_on_retract_finished, CONNECT_ONE_SHOT)
	else:
		queue_free()


func _physics_process(delta: float) -> void:
	if not _active_hold_phase or _retracting:
		return

	_phase_elapsed += delta
	var remaining: float = _hold_duration - _phase_elapsed

	if _is_platform_mode and remaining <= platform_warning_duration:
		if not _creak_played:
			_creak_played = true
			_play_sfx(sfx_creak if sfx_creak != null else _get_creak_sfx())
		var fade_t: float = clampf(remaining / maxf(platform_warning_duration, 0.01), 0.0, 1.0)
		# Crisp integer +/-1px warning shake before disappearing.
		var jitter: float = 1.0 if int(floorf(_phase_elapsed * 28.0)) % 2 == 0 else -1.0
		_roots_group.position.x = _roots_base_x + jitter
		_roots_group.modulate.a = fade_t
		if _rim_light != null:
			_rim_light.energy = _light_base_energy * fade_t

	if _phase_elapsed >= _hold_duration:
		_begin_retract()


func _begin_sequence() -> void:
	if not is_inside_tree() or _retracting:
		return

	# Phase 1: Telegraph (thin dirt cracks + small dust puff + crack SFX for 0.5s).
	if _dirt_cracks != null:
		_dirt_cracks.visible = true
	if _crack_sprite != null:
		_crack_sprite.play(&"telegraph")
	if _dust_particles != null:
		_dust_particles.emitting = true
	_play_sfx(sfx_crack if sfx_crack != null else _get_crack_sfx())

	await get_tree().create_timer(telegraph_duration).timeout
	if not is_inside_tree() or _retracting:
		return

	# Phase 2: Eruption (sprite sheet eruption + rumble + bark chips + root/damage OR one-way platform).
	if _dirt_cracks != null:
		_dirt_cracks.visible = false
	_play_sfx(sfx_rumble if sfx_rumble != null else _get_rumble_sfx())
	if _bark_particles != null:
		_bark_particles.emitting = true
	if _dust_particles != null:
		_dust_particles.restart()
		_dust_particles.emitting = true
	if _rim_light != null:
		var lt: Tween = create_tween()
		lt.tween_property(_rim_light, "energy", _light_base_energy, 0.14)

	Juice.screen_shake(erupt_shake_strength, erupt_shake_duration)

	# Always briefly check eruption hitbox so enemies walking onto the spot during telegraph still get rooted!
	_set_hitbox_active(true)
	await get_tree().physics_frame
	if not is_inside_tree() or _retracting:
		return
	_sweep_eruption_overlaps()

	if _is_platform_mode and _hit_enemies.is_empty():
		_set_platform_active(true)
		_hold_duration = platform_duration
		_show_roots_for_mode(true)
		if _anim_player != null and _anim_player.has_animation(&"grow"):
			_anim_player.play(&"grow")
	else:
		# Combat mode: play full 6-frame eruption -> 4-frame living hold loop on all 3 roots!
		_is_platform_mode = false
		_set_platform_active(false)
		_hold_duration = root_duration
		_show_roots_for_mode(false)
		_play_roots_anim(&"eruption")

	await get_tree().create_timer(0.18).timeout
	if not is_inside_tree() or _retracting:
		return
	_set_hitbox_active(false)

	if _is_platform_mode:
		if _anim_player != null and _anim_player.has_animation(&"hold"):
			_anim_player.play(&"hold")
	else:
		_play_roots_anim(&"hold")

	_phase_elapsed = 0.0
	_active_hold_phase = true


func _begin_retract() -> void:
	if _retracting:
		return
	_retracting = true
	_active_hold_phase = false
	_roots_group.position.x = _roots_base_x
	_set_hitbox_active(false)
	_set_platform_active(false)
	_release_all_roots()

	if not _creak_played:
		_creak_played = true
		_play_sfx(sfx_creak if sfx_creak != null else _get_creak_sfx())

	if _rim_light != null:
		var lt: Tween = create_tween()
		lt.tween_property(_rim_light, "energy", 0.0, 0.2)

	if _is_platform_mode:
		if _anim_player != null and _anim_player.has_animation(&"retract"):
			_anim_player.play(&"retract")
			_anim_player.animation_finished.connect(_on_retract_finished, CONNECT_ONE_SHOT)
		else:
			queue_free()
	else:
		_play_roots_anim(&"retract")
		if _root_center != null:
			_root_center.animation_finished.connect(_on_sprite_retract_finished, CONNECT_ONE_SHOT)
		else:
			queue_free()


func _on_retract_finished(_anim_name: StringName) -> void:
	queue_free()


func _on_sprite_retract_finished() -> void:
	queue_free()


func _show_roots_for_mode(platform_mode: bool) -> void:
	if _root_center != null:
		_root_center.visible = true
		if platform_mode:
			_root_center.play(&"pillar")
	if _root_left != null:
		_root_left.visible = true
		if platform_mode:
			_root_left.play(&"hold")
	if _root_right != null:
		_root_right.visible = true
		if platform_mode:
			_root_right.play(&"hold")


func _play_roots_anim(anim_name: StringName) -> void:
	for sp: AnimatedSprite2D in [_root_left, _root_center, _root_right]:
		if sp != null and sp.visible:
			sp.play(anim_name)


func _sweep_eruption_overlaps() -> void:
	for body: Node2D in _eruption_hitbox.get_overlapping_bodies():
		_on_eruption_target_entered(body)
	for area: Area2D in _eruption_hitbox.get_overlapping_areas():
		_on_eruption_target_entered(area)


func _on_eruption_target_entered(target: Node) -> void:
	if _retracting or target == null:
		return
	var enemy: Node = _resolve_enemy(target)
	if enemy == null or _hit_enemies.has(enemy):
		return
	_hit_enemies.append(enemy)

	enemy.call("take_damage", eruption_damage, Vector2.ZERO, global_position)
	GameState.notify_combat_activity()
	if hit_stop_duration > 0.0:
		Juice.hit_stop(hit_stop_duration)

	if enemy.has_method("apply_root_or_stagger"):
		var rooted: bool = bool(enemy.call("apply_root_or_stagger", _effect_id, root_duration, boss_stagger_duration))
		if rooted and not _rooted_enemies.has(enemy):
			_rooted_enemies.append(enemy)


func _release_all_roots() -> void:
	for enemy: Node in _rooted_enemies:
		if not is_instance_valid(enemy):
			continue
		var status: StatusEffect = enemy.get_node_or_null(NodePath(String(StatusEffect.NODE_NAME))) as StatusEffect
		if status != null:
			status.remove_effect(_effect_id)
	_rooted_enemies.clear()


func _find_nearest_enemy_ahead(caster: Node2D, facing_dir: int) -> BaseEnemy:
	if caster == null or get_tree() == null:
		return null
	var origin: Vector2 = caster.global_position
	var nearest: BaseEnemy = null
	var nearest_dist_sq: float = target_range * target_range

	var scene_root: Node = get_tree().current_scene
	if scene_root == null:
		return null

	var candidates: Array[BaseEnemy] = []
	_collect_enemies(scene_root, candidates)

	for enemy: BaseEnemy in candidates:
		if not is_instance_valid(enemy) or enemy.current_state == BaseEnemy.State.DEAD:
			continue
		var delta_pos: Vector2 = enemy.global_position - origin
		if delta_pos.x * float(facing_dir) < -8.0:
			continue
		if absf(delta_pos.y) > target_vertical_tolerance:
			continue
		var dist_sq: float = delta_pos.length_squared()
		if dist_sq <= nearest_dist_sq:
			nearest_dist_sq = dist_sq
			nearest = enemy

	return nearest


func _collect_enemies(node: Node, out_list: Array[BaseEnemy]) -> void:
	if node is BaseEnemy:
		out_list.append(node as BaseEnemy)
	for child: Node in node.get_children():
		_collect_enemies(child, out_list)


func _snap_to_floor(ray_origin: Vector2, fallback_pos: Vector2) -> Vector2:
	var space_state: PhysicsDirectSpaceState2D = get_world_2d().direct_space_state
	if space_state == null:
		return fallback_pos
	var query: PhysicsRayQueryParameters2D = PhysicsRayQueryParameters2D.create(
		ray_origin,
		ray_origin + Vector2(0.0, floor_raycast_distance),
		1 # Layer 1: world solid floor
	)
	query.collide_with_areas = false
	query.collide_with_bodies = true
	var hit: Dictionary = space_state.intersect_ray(query)
	if not hit.is_empty():
		return hit["position"] as Vector2
	return fallback_pos


func _resolve_enemy(target: Node) -> Node:
	if target.is_in_group(RoomManager.PLAYER_GROUP):
		return null
	if target is BaseEnemy:
		return target
	var parent_node: Node = target.get_parent()
	if parent_node is BaseEnemy:
		return parent_node
	return null


func _apply_outline_to_roots() -> void:
	var sprites: Array[AnimatedSprite2D] = [_root_left, _root_center, _root_right]
	for sp: AnimatedSprite2D in sprites:
		if sp == null:
			continue
		var mat: ShaderMaterial = OUTLINE_MATERIAL_RES.duplicate() as ShaderMaterial
		mat.set_shader_parameter(&"outline_color", outline_color)
		mat.set_shader_parameter(&"outline_width", 1.0)
		mat.set_shader_parameter(&"outline_enabled", true)
		mat.set_shader_parameter(&"flash", 0.0)
		sp.material = mat


func _set_hitbox_active(active: bool) -> void:
	if _eruption_hitbox != null:
		_eruption_hitbox.set_deferred(&"monitoring", active)
	if _eruption_shape != null:
		_eruption_shape.set_deferred(&"disabled", not active)


func _set_platform_active(active: bool) -> void:
	if _platform_body != null:
		_platform_body.collision_layer = 1 if active else 0
	if _platform_shape != null:
		_platform_shape.set_deferred(&"disabled", not active)


func _prune_and_register_active_group() -> void:
	var i: int = 0
	while i < _active_groups.size():
		if not is_instance_valid(_active_groups[i]):
			_active_groups.remove_at(i)
		else:
			i += 1
	while _active_groups.size() >= max_active_groups:
		var oldest: Rootsnare = _active_groups.pop_front()
		if is_instance_valid(oldest):
			oldest.force_retract_and_free()
	_active_groups.append(self)


func _play_sfx(stream: AudioStream) -> void:
	if stream == null or _sfx_player == null:
		return
	if stream is AudioStreamMP3:
		(stream as AudioStreamMP3).loop = false
	_sfx_player.stream = stream
	_sfx_player.play()


# ---------------------------------------------------------------------------
# Lightweight Procedural Placeholder Sounds (crack, rumble, wood creak)
# ---------------------------------------------------------------------------

static func _get_crack_sfx() -> AudioStreamWAV:
	if _cached_crack_sfx == null:
		_cached_crack_sfx = _synth_wav(0.11, func(t: float, dur: float) -> float:
			var env: float = pow(1.0 - t / dur, 2.4)
			var noise: float = sin(t * 2741.0) * cos(t * 6113.0)
			return (noise * 0.75 + sin(t * TAU * 190.0) * 0.25) * env * 0.45
		)
	return _cached_crack_sfx


static func _get_rumble_sfx() -> AudioStreamWAV:
	if _cached_rumble_sfx == null:
		_cached_rumble_sfx = _synth_wav(0.28, func(t: float, dur: float) -> float:
			var env: float = sin(clampf(t / dur, 0.0, 1.0) * PI)
			var low: float = sin(t * TAU * 62.0) * 0.6 + sin(t * TAU * 94.0) * 0.3
			var grit: float = sin(t * 1433.0) * cos(t * 2111.0) * 0.25
			return (low + grit) * env * 0.42
		)
	return _cached_rumble_sfx


static func _get_creak_sfx() -> AudioStreamWAV:
	if _cached_creak_sfx == null:
		_cached_creak_sfx = _synth_wav(0.24, func(t: float, dur: float) -> float:
			var env: float = sin(clampf(t / dur, 0.0, 1.0) * PI)
			var freq: float = lerpf(240.0, 135.0, t / dur) + sin(t * 48.0) * 18.0
			var pulse: float = 0.55 + 0.45 * sin(t * TAU * 14.0)
			return sin(t * TAU * freq) * pulse * env * 0.35
		)
	return _cached_creak_sfx


static func _synth_wav(duration: float, sample_fn: Callable) -> AudioStreamWAV:
	var mix_rate: int = 22050
	var count: int = maxi(int(duration * float(mix_rate)), 64)
	var data: PackedByteArray = PackedByteArray()
	data.resize(count * 2)
	for i: int in range(count):
		var t: float = float(i) / float(mix_rate)
		var val: float = clampf(float(sample_fn.call(t, duration)), -1.0, 1.0)
		var s16: int = int(roundf(val * 32767.0))
		data[i * 2] = s16 & 0xFF
		data[i * 2 + 1] = (s16 >> 8) & 0xFF
	var wav: AudioStreamWAV = AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = mix_rate
	wav.stereo = false
	wav.data = data
	return wav
