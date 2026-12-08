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

## Attack Kit by Phase
- **Phase 1**:
  1. `HookSweep` (`0.7s` chain-glint telegraph -> `0.5s` floor sweep, jumpable).
  2. `ClawSlam` (`0.8s` floor shadow telegraph -> slam + two `96x20` shockwaves traveling `140px` left/right -> `3.0s` stuck Stagger).
  3. `SteamVent` (3 sequential floor vents with `0.6s` ground rattle/puff warning).
- **Phase 2** (`<= 65%` HP):
  4. `HookSweep` head-height variant (duck/dash through).
  5. `MagnetPull` (blue `HeadLamp`, `2.5s` horizontal pull; resist with Dash or `wall_cling`; surviving without contact triggers Stagger).
  6. `ScrapDrop` (5 crates `0.3s` apart, `0.6s` shadow telegraph, slowed by `SporeBloom`).
  - Arena features 2 rotting wooden `CrumblingPlatform`s (`shake_duration = 1.5s`).
- **Phase 3** (`<= 30%` HP):
  7. `RootBurst` (`0.5s` crack/glow telegraph -> 4-direction root spikes).
  8. `SparkRail` (ceiling rail sparks + 3 lightning bolts with `0.5s` white line telegraph).
  9. `FinisherCombo` (fast `HookSweep -> ClawSlam -> HookSweep -> 5.0s` long Stagger; runs at Phase 3 start and every 3rd attack).

## Debug Overlay (`F11`)
- Press **`F11`** to toggle live hurtbox/hitbox drawing and state/timer/cooldown readout (`scripts/bosses/gantry_debug_overlay.gd`).
- While `F11` overlay is open, press **`1`**, **`2`**, or **`3`** to jump directly to Phase 1, 2, or 3.
