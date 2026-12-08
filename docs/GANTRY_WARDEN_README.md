# Boss #2 — The Gantry Warden

Giant rusted crane-golem boss encounter for **Mosswake** (`Quillwake_2D`).

## Files
- [base_boss.gd](file:///c:/Users/ASUS/Downloads/Quillwake_2D/scripts/bosses/base_boss.gd): Shared `BaseBoss` class extending `BaseEnemy` (`boss_immune = true`, `start_encounter()`, `reset_boss()`).
- [gantry_warden_data.gd](file:///c:/Users/ASUS/Downloads/Quillwake_2D/scripts/bosses/gantry_warden_data.gd) & [GantryWardenData.tres](file:///c:/Users/ASUS/Downloads/Quillwake_2D/resources/GantryWardenData.tres): Tunable resource (`max_health = 60`, phase thresholds `0.65 / 0.30`, speed multipliers, idle gaps, damage values, stagger & slow-mo timings).
- [GantryWarden.tscn](file:///c:/Users/ASUS/Downloads/Quillwake_2D/scenes/bosses/GantryWarden.tscn), [gantry_warden.gd](file:///c:/Users/ASUS/Downloads/Quillwake_2D/scripts/bosses/gantry_warden.gd), [gantry_part_hurtbox.gd](file:///c:/Users/ASUS/Downloads/Quillwake_2D/scripts/bosses/gantry_part_hurtbox.gd): Modular articulated crane-golem (`Torso`, `Head` + lamp, `ClawArm`, `HookArm` + chain `Line2D`, weak-point `Core`) animated via `AnimationPlayer`.
- [gantry_arena_hazards.gd](file:///c:/Users/ASUS/Downloads/Quillwake_2D/scripts/bosses/gantry_arena_hazards.gd): Phase 2/3 telegraphed steam/spark arena hazards.
- [boss_arena.gd](file:///c:/Users/ASUS/Downloads/Quillwake_2D/scripts/bosses/boss_arena.gd) & [boss_health_bar.gd](file:///c:/Users/ASUS/Downloads/Quillwake_2D/scripts/ui/boss_health_bar.gd): Door lock, camera lock, player-death reset, and `65% / 30%` phase tick marks.

## Encounter Flow & Mechanics
1. **Intro (`1.5s`)**: Entering `TriggerZone` closes `WestArenaDoor`, locks camera, lights the crane `HeadLamp`, displays `"THE GANTRY WARDEN"`, and emits `EventBus.boss_started` + phase tick marks.
2. **Weighted FSM & Weak Point**: Attacks (`ClawSlam`, `HookSwing`, `MagnetPull`, Phase 2+ `SteamVent`) cannot repeat more than twice consecutively. Normal body hits deal `20%` damage with metallic clank sparks; hitting the exposed amber `Core` during the `3.0s` `STAGGER` window deals `100%` damage with gold bursts and `0.06s` hit-stop.
3. **Stagger & Rootsnare**: `ClawSlam` stuck in ground, `MagnetPull` completion, or reaching the per-phase damage threshold triggers `STAGGER`. `boss_immune` turns Rootsnare into a `0.4s` micro-stagger.
4. **Death & Rewards**: `1.0s` slow-motion (`0.25x`), spark/steam bursts, drops an Ember Shard, unlocks `wall_cling`, sets `boss_gantry_defeated`, opens arena doors, saves game, and emits `EventBus.boss_defeated`.
