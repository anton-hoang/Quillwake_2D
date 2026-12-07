class_name BaseEnemy
extends CharacterBody2D
## Base CharacterBody2D class for Mosswake enemies.
##
## Provides health, hurtbox, contact damage Area2D, knockback handling,
## hit-flash feedback, one-shot death burst particles, weighted drop table,
## and a simple finite state machine (`PATROL`, `CHASE`, `ATTACK`, `HURT`, `DEAD`).

enum State {
	PATROL,
	CHASE,
	ATTACK,
	HURT,
	DEAD,
}

signal health_changed(current_hp: int, max_hp: int)
signal enemy_died(enemy: BaseEnemy)

@export_group("Vitals & Combat")
@export_range(1, 100, 1) var max_health: int = 3
@export_range(0, 5, 1) var contact_damage: int = 1
## 0.0 = takes full knockback; 1.0 = completely immune to knockback.
@export_range(0.0, 1.0, 0.05) var knockback_resistance: float = 0.0
## When true (e.g., bosses), immune to full Root CC and takes a brief stagger instead.
@export var boss_immune: bool = false
@export var hurt_stun_duration: float = 0.16
@export_range(0.02, 0.5, 0.01) var hit_flash_duration: float = 0.12

@export_group("Outline & Hit Flash")
## Pixel outline color for enemies (dark red-brown for instant readability).
@export var outline_color: Color = Color(0.28, 0.08, 0.07, 1.0)
## Outline thickness in texture pixels.
@export_range(0.0, 3.0, 1.0) var outline_width: float = 1.0
## Enables or disables the enemy pixel outline.
@export var outline_enabled: bool = true
## Hit-flash tint color applied on damage.
@export var hit_flash_color: Color = Color(1.0, 0.96, 0.90, 1.0)

@export_group("Movement & AI")
@export var uses_gravity: bool = true
@export var gravity: float = 900.0
@export var max_fall_speed: float = 360.0
@export var chase_range: float = 130.0
@export var attack_range: float = 40.0
@export var attack_cooldown: float = 1.2

@export_group("Death & Drops")
@export var death_particle_color: Color = Color(0.55, 0.92, 0.58, 1.0)
@export var drop_table: Array[DropEntry] = []

@export_group("Audio & Telegraph")
@export var hurt_sfx: AudioStream = null
@export var death_sfx: AudioStream = null
@export var telegraph_sfx: AudioStream = null
@export var telegraph_flash_color: Color = Color(1.0, 0.86, 0.34, 1.0)
@export var telegraph_marker_offset: Vector2 = Vector2(0.0, -24.0)

const DEFAULT_ENEMY_HURT_SFX: String = "res://assets/audio/sfx/sfx_enemy_hurt.wav"
const DEFAULT_ENEMY_DEATH_SFX: String = "res://assets/audio/sfx/sfx_enemy_death.wav"
const DEFAULT_ENEMY_TELEGRAPH_SFX: String = "res://assets/audio/sfx/sfx_enemy_telegraph.wav"

var health: int = 3
var current_state: State = State.PATROL
var facing_direction: int = 1
var target_player: Node2D = null

var _hurt_timer: float = 0.0
var _flash_timer: float = 0.0
var _attack_cooldown_timer: float = 0.0
var _visual_node: CanvasItem = null
var _visual_base_modulate: Color = Color.WHITE
var _contact_area: Area2D = null
var _outline_materials: Array[ShaderMaterial] = []
var _flash_tween: Tween = null
var _telegraph_label: Label = null
var _telegraph_tween: Tween = null
var status_effect: StatusEffect = null


func _ready() -> void:
	collision_layer = 4 # Layer 3: enemy
	collision_mask = 1  # Layer 1: world
	health = max_health
	status_effect = StatusEffect.get_or_create(self)

	_visual_node = get_node_or_null("Visual") as CanvasItem
	if _visual_node != null:
		_visual_base_modulate = _visual_node.modulate
		_setup_outline_materials(_visual_node)

	_contact_area = get_node_or_null("ContactDamageArea") as Area2D
	if _contact_area != null:
		_contact_area.collision_layer = 16 # Layer 5: enemy_hitbox
		_contact_area.collision_mask = 0
		_contact_area.set_meta(&"damage", contact_damage)
		if "damage" in _contact_area:
			_contact_area.set("damage", contact_damage)

	var hurtbox: Area2D = get_node_or_null("Hurtbox") as Area2D
	if hurtbox != null:
		hurtbox.collision_layer = 4 # Layer 3: enemy
		hurtbox.collision_mask = 8  # Layer 4: player_hitbox

	_load_default_enemy_audio()
	_on_enemy_ready()
	health_changed.emit(health, max_health)


func _physics_process(delta: float) -> void:
	var speed_mult: float = get_speed_multiplier()
	if _attack_cooldown_timer > 0.0:
		_attack_cooldown_timer = maxf(_attack_cooldown_timer - delta * speed_mult, 0.0)

	_update_hit_flash(delta)
	_refresh_target_player()

	if current_state == State.DEAD:
		return

	if uses_gravity and not is_on_floor():
		velocity.y = minf(velocity.y + gravity * delta, max_fall_speed)

	# Rooted enemies cannot move or execute attacks (they remain pinned in place).
	if is_rooted():
		velocity.x = 0.0
		if not uses_gravity:
			velocity.y = 0.0
		if current_state == State.HURT:
			_hurt_timer = maxf(_hurt_timer - delta, 0.0)
			if _hurt_timer <= 0.0:
				change_state(State.PATROL)
		move_and_slide()
		return

	match current_state:
		State.PATROL:
			_state_patrol(delta)
		State.CHASE:
			_state_chase(delta)
		State.ATTACK:
			_state_attack(delta)
		State.HURT:
			_state_hurt(delta)

	var saved_velocity: Vector2 = velocity
	var apply_slow_move: bool = speed_mult < 0.999 and current_state != State.HURT
	if apply_slow_move:
		velocity.x *= speed_mult
		if not uses_gravity:
			velocity.y *= speed_mult

	move_and_slide()

	if apply_slow_move and current_state == State.ATTACK and not is_on_wall():
		velocity.x = saved_velocity.x


## Returns the active StatusEffect speed multiplier (1.0 = normal, 0.6 = -40% slow, 0.0 = rooted).
func get_speed_multiplier() -> float:
	return status_effect.get_speed_multiplier() if status_effect != null else 1.0


## Returns true while pinned by a Root status effect.
func is_rooted() -> bool:
	return status_effect != null and status_effect.is_rooted()


## Applies a Root status (cancelling any active attack), or a brief stagger if `boss_immune` is true.
## Returns true if rooted, false if immune/staggered or dead.
func apply_root_or_stagger(effect_id: StringName, root_duration: float, stagger_duration: float = 0.35) -> bool:
	if current_state == State.DEAD:
		return false

	if boss_immune:
		_attack_cooldown_timer = maxf(_attack_cooldown_timer, stagger_duration)
		_trigger_hit_flash()
		return false

	# Cancel active attack animation/state immediately when rooted.
	if current_state == State.ATTACK:
		var anim_player: AnimationPlayer = get_node_or_null("AnimationPlayer") as AnimationPlayer
		if anim_player != null:
			anim_player.stop()
		change_state(State.PATROL)

	velocity.x = 0.0
	if not uses_gravity:
		velocity.y = 0.0

	if status_effect == null:
		status_effect = StatusEffect.get_or_create(self)
	if status_effect != null:
		status_effect.apply_root(effect_id, root_duration)
	return true


## Transitions between FSM states with enter/exit hooks.
func change_state(new_state: State) -> void:
	if new_state == current_state:
		return
	var previous: State = current_state
	_exit_state(previous)
	current_state = new_state
	_enter_state(new_state, previous)


## Applies melee/skill damage, knockback, hit flash, and death handling.
func take_damage(amount: int, knockback: Vector2 = Vector2.ZERO, _source_position: Vector2 = Vector2.ZERO) -> void:
	if amount <= 0 or current_state == State.DEAD:
		return

	health = maxi(health - amount, 0)
	health_changed.emit(health, max_health)
	_trigger_hit_flash()
	var dmg_color: Color = Color(1.0, 0.86, 0.34, 1.0) if amount >= 2 else Color(0.98, 0.96, 0.92, 1.0)
	Juice.spawn_floating_text(get_parent(), global_position + Vector2(0.0, -20.0), str(amount), dmg_color)
	if health > 0:
		play_one_shot_sfx(hurt_sfx, -3.0, 0.08)

	var scaled_kb: Vector2 = knockback * (1.0 - knockback_resistance)
	if not scaled_kb.is_zero_approx():
		velocity = scaled_kb

	if health <= 0:
		_die()
	elif knockback_resistance < 0.95 and hurt_stun_duration > 0.0:
		_hurt_timer = hurt_stun_duration
		change_state(State.HURT)


## Sets horizontal facing direction (-1 or 1) and flips the visual root if present.
func set_facing_direction(direction: int) -> void:
	var next_dir: int = -1 if direction < 0 else 1
	if next_dir == facing_direction:
		return
	facing_direction = next_dir
	_on_facing_changed(facing_direction)


## Returns distance to the active player, or INF if none exists.
func get_distance_to_player() -> float:
	if target_player == null or not is_instance_valid(target_player):
		return INF
	return global_position.distance_to(target_player.global_position)


# ---------------------------------------------------------------------------
# Virtual Hooks for Subclasses
# ---------------------------------------------------------------------------

func _on_enemy_ready() -> void:
	pass


func _enter_state(_state: State, _previous_state: State) -> void:
	pass


func _exit_state(_state: State) -> void:
	pass


func _state_patrol(_delta: float) -> void:
	pass


func _state_chase(_delta: float) -> void:
	pass


func _state_attack(_delta: float) -> void:
	pass


func _state_hurt(delta: float) -> void:
	velocity.x = move_toward(velocity.x, 0.0, 520.0 * delta)
	_hurt_timer -= delta
	if _hurt_timer <= 0.0:
		change_state(State.CHASE if get_distance_to_player() <= chase_range else State.PATROL)


func _on_facing_changed(new_facing: int) -> void:
	if _visual_node is Node2D:
		(_visual_node as Node2D).scale.x = float(new_facing)


# ---------------------------------------------------------------------------
# Internal Helpers
# ---------------------------------------------------------------------------

func _refresh_target_player() -> void:
	if target_player != null and is_instance_valid(target_player):
		return
	var players: Array[Node] = get_tree().get_nodes_in_group(RoomManager.PLAYER_GROUP)
	if not players.is_empty() and players[0] is Node2D:
		target_player = players[0] as Node2D


func _setup_outline_materials(root_visual: CanvasItem) -> void:
	_outline_materials.clear()
	_collect_and_bind_outline_material(root_visual)


func _collect_and_bind_outline_material(node: Node) -> void:
	if node is CanvasItem:
		var item: CanvasItem = node as CanvasItem
		if item.material is ShaderMaterial:
			var mat: ShaderMaterial = (item.material as ShaderMaterial).duplicate() as ShaderMaterial
			item.material = mat
			mat.set_shader_parameter(&"outline_color", outline_color)
			mat.set_shader_parameter(&"outline_width", outline_width)
			mat.set_shader_parameter(&"outline_enabled", outline_enabled)
			mat.set_shader_parameter(&"flash_color", hit_flash_color)
			mat.set_shader_parameter(&"flash", 0.0)
			_outline_materials.append(mat)
	for child: Node in node.get_children():
		_collect_and_bind_outline_material(child)


func _trigger_hit_flash(custom_color: Color = hit_flash_color, custom_duration: float = -1.0) -> void:
	var duration: float = custom_duration if custom_duration > 0.0 else maxf(hit_flash_duration, 0.01)
	if not _outline_materials.is_empty():
		if _flash_tween != null and _flash_tween.is_valid():
			_flash_tween.kill()
		_flash_tween = create_tween()
		_flash_tween.set_ignore_time_scale(true)
		_flash_tween.set_parallel(true)
		for mat: ShaderMaterial in _outline_materials:
			mat.set_shader_parameter(&"flash_color", custom_color)
			mat.set_shader_parameter(&"flash", 1.0)
			_flash_tween.tween_property(mat, "shader_parameter/flash", 0.0, duration)
		return

	_flash_timer = duration
	if _visual_node != null:
		_visual_node.modulate = Color(2.2, 2.0, 1.6, 1.0) if custom_color != hit_flash_color else Color(2.4, 2.4, 2.4, 1.0)


## Shows a crisp `!` warning indicator, flashes the enemy in `flash_color`, and plays telegraph SFX.
func play_telegraph(duration: float = 0.28, flash_color: Color = telegraph_flash_color) -> void:
	var clamped_dur: float = maxf(duration, 0.08)
	_trigger_hit_flash(flash_color, clamped_dur * 0.85)
	play_one_shot_sfx(telegraph_sfx, -6.0, 0.06)

	if _telegraph_label == null:
		_telegraph_label = Label.new()
		_telegraph_label.name = "TelegraphMarker"
		_telegraph_label.text = "!"
		_telegraph_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_telegraph_label.add_theme_font_size_override(&"font_size", 8)
		_telegraph_label.add_theme_color_override(&"font_color", Color(1.0, 0.90, 0.36, 1.0))
		_telegraph_label.add_theme_color_override(&"font_outline_color", Color(0.10, 0.06, 0.04, 1.0))
		_telegraph_label.add_theme_constant_override(&"outline_size", 2)
		_telegraph_label.z_index = 20
		add_child(_telegraph_label)

	_telegraph_label.visible = true
	_telegraph_label.modulate = Color(1.0, 1.0, 1.0, 1.0)
	_telegraph_label.position = (telegraph_marker_offset + Vector2(-4.0, 3.0)).round()

	if _telegraph_tween != null and _telegraph_tween.is_valid():
		_telegraph_tween.kill()
	_telegraph_tween = create_tween()
	_telegraph_tween.tween_property(_telegraph_label, "position:y", roundf(telegraph_marker_offset.y - 3.0), clamped_dur * 0.45) \
		.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_telegraph_tween.tween_property(_telegraph_label, "modulate:a", 0.0, clamped_dur * 0.55)
	_telegraph_tween.tween_callback(_hide_telegraph_marker)


func _hide_telegraph_marker() -> void:
	if _telegraph_label != null:
		_telegraph_label.visible = false


## Plays a positional one-shot SFX detached onto the parent node so it survives `queue_free()`.
func play_one_shot_sfx(stream: AudioStream, volume_db: float = -2.0, pitch_jitter: float = 0.06) -> void:
	if stream == null:
		return
	var host: Node = get_parent() if get_parent() != null else self
	var player: AudioStreamPlayer2D = AudioStreamPlayer2D.new()
	player.bus = "SFX" if AudioServer.get_bus_index(&"SFX") >= 0 else "Master"
	player.stream = stream
	player.volume_db = volume_db
	player.pitch_scale = 1.0 + randf_range(-pitch_jitter, pitch_jitter)
	player.global_position = global_position
	host.add_child(player)
	player.finished.connect(player.queue_free)
	player.play()


func _load_default_enemy_audio() -> void:
	if hurt_sfx == null and ResourceLoader.exists(DEFAULT_ENEMY_HURT_SFX):
		hurt_sfx = load(DEFAULT_ENEMY_HURT_SFX) as AudioStream
	if death_sfx == null and ResourceLoader.exists(DEFAULT_ENEMY_DEATH_SFX):
		death_sfx = load(DEFAULT_ENEMY_DEATH_SFX) as AudioStream
	if telegraph_sfx == null and ResourceLoader.exists(DEFAULT_ENEMY_TELEGRAPH_SFX):
		telegraph_sfx = load(DEFAULT_ENEMY_TELEGRAPH_SFX) as AudioStream


func _update_hit_flash(delta: float) -> void:
	if _flash_timer <= 0.0:
		return
	_flash_timer -= delta
	if _flash_timer <= 0.0 and _visual_node != null:
		_visual_node.modulate = _visual_base_modulate


func _die() -> void:
	_hide_telegraph_marker()
	play_one_shot_sfx(death_sfx, -1.5, 0.06)
	change_state(State.DEAD)
	velocity = Vector2.ZERO
	if _contact_area != null:
		_contact_area.set_deferred(&"monitoring", false)
		_contact_area.set_deferred(&"monitorable", false)
	var hurtbox: Area2D = get_node_or_null("Hurtbox") as Area2D
	if hurtbox != null:
		hurtbox.set_deferred(&"monitoring", false)
		hurtbox.set_deferred(&"monitorable", false)
	if not _on_death_started():
		_finalize_death()


## Override in subclasses to play a custom death animation, then call `_finalize_death()`.
func _on_death_started() -> bool:
	return false


func _finalize_death() -> void:
	_spawn_death_effect()
	_spawn_drops()
	enemy_died.emit(self)
	queue_free()


func _spawn_death_effect() -> void:
	var parent_node: Node = get_parent()
	if parent_node == null:
		return

	var burst: CPUParticles2D = CPUParticles2D.new()
	burst.global_position = global_position + Vector2(0.0, -8.0)
	burst.emitting = false
	burst.one_shot = true
	burst.explosiveness = 0.92
	burst.amount = 14
	burst.lifetime = 0.42
	burst.spread = 180.0
	burst.initial_velocity_min = 45.0
	burst.initial_velocity_max = 115.0
	burst.gravity = Vector2(0.0, 260.0)
	burst.scale_amount_min = 2.0
	burst.scale_amount_max = 4.0
	burst.color = death_particle_color
	parent_node.add_child(burst)
	burst.emitting = true
	burst.finished.connect(burst.queue_free)


func _spawn_drops() -> void:
	var parent_node: Node = get_parent()
	if parent_node == null:
		return

	for entry: DropEntry in drop_table:
		if entry == null or entry.pickup_scene == null:
			continue
		if randf() > entry.drop_chance:
			continue
		var count: int = randi_range(entry.min_count, maxi(entry.min_count, entry.max_count))
		for _i: int in range(count):
			var drop_node: Node = entry.pickup_scene.instantiate()
			if drop_node is Node2D:
				var offset: Vector2 = Vector2(randf_range(-10.0, 10.0), randf_range(-12.0, -4.0))
				(drop_node as Node2D).global_position = global_position + offset
			parent_node.call_deferred(&"add_child", drop_node)
