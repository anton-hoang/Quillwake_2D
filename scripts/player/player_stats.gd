class_name PlayerStats
extends Resource
## Tunable movement, combat, and vital statistics for the Mosswake player.
##
## Assign `res://resources/PlayerStats.tres` to the Player node to tweak feel
## values directly in the Godot Inspector without editing code.

@export_group("Movement")
## Peak horizontal run speed in pixels per second.
@export var max_speed: float = 130.0
## Horizontal acceleration while grounded (px/s^2).
@export var ground_acceleration: float = 1100.0
## Horizontal deceleration while grounded when no direction is held (px/s^2).
@export var ground_deceleration: float = 1300.0
## Horizontal acceleration while airborne (px/s^2).
@export var air_acceleration: float = 750.0
## Horizontal deceleration while airborne when no direction is held (px/s^2).
@export var air_deceleration: float = 420.0

@export_group("Jump & Gravity")
## Initial upward velocity for a grounded or coyote jump (negative = up).
@export var jump_velocity: float = -285.0
## Initial upward velocity for a mid-air double jump (negative = up).
@export var double_jump_velocity: float = -255.0
## Multiplier applied to upward velocity when the jump button is released early.
@export_range(0.1, 1.0, 0.05) var jump_cut_multiplier: float = 0.45
## Base downward gravity in pixels per second squared.
@export var gravity: float = 920.0
## Gravity multiplier applied while falling for snappier platforming.
@export var fall_gravity_multiplier: float = 1.25
## Terminal fall velocity in pixels per second.
@export var max_fall_speed: float = 380.0
## Grace window (seconds) after walking off a ledge during which jump still works.
@export var coyote_time: float = 0.1
## Pre-landing input buffer window (seconds) for early jump presses.
@export var jump_buffer_time: float = 0.12

@export_group("Dash")
## Horizontal burst speed during a dash (px/s).
@export var dash_speed: float = 320.0
## Active duration of a dash in seconds (gravity is ignored during this time).
@export var dash_duration: float = 0.18
## Minimum cooldown in seconds before another dash can be triggered.
@export var dash_cooldown: float = 0.6
## Input buffer window (seconds) for early dash presses before cooldown/state recovery ends.
@export var dash_buffer_time: float = 0.12

@export_group("Ladder")
## Vertical speed while climbing up or down a ladder (px/s).
@export var climb_speed: float = 85.0
## Horizontal centering speed toward the ladder's center X while climbing.
@export var ladder_snap_speed: float = 14.0
## Upward velocity when jumping off a ladder.
@export var ladder_jump_velocity: float = -245.0
## Brief cooldown (seconds) after releasing/jumping off a ladder before re-grabbing.
@export var ladder_regrab_delay: float = 0.2

@export_group("Wall Cling & Wall Jump")
## Maximum downward slide speed (px/s) while clinging to a vertical wall.
@export var wall_slide_speed: float = 52.0
## Horizontal kick-off velocity (px/s) away from the wall on a wall jump.
@export var wall_jump_velocity_x: float = 175.0
## Upward velocity (negative = up) on a wall jump.
@export var wall_jump_velocity_y: float = -275.0
## Brief horizontal control lock (seconds) after wall jump so the kick-off arc feels crisp.
@export var wall_jump_lock_time: float = 0.11
## Grace window (seconds) after leaving a wall during which wall jump still triggers.
@export var wall_coyote_time: float = 0.1

@export_group("Melee Attack")
## Base damage dealt by a melee strike.
@export var attack_damage: int = 1
## Startup wind-up frames (at physics tick rate) before the melee hitbox activates.
@export_range(0, 15, 1) var attack_startup_frames: int = 3
## Total duration of the attack state in seconds.
@export var attack_duration: float = 0.25
## Short cooldown in seconds after an attack finishes before attacking again.
@export var attack_cooldown: float = 0.06
## Horizontal knockback impulse applied to enemies hit by the melee hitbox.
@export var attack_knockback_x: float = 145.0
## Upward knockback impulse applied to enemies hit by the melee hitbox (negative = up).
@export var attack_knockback_y: float = -65.0
## Energy gained whenever a melee attack connects with an enemy.
@export var attack_energy_gain: float = 15.0
## Upward bounce velocity (negative = up) when an aerial down-slash pogos off an enemy or spike hazard.
@export var pogo_bounce_velocity: float = -260.0

@export_group("Health, Energy & Hurt")
## Maximum health masks.
@export_range(1, 20, 1) var max_health: int = 5
## Maximum energy pool for special skills.
@export var max_energy: float = 100.0
## Starting energy when spawned.
@export var starting_energy: float = 50.0
## Energy cost for triggering a special skill.
@export var special_skill_cost: float = 35.0
## Invulnerability duration (i-frames) after taking damage, in seconds.
@export var invincibility_duration: float = 1.0
## Sprite blink interval during i-frames, in seconds.
@export var blink_interval: float = 0.08
## Duration of the hurt stun state before regaining full control, in seconds.
@export var hurt_duration: float = 0.26
## Horizontal knockback speed away from the damage source.
@export var hurt_knockback_x: float = 155.0
## Upward knockback speed when damaged (negative = up).
@export var hurt_knockback_y: float = -145.0
## Freeze-frame hit-stop duration on taking damage, in seconds.
@export var hit_stop_duration: float = 0.05
## Delay in seconds after death before respawning at the checkpoint.
@export var death_respawn_delay: float = 1.1
