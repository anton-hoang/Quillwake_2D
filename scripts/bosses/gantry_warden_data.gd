class_name GantryWardenData
extends Resource
## Configuration resource for Boss #2: "The Gantry Warden".

@export_group("Vitals & Phases")
@export_range(10, 300, 1) var max_health: int = 60
@export_range(0.1, 0.9, 0.05) var phase2_hp_ratio: float = 0.65
@export_range(0.05, 0.6, 0.05) var phase3_hp_ratio: float = 0.30
@export var phase_speed_multipliers: Array[float] = [1.0, 1.25, 1.5]
@export var phase_idle_gaps: Array[float] = [1.2, 0.85, 0.55]
@export var phase_stagger_damage_thresholds: Array[int] = [15, 14, 12]

@export_group("Timings")
@export var intro_duration: float = 1.5
@export var stagger_duration: float = 3.0
@export var phase_transition_duration: float = 1.2
@export var death_slowmo_duration: float = 1.0
@export var death_slowmo_scale: float = 0.25
@export var core_hit_stop_duration: float = 0.06
@export var rootsnare_micro_stagger: float = 0.4

@export_group("Weak Point Multipliers")
@export_range(0.05, 1.0, 0.05) var body_damage_multiplier: float = 0.20
@export_range(0.5, 2.0, 0.1) var core_damage_multiplier: float = 1.00

@export_group("Attack Damages & Weights")
@export_range(1, 5, 1) var claw_slam_damage: int = 2
@export_range(1, 5, 1) var hook_swing_damage: int = 1
@export_range(1, 5, 1) var magnet_pull_damage: int = 1
@export_range(1, 5, 1) var steam_vent_damage: int = 1

@export var weight_claw_slam: float = 1.2
@export var weight_hook_swing: float = 1.1
@export var weight_magnet_pull: float = 0.9
@export var weight_steam_vent: float = 1.0

@export_group("Attack Timings & Speeds")
@export var claw_slam_windup: float = 0.65
@export var claw_slam_stuck_duration: float = 0.75
@export var hook_swing_duration: float = 1.15
@export var hook_swing_reach: float = 165.0
@export var magnet_pull_duration: float = 1.35
@export var magnet_pull_force: float = 210.0
@export var steam_vent_duration: float = 1.25
@export var arena_hazard_interval_p2: float = 4.2
@export var arena_hazard_interval_p3: float = 2.6


func get_phase_speed_multiplier(phase: int) -> float:
	var idx: int = clampi(phase - 1, 0, maxi(phase_speed_multipliers.size() - 1, 0))
	return phase_speed_multipliers[idx] if not phase_speed_multipliers.is_empty() else 1.0


func get_phase_idle_gap(phase: int) -> float:
	var idx: int = clampi(phase - 1, 0, maxi(phase_idle_gaps.size() - 1, 0))
	return phase_idle_gaps[idx] if not phase_idle_gaps.is_empty() else 1.0


func get_phase_stagger_threshold(phase: int) -> int:
	var idx: int = clampi(phase - 1, 0, maxi(phase_stagger_damage_thresholds.size() - 1, 0))
	return phase_stagger_damage_thresholds[idx] if not phase_stagger_damage_thresholds.is_empty() else 15
