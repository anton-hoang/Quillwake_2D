# Mosswake Special Skill System

A reusable, resource-driven Special Skill architecture for Godot 4.3+ (`GDScript`, statically typed).

## Architecture Overview

| Component | Path | Responsibility |
| --- | --- | --- |
| `SkillData` | `res://resources/skills/SkillData.gd` | Reusable `Resource` defining cost, cooldown, windup (`cast_time`), recovery (`recovery_time`), air/lock rules, effect `PackedScene`, `sfx`, and `unlock_flag`. |
| `SkillCaster` | `res://scripts/player/skill_caster.gd` | Child of `Player`. Maps 4 slots to `special_1..special_4` (`U/I/O/P`) and Gamepad `LT/L2 + A/B/X/Y`. Validates unlock/energy/cooldown/state and runs `windup -> spawn -> recovery -> IDLE/FALL`. |
| `GameState` | `res://autoload/game_state.gd` | Persists `energy`, `max_energy`, and `unlocked_skills` via `SaveManager`; handles slow out-of-combat passive regen and melee hit energy gain (`register_enemy_hit()`). |
| `Juice` | `res://autoload/juice.gd` | Global autoload providing `hit_stop(duration)`, pixel-snapped `screen_shake(strength, duration)`, and `flash_screen(color, alpha, time)`. |
| `HudOverlay` | `res://scenes/ui/HudOverlay.tscn` | Displays 4 skill icons under the energy bar with radial cooldown fill (`TextureProgressBar`, `FILL_COUNTER_CLOCKWISE`), dimmed states (locked / low energy), and a ready flash tween. |
| `SkillDebugPanel` | `res://scenes/ui/SkillDebugPanel.tscn` | Press `F10` in-game to unlock all skills (saved via `SaveManager`), refill energy, or reset cooldowns. |

## Controls

- **Keyboard:** `U` (`special_1`), `I` (`special_2`), `O` (`special_3`), `P` (`special_4`)
- **Gamepad:** Hold `LT / L2` + `A` (Slot 1), `B` (Slot 2), `X` (Slot 3), `Y` (Slot 4)
- **Debug Overlay:** `F10`

## Included Sample Skills

1. **Spore Wave** (`res://resources/skills/skill_spore_wave.tres`) — `U`, cost `20`, cd `1.4s`, air OK, moving cast.
2. **Moss Bloom** (`res://resources/skills/skill_moss_bloom.tres`) — `I`, cost `35`, cd `3.5s`, ground only, heals +1 mask.
3. **Root Snare** (`res://resources/skills/skill_root_snare.tres`) — `O`, cost `30`, cd `2.5s`, ground only, erupts roots ahead.
4. **Ember Nova** (`res://resources/skills/skill_ember_nova.tres`) — `P`, cost `45`, cd `4.5s`, air OK, 360° blast + hit-stop/shake/flash.

## Adding a New Skill

1. Create an effect scene (`Node2D` or `Area2D`) with an optional method:
   ```gdscript
   func setup_skill(caster: Node2D, facing_dir: int, skill_data: SkillData) -> void
   ```
2. Create a new `SkillData` `.tres` resource under `res://resources/skills/` and assign `id`, `icon`, `scene`, timings, and cost.
3. Assign the `.tres` to `Player/SkillCaster.skill_slots` in `res://scenes/player/Player.tscn`.
4. Unlock at runtime via:
   ```gdscript
   GameState.unlock_skill(&"my_skill_id")
   ```
   This emits `EventBus.skill_unlocked` and saves automatically through `SaveManager`.
