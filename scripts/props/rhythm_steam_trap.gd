class_name RhythmSteamTrap
extends Node2D
## Rhythmic foundry furnace vent that cycles through IDLE -> TELEGRAPH -> ACTIVE scalding jet.

enum TrapPhase {
	IDLE,
	TELEGRAPH,
	ACTIVE,
}

@export var idle_duration: float = 1.6
@export var telegraph_duration: float = 0.55
@export var active_duration: float = 0.75
@export var phase_offset: float = 0.0
@export var damage: int = 1

var _phase: TrapPhase = TrapPhase.IDLE
var _timer: float = 0.0

@onready var _hazard_area: Area2D = $HazardArea
@onready var _hazard_shape: CollisionShape2D = $HazardArea/CollisionShape2D
@onready var _jet_visual: ColorRect = $JetVisual
@onready var _vent_glow: ColorRect = $VentBase/VentGlow
@onready var _steam_particles: CPUParticles2D = $SteamParticles


func _ready() -> void:
	if _hazard_area != null:
		_hazard_area.collision_layer = 16 # Layer 5: enemy_hitbox
		_hazard_area.collision_mask = 0
		_hazard_area.set_meta(&"damage", damage)
		if "damage" in _hazard_area:
			_hazard_area.set("damage", damage)

	_set_phase(TrapPhase.IDLE)
	_timer = maxf(idle_duration - fmod(maxf(phase_offset, 0.0), idle_duration), 0.1)


func _physics_process(delta: float) -> void:
	_timer -= delta
	if _phase == TrapPhase.TELEGRAPH and _vent_glow != null:
		var flicker: float = 0.55 + 0.45 * sin(Time.get_ticks_msec() * 0.03)
		_vent_glow.color = Color(1.0, 0.58, 0.16, flicker)

	if _timer <= 0.0:
		match _phase:
			TrapPhase.IDLE:
				_set_phase(TrapPhase.TELEGRAPH)
			TrapPhase.TELEGRAPH:
				_set_phase(TrapPhase.ACTIVE)
			TrapPhase.ACTIVE:
				_set_phase(TrapPhase.IDLE)


func _set_phase(next_phase: TrapPhase) -> void:
	_phase = next_phase
	match _phase:
		TrapPhase.IDLE:
			_timer = idle_duration
			_set_hazard_active(false)
			if _jet_visual != null:
				_jet_visual.visible = false
			if _vent_glow != null:
				_vent_glow.color = Color(0.55, 0.24, 0.12, 0.35)
			if _steam_particles != null:
				_steam_particles.emitting = false
		TrapPhase.TELEGRAPH:
			_timer = telegraph_duration
			_set_hazard_active(false)
			if _jet_visual != null:
				_jet_visual.visible = true
				_jet_visual.color = Color(1.0, 0.72, 0.28, 0.22)
			if _steam_particles != null:
				_steam_particles.emitting = true
		TrapPhase.ACTIVE:
			_timer = active_duration
			_set_hazard_active(true)
			if _jet_visual != null:
				_jet_visual.visible = true
				_jet_visual.color = Color(1.0, 0.54, 0.22, 0.78)
			if _vent_glow != null:
				_vent_glow.color = Color(1.0, 0.86, 0.42, 1.0)
			if _steam_particles != null:
				_steam_particles.emitting = true


func _set_hazard_active(active: bool) -> void:
	if _hazard_area != null:
		_hazard_area.set_deferred(&"monitorable", active)
		_hazard_area.set_deferred(&"monitoring", active)
	if _hazard_shape != null:
		_hazard_shape.set_deferred(&"disabled", not active)
