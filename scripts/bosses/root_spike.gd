class_name RootSpike
extends Node2D
## Erupting floor root hazard summoned by The Rootmother.
##
## Plays a floor telegraph (`telegraph_duration`, default 0.8s) before erupting
## upward with an active `enemy_hitbox` Area2D, then retracts and frees itself.

@export var telegraph_duration: float = 0.8
@export var active_duration: float = 0.38
@export var retract_duration: float = 0.24
@export_range(1, 5, 1) var damage: int = 1

@onready var _telegraph_visual: Node2D = $TelegraphVisual
@onready var _spike_visual: Node2D = $SpikeVisual
@onready var _spike_sprite: AnimatedSprite2D = $SpikeVisual/SpikeSprite
@onready var _damage_area: ContactHitbox = $DamageArea
@onready var _damage_shape: CollisionShape2D = $DamageArea/CollisionShape2D
@onready var _anim_player: AnimationPlayer = $AnimationPlayer


func _ready() -> void:
	_damage_area.damage = damage
	_set_hitbox_enabled(false)
	_spike_visual.visible = false
	_telegraph_visual.visible = true
	_run_sequence()


## Allows the boss to configure exact exported timings before entering the scene tree.
func configure(telegraph: float, active: float = -1.0, retract: float = -1.0) -> void:
	telegraph_duration = maxf(telegraph, 0.1)
	if active > 0.0:
		active_duration = active
	if retract > 0.0:
		retract_duration = retract


func _run_sequence() -> void:
	# 1. Telegraph warning on the floor (default 0.8s).
	_anim_player.speed_scale = 0.8 / maxf(telegraph_duration, 0.05)
	_anim_player.play(&"telegraph")
	await _anim_player.animation_finished
	if not is_inside_tree():
		return

	# 2. Erupt upward with active hitbox.
	_telegraph_visual.visible = false
	_spike_visual.visible = true
	_spike_sprite.frame = 0
	_spike_sprite.play(&"root_spike_erupt")
	_set_hitbox_enabled(true)
	_anim_player.speed_scale = 0.38 / maxf(active_duration, 0.05)
	_anim_player.play(&"erupt")
	await _anim_player.animation_finished
	if not is_inside_tree():
		return

	# 3. Retract cleanly into the floor.
	_set_hitbox_enabled(false)
	_spike_sprite.frame = 0
	_spike_sprite.play(&"root_spike_retract")
	_anim_player.speed_scale = 0.24 / maxf(retract_duration, 0.05)
	_anim_player.play(&"retract")
	await _anim_player.animation_finished
	if is_inside_tree():
		queue_free()


func _set_hitbox_enabled(enabled: bool) -> void:
	_damage_area.set_deferred(&"monitoring", enabled)
	_damage_area.set_deferred(&"monitorable", enabled)
	_damage_shape.set_deferred(&"disabled", not enabled)
