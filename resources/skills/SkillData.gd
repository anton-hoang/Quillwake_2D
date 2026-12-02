class_name SkillData
extends Resource
## Reusable data resource defining a player special skill in Mosswake.
##
## Author new skills by creating `.tres` instances of this resource under
## `res://resources/skills/` and assigning them to `Player/SkillCaster.skill_slots`.

## Unique skill identifier (used for GameState unlocks, cooldowns, and signals).
@export var id: StringName = &""
## Human-readable display name shown in popups, tooltips, and debug panels.
@export var display_name: String = ""
## 16x16 pixel-art icon displayed in the HUD skill slot.
@export var icon: Texture2D = null

@export_group("Cost & Timing")
## Energy consumed from `GameState.energy` when the skill executes.
@export_range(0.0, 200.0, 1.0) var energy_cost: float = 20.0
## Cooldown in seconds before this skill slot can be cast again.
@export_range(0.0, 60.0, 0.05) var cooldown: float = 1.5
## Windup duration in seconds before spawning `scene`.
@export_range(0.0, 3.0, 0.01) var cast_time: float = 0.12
## Recovery duration in seconds after spawning `scene` before returning to IDLE/FALL.
@export_range(0.0, 3.0, 0.01) var recovery_time: float = 0.14

@export_group("Casting Rules")
## If false, the player must be grounded (`is_on_floor()`) to cast this skill.
@export var can_cast_in_air: bool = true
## If false, the player must be airborne (`not is_on_floor()`) to cast this skill.
@export var can_cast_on_ground: bool = true
## Minimum vertical clearance above the floor (pixels) required to cast (0 = no check).
@export_range(0.0, 128.0, 2.0) var min_height_above_ground: float = 0.0
## If true, player horizontal/vertical movement is locked during windup and recovery.
@export var lock_movement: bool = true
## If true, the spawned skill scene controls recovery/completion via `SkillCaster.finish_custom_cast()`.
@export var custom_cast_flow: bool = false
## Optional GameState progression flag name; if empty, checks `GameState.has_skill(id)`.
@export var unlock_flag: String = ""

@export_group("Effect & Audio")
## PackedScene instantiated when windup completes. May implement `setup_skill(caster, facing_dir, skill_data)`.
@export var scene: PackedScene = null
## Optional sound effect played when the skill effect spawns.
@export var sfx: AudioStream = null
