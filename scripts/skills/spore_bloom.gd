class_name SporeBloom
extends Node2D
## Special Skill "Spore Bloom":
## - Phase 1 (Burst, r=56px): instant radial knockback + 1 damage to enemies, destroys enemy projectiles, expanding ring.
## - Phase 2 (Cloud, r=72px, 4.0s): stays where cast; slows enemies (-40% speed) & deals 1 DoT damage every 0.7s
##   via `StatusEffect`; grants slow passive energy regen to the player standing inside; fades during the last 1s.
## - Cap: strictly 1 cloud active at a time (recasting replaces the previous cloud).

const VFX_BURST_SCENE: PackedScene = preload("res://scenes/props/VfxBurst.tscn")
const CLOUD_EFFECT_PREFIX: StringName = &"spore_bloom_cloud"

static var _active_bloom: SporeBloom = null

@export_group("Phase 1 — Burst")
## Radius of the initial shockwave burst in pixels.
@export_range(16.0, 128.0, 2.0) var burst_radius: float = 56.0
## Instant burst damage dealt to enemies within `burst_radius`.
@export_range(0, 10, 1) var burst_damage: int = 1
## Radial knockback applied to enemies caught in the burst.
@export_range(40.0, 320.0, 5.0) var burst_knockback_x: float = 185.0
@export_range(-240.0, -20.0, 5.0) var burst_knockback_y: float = -115.0
## Duration in seconds the burst Area2D remains active to catch overlapping enemies/projectiles.
@export_range(0.04, 0.3, 0.01) var burst_active_duration: float = 0.12
## Expanding ring animation duration in seconds.
@export_range(0.08, 0.6, 0.02) var ring_expand_duration: float = 0.24
@export var ring_color: Color = Color(0.62, 1.0, 0.84, 0.92)
@export_range(0.0, 0.12, 0.01) var burst_hit_stop: float = 0.04
@export_range(0.0, 8.0, 0.25) var burst_shake_strength: float = 3.0
@export_range(0.0, 0.4, 0.02) var burst_shake_duration: float = 0.16

@export_group("Phase 2 — Persistent Cloud")
## Radius of the lingering spore cloud in pixels.
@export_range(24.0, 160.0, 2.0) var cloud_radius: float = 72.0
## Total lifetime of the cloud in seconds.
@export_range(1.0, 12.0, 0.25) var cloud_duration: float = 4.0
## Duration at the end of `cloud_duration` over which the cloud, light, and particles fade out.
@export_range(0.25, 2.5, 0.05) var fade_out_duration: float = 1.0
## Movement slow applied to enemies inside the cloud (0.40 = -40% speed).
@export_range(0.05, 0.8, 0.05) var enemy_slow_fraction: float = 0.40
## Damage dealt per DoT tick to enemies inside the cloud.
@export_range(1, 10, 1) var enemy_dot_damage: int = 1
## Interval in seconds between DoT damage ticks inside the cloud.
@export_range(0.2, 3.0, 0.05) var enemy_dot_interval: float = 0.7
## Bonus slow energy regeneration per second while the player stands inside their own cloud.
@export_range(0.0, 25.0, 0.5) var player_cloud_energy_regen: float = 6.0

var _owner_player: Player = null
var _effect_id: StringName = CLOUD_EFFECT_PREFIX
var _elapsed: float = 0.0
var _burst_active: bool = true
var _ring_elapsed: float = 0.0
var _burst_hit_enemies: Array[Node] = []
var _enemies_in_cloud: Array[Node] = []
var _player_in_cloud: bool = false
var _cloud_material: ShaderMaterial = null
var _initial_light_energy: float = 0.65
var _fading_started: bool = false

@onready var _cloud_visual: ColorRect = $CloudVisual
@onready var _cloud_sprites: Node2D = get_node_or_null("CloudSprites") as Node2D
@onready var _burst_ring_sprite: AnimatedSprite2D = get_node_or_null("BurstRingSprite") as AnimatedSprite2D
@onready var _burst_area: Area2D = $BurstArea
@onready var _burst_shape: CollisionShape2D = $BurstArea/CollisionShape2D
@onready var _cloud_area: Area2D = $CloudArea
@onready var _cloud_shape: CollisionShape2D = $CloudArea/CollisionShape2D
@onready var _particles: GPUParticles2D = $SporeParticles
@onready var _light: LampFlicker = $PointLight2D


func _ready() -> void:
	# Enforce cap: only 1 active Spore Bloom cloud at a time; recasting replaces the old one.
	if _active_bloom != null and is_instance_valid(_active_bloom) and _active_bloom != self:
		_active_bloom.replace_and_free()
	_active_bloom = self
	_effect_id = StringName("%s_%d" % [String(CLOUD_EFFECT_PREFIX), get_instance_id()])

	# Sync exported radii onto collision shapes.
	if _burst_shape != null and _burst_shape.shape is CircleShape2D:
		(_burst_shape.shape as CircleShape2D).radius = burst_radius
	if _cloud_shape != null and _cloud_shape.shape is CircleShape2D:
		(_cloud_shape.shape as CircleShape2D).radius = cloud_radius

	# Duplicate cloud shader material per instance so fade uniform never leaks.
	if _cloud_visual != null and _cloud_visual.material is ShaderMaterial:
		_cloud_material = (_cloud_visual.material as ShaderMaterial).duplicate() as ShaderMaterial
		_cloud_visual.material = _cloud_material
		_cloud_material.set_shader_parameter(&"fade", 1.0)

	if _light != null:
		_initial_light_energy = _light.base_energy

	if _burst_ring_sprite != null:
		_burst_ring_sprite.play(&"burst_ring")
		_burst_ring_sprite.animation_finished.connect(_on_burst_ring_finished, CONNECT_ONE_SHOT)

	_burst_area.body_entered.connect(_on_burst_body_entered)
	_burst_area.area_entered.connect(_on_burst_area_entered)
	_cloud_area.body_entered.connect(_on_cloud_body_entered)
	_cloud_area.body_exited.connect(_on_cloud_body_exited)
	_cloud_area.area_entered.connect(_on_cloud_area_entered)
	_cloud_area.area_exited.connect(_on_cloud_area_exited)

	Juice.screen_shake(burst_shake_strength, burst_shake_duration)
	Juice.flash_screen(Color(0.45, 0.98, 0.78, 1.0), 0.12, 0.14)

	# Defer an immediate overlap sweep on the first physics frame so stationary enemies/player are caught.
	call_deferred("_sweep_initial_overlaps")


func _exit_tree() -> void:
	_clear_all_cloud_statuses()
	if _active_bloom == self:
		_active_bloom = null


func setup_skill(caster: Node2D, _facing_dir: int, _skill_data: SkillData) -> void:
	_owner_player = caster as Player
	if caster != null:
		# Anchor the cloud centered slightly above the player's feet where it was cast.
		global_position = (caster.global_position + Vector2(0.0, -10.0)).round()


## Immediately removes all cloud statuses and frees this cloud (called when recasting replaces it).
func replace_and_free() -> void:
	_clear_all_cloud_statuses()
	if _active_bloom == self:
		_active_bloom = null
	queue_free()


func _physics_process(delta: float) -> void:
	_elapsed += delta

	# Phase 1: Expanding shockwave ring & brief burst hitbox window.
	if _ring_elapsed < ring_expand_duration:
		_ring_elapsed = minf(_ring_elapsed + delta, ring_expand_duration)
		queue_redraw()
	elif _burst_active:
		queue_redraw()

	if _burst_active and _elapsed >= burst_active_duration:
		_burst_active = false
		_burst_area.set_deferred(&"monitoring", false)
		if _burst_shape != null:
			_burst_shape.set_deferred(&"disabled", true)

	# Phase 2: Maintain slow + DoT on enemies inside cloud, slow regen on player inside cloud.
	_update_cloud_occupants(delta)

	# Fade out smoothly over the final second of the cloud.
	var remaining: float = cloud_duration - _elapsed
	if remaining <= fade_out_duration:
		var fade_t: float = clampf(remaining / maxf(fade_out_duration, 0.01), 0.0, 1.0)
		if not _fading_started:
			_fading_started = true
			if _particles != null:
				_particles.emitting = false
			if _cloud_sprites != null:
				for child: Node in _cloud_sprites.get_children():
					if child is AnimatedSprite2D:
						(child as AnimatedSprite2D).play(&"cloud_dissipate")
		if _cloud_material != null:
			_cloud_material.set_shader_parameter(&"fade", fade_t)
		if _cloud_sprites != null:
			_cloud_sprites.modulate.a = fade_t
		if _light != null:
			_light.base_energy = _initial_light_energy * fade_t

	if _elapsed >= cloud_duration:
		_clear_all_cloud_statuses()
		queue_free()


func _draw() -> void:
	if _ring_elapsed >= ring_expand_duration:
		return
	var progress: float = clampf(_ring_elapsed / maxf(ring_expand_duration, 0.01), 0.0, 1.0)
	var eased: float = 1.0 - pow(1.0 - progress, 2.0)
	var radius: float = roundf(lerpf(8.0, burst_radius, eased))
	var alpha: float = (1.0 - progress) * ring_color.a
	# Quantize ring alpha into 4 crisp pixel-art steps.
	var stepped_alpha: float = floorf(alpha * 4.0 + 0.5) / 4.0
	if stepped_alpha <= 0.0:
		return
	var col: Color = Color(ring_color.r, ring_color.g, ring_color.b, stepped_alpha)
	draw_arc(Vector2.ZERO, radius, 0.0, TAU, 32, col, 2.0, false)
	if radius > 12.0:
		var inner_col: Color = Color(0.88, 1.0, 0.94, stepped_alpha * 0.6)
		draw_arc(Vector2.ZERO, radius - 3.0, 0.0, TAU, 24, inner_col, 1.0, false)


func _on_burst_ring_finished() -> void:
	if _burst_ring_sprite != null and is_instance_valid(_burst_ring_sprite):
		_burst_ring_sprite.visible = false


func _sweep_initial_overlaps() -> void:
	if not is_inside_tree():
		return
	for body: Node2D in _burst_area.get_overlapping_bodies():
		_on_burst_body_entered(body)
	for area: Area2D in _burst_area.get_overlapping_areas():
		_on_burst_area_entered(area)
	for body: Node2D in _cloud_area.get_overlapping_bodies():
		_on_cloud_body_entered(body)
	for area: Area2D in _cloud_area.get_overlapping_areas():
		_on_cloud_area_entered(area)


# ---------------------------------------------------------------------------
# Phase 1: Burst Knockback & Projectile Destruction
# ---------------------------------------------------------------------------

func _on_burst_body_entered(body: Node2D) -> void:
	if not _burst_active or body == null:
		return
	_try_burst_enemy(body)


func _on_burst_area_entered(area: Area2D) -> void:
	if not _burst_active or area == null:
		return
	if _is_enemy_projectile(area):
		_destroy_enemy_projectile(area)
		return
	_try_burst_enemy(area)


func _try_burst_enemy(target: Node) -> void:
	var receiver: Node = _resolve_enemy(target)
	if receiver == null or _burst_hit_enemies.has(receiver):
		return
	_burst_hit_enemies.append(receiver)

	var dir_x: float = 1.0
	if receiver is Node2D and (receiver as Node2D).global_position.x < global_position.x:
		dir_x = -1.0
	var kb: Vector2 = Vector2(dir_x * burst_knockback_x, burst_knockback_y)
	receiver.call("take_damage", burst_damage, kb, global_position)
	GameState.notify_combat_activity()
	if burst_hit_stop > 0.0:
		Juice.hit_stop(burst_hit_stop)


func _is_enemy_projectile(area: Area2D) -> bool:
	if area is EnemySporeProjectile or area is BossSporeOrb:
		return true
	if area.is_in_group(&"enemy_projectiles"):
		return true
	# Any standalone Layer-5 hitbox that isn't an enemy's melee/contact body area.
	if (area.collision_layer & 16) != 0 and not (area.get_parent() is BaseEnemy):
		if area.has_method("launch") or area.name.to_lower().contains("projectile") or area.name.to_lower().contains("orb"):
			return true
	return false


func _destroy_enemy_projectile(projectile: Area2D) -> void:
	if not is_instance_valid(projectile):
		return
	var pop_pos: Vector2 = projectile.global_position
	var host: Node = get_parent()
	if host != null:
		var vfx: VfxBurst = VFX_BURST_SCENE.instantiate() as VfxBurst
		if vfx != null:
			vfx.global_position = pop_pos.round()
			vfx.setup(&"spore_burst")
			host.add_child(vfx)
	projectile.queue_free()


# ---------------------------------------------------------------------------
# Phase 2: Persistent Cloud Slow, DoT & Player Energy Regen
# ---------------------------------------------------------------------------

func _on_cloud_body_entered(body: Node2D) -> void:
	if body == null:
		return
	if body is Player:
		_player_in_cloud = true
		return
	var enemy: Node = _resolve_enemy(body)
	if enemy != null and not _enemies_in_cloud.has(enemy):
		_enemies_in_cloud.append(enemy)
		_apply_cloud_status_to(enemy)


func _on_cloud_body_exited(body: Node2D) -> void:
	if body == null:
		return
	if body is Player:
		_player_in_cloud = false
		return
	var enemy: Node = _resolve_enemy(body)
	if enemy != null and _enemies_in_cloud.has(enemy):
		_enemies_in_cloud.erase(enemy)
		_remove_cloud_status_from(enemy)


func _on_cloud_area_entered(area: Area2D) -> void:
	if area == null:
		return
	var enemy: Node = _resolve_enemy(area)
	if enemy != null and not _enemies_in_cloud.has(enemy):
		_enemies_in_cloud.append(enemy)
		_apply_cloud_status_to(enemy)


func _on_cloud_area_exited(area: Area2D) -> void:
	if area == null:
		return
	var enemy: Node = _resolve_enemy(area)
	if enemy != null and _enemies_in_cloud.has(enemy):
		# Only remove if the enemy's main body is no longer overlapping the cloud.
		if enemy is Node2D and not _cloud_area.get_overlapping_bodies().has(enemy):
			_enemies_in_cloud.erase(enemy)
			_remove_cloud_status_from(enemy)


func _update_cloud_occupants(delta: float) -> void:
	# Player inside own cloud receives slow bonus energy regen (never damaged).
	if _player_in_cloud and player_cloud_energy_regen > 0.0:
		GameState.add_energy(player_cloud_energy_regen * delta)

	# Keep slow & DoT refreshed on every live enemy standing inside the cloud.
	var i: int = 0
	while i < _enemies_in_cloud.size():
		var enemy: Node = _enemies_in_cloud[i]
		if not is_instance_valid(enemy) or (enemy is BaseEnemy and (enemy as BaseEnemy).current_state == BaseEnemy.State.DEAD):
			_enemies_in_cloud.remove_at(i)
			continue
		_apply_cloud_status_to(enemy)
		i += 1


func _apply_cloud_status_to(enemy: Node) -> void:
	var status: StatusEffect = StatusEffect.get_or_create(enemy)
	if status == null:
		return
	status.apply_slow(_effect_id, enemy_slow_fraction, 0.35)
	status.apply_dot(_effect_id, enemy_dot_damage, enemy_dot_interval, 0.85, false)


func _remove_cloud_status_from(enemy: Node) -> void:
	if not is_instance_valid(enemy):
		return
	var status: StatusEffect = enemy.get_node_or_null(NodePath(String(StatusEffect.NODE_NAME))) as StatusEffect
	if status != null:
		status.remove_effect(_effect_id)


func _clear_all_cloud_statuses() -> void:
	for enemy: Node in _enemies_in_cloud:
		_remove_cloud_status_from(enemy)
	_enemies_in_cloud.clear()
	_player_in_cloud = false


func _resolve_enemy(target: Node) -> Node:
	if target == null or target.is_in_group(RoomManager.PLAYER_GROUP):
		return null
	if target is BaseEnemy:
		return target
	var parent_node: Node = target.get_parent()
	if parent_node is BaseEnemy:
		return parent_node
	if target.has_method("take_damage") and not (target is EnemySporeProjectile) and not (target is BossSporeOrb):
		return target
	return null
