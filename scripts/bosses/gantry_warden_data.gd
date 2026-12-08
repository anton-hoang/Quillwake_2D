class_name GantryWardenData
extends Resource
## Configuration resource and per-phase timing tables for Boss #2: "The Gantry Warden".

@export_group("Vitals & Phases")
@export_range(10, 300, 1) var max_health: int = 60
@export_range(0.1, 0.9, 0.05) var phase2_hp_ratio: float = 0.65
@export_range(0.05, 0.6, 0.05) var phase3_hp_ratio: float = 0.30
@export var phase_speed_multipliers: Array[float] = [1.0, 1.22, 1.45]
@export var phase_idle_gaps: Array[float] = [1.2, 0.85, 0.55]
@export var phase_stagger_damage_thresholds: Array[int] = [18, 15, 13]

@export_group("Core & General Timings")
@export var intro_duration: float = 1.5
@export var stagger_duration: float = 3.0
@export var finisher_stagger_duration: float = 5.0
@export var phase_transition_duration: float = 1.2
@export var death_slowmo_duration: float = 1.0
@export var death_slowmo_scale: float = 0.25
@export var core_hit_stop_duration: float = 0.06
@export var rootsnare_micro_stagger: float = 0.4

@export_group("Weak Point Multipliers")
@export_range(0.05, 1.0, 0.05) var body_damage_multiplier: float = 0.20
@export_range(0.5, 2.0, 0.1) var core_damage_multiplier: float = 1.00

@export_group("Attack Timing Tables (P1, P2, P3)")
@export var hook_sweep_telegraph: Array[float] = [0.7, 0.62, 0.52]
@export var hook_sweep_duration: Array[float] = [0.5, 0.46, 0.40]
@export var claw_slam_telegraph: Array[float] = [0.8, 0.72, 0.62]
@export var steam_vent_warning: Array[float] = [0.6, 0.55, 0.48]
@export var steam_vent_active: Array[float] = [0.45, 0.45, 0.42]
@export var steam_vent_step_delay: Array[float] = [0.28, 0.24, 0.18]
@export var magnet_pull_durations: Array[float] = [2.5, 2.5, 2.2]
@export var scrap_drop_telegraphs: Array[float] = [0.6, 0.6, 0.5]
@export var root_burst_telegraphs: Array[float] = [0.5, 0.5, 0.5]
@export var spark_rail_telegraphs: Array[float] = [0.5, 0.5, 0.5]
@export var attack_cooldowns: Array[float] = [1.2, 0.9, 0.6]

@export_group("Attack Damages")
@export_range(1, 5, 1) var hook_sweep_damage: int = 1
@export_range(1, 5, 1) var claw_slam_damage: int = 1
@export_range(1, 5, 1) var shockwave_damage: int = 1
@export_range(1, 5, 1) var steam_vent_damage: int = 1
@export_range(1, 5, 1) var magnet_pull_damage: int = 1
@export_range(1, 5, 1) var scrap_drop_damage: int = 1
@export_range(1, 5, 1) var root_burst_damage: int = 1
@export_range(1, 5, 1) var spark_rail_damage: int = 1

@export_group("Attack Geometry & Forces")
@export var hook_floor_offset_y: float = -12.0
@export var hook_head_offset_y: float = -28.0
@export var hook_sweep_reach: float = 420.0
@export var shockwave_size: Vector2 = Vector2(96.0, 20.0)
@export var shockwave_travel_distance: float = 140.0
@export var shockwave_duration: float = 0.45
@export var magnet_pull_force: float = 540.0
@export var magnet_knockback: Vector2 = Vector2(-240.0, -140.0)
@export var scrap_drop_count: int = 5
@export var scrap_drop_interval: float = 0.3
@export var scrap_fall_speed: float = 290.0
@export var scrap_spore_slow_mult: float = 0.42
@export var root_burst_active_duration: float = 0.35
@export var spark_rail_count: int = 3
@export var spark_rail_interval: float = 0.35
@export var finisher_every_n_attacks: int = 3

@export_group("Selection Weights")
@export var weight_hook_sweep: float = 1.15
@export var weight_claw_slam: float = 1.15
@export var weight_steam_vent: float = 1.0
@export var weight_magnet_pull: float = 0.95
@export var weight_scrap_drop: float = 1.0
@export var weight_root_burst: float = 1.05
@export var weight_spark_rail: float = 1.05


func _get_phase_float(table: Array[float], phase: int, fallback: float) -> float:
	if table.is_empty():
		return fallback
	return table[clampi(phase - 1, 0, table.size() - 1)]


func get_phase_speed_multiplier(phase: int) -> float:
	return _get_phase_float(phase_speed_multipliers, phase, 1.0)


func get_phase_idle_gap(phase: int) -> float:
	return _get_phase_float(phase_idle_gaps, phase, 1.0)


func get_phase_stagger_threshold(phase: int) -> int:
	if phase_stagger_damage_thresholds.is_empty():
		return 15
	return phase_stagger_damage_thresholds[clampi(phase - 1, 0, phase_stagger_damage_thresholds.size() - 1)]


func get_hook_telegraph(phase: int) -> float:
	return _get_phase_float(hook_sweep_telegraph, phase, 0.7)


func get_hook_duration(phase: int) -> float:
	return _get_phase_float(hook_sweep_duration, phase, 0.5)


func get_claw_telegraph(phase: int) -> float:
	return _get_phase_float(claw_slam_telegraph, phase, 0.8)


func get_steam_warning(phase: int) -> float:
	return _get_phase_float(steam_vent_warning, phase, 0.6)


func get_steam_active(phase: int) -> float:
	return _get_phase_float(steam_vent_active, phase, 0.45)


func get_steam_step_delay(phase: int) -> float:
	return _get_phase_float(steam_vent_step_delay, phase, 0.25)


func get_magnet_duration(phase: int) -> float:
	return _get_phase_float(magnet_pull_durations, phase, 2.5)


func get_scrap_telegraph(phase: int) -> float:
	return _get_phase_float(scrap_drop_telegraphs, phase, 0.6)


func get_root_telegraph(phase: int) -> float:
	return _get_phase_float(root_burst_telegraphs, phase, 0.5)


func get_spark_telegraph(phase: int) -> float:
	return _get_phase_float(spark_rail_telegraphs, phase, 0.5)


func get_attack_cooldown(phase: int) -> float:
	return _get_phase_float(attack_cooldowns, phase, 0.9)
