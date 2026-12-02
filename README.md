# Mosswake

A 2D pixel-art Metroidvania foundation built for **Godot 4.3+** using statically typed GDScript.

## Requirements

- **Godot 4.3 or newer** (Standard / GDScript edition).
  - Note: `project.godot` keeps `config/features=PackedStringArray("4.7", "Forward Plus")` to match the workspace's initialized editor version; all GDScript code and project settings use Godot 4.3+ compatible APIs (no deprecated Godot 3 APIs).

## How to Run

### Via the Godot Editor
1. Open the **Godot Project Manager**.
2. Click **Import**, browse to this folder (`d:\mosswake-2d`), and select `project.godot`.
3. Click **Import & Edit** to open the project.
4. Press **F5** (or click the **Play** button in the top-right corner) to launch the starter room (`res://scenes/rooms/room_01_start.tscn`).

### Via the Command Line
If the `godot` binary is on your `PATH`, run from the project root:

```bash
godot --path .
```

## Project Settings

| Setting | Value |
| --- | --- |
| Base Viewport | `480 x 270` (2x window override `960 x 540`) |
| Stretch Mode | `canvas_items` |
| Stretch Aspect | `keep` |
| Scale Mode | `integer` |
| Default Texture Filter | `Nearest` (`0`) |
| Snap 2D Transforms to Pixel | `true` |

## Physics Layers (2D)

| Layer | Name | Typical Usage |
| --- | --- | --- |
| 1 | `world` | TileMaps, solid walls, floors, platforms |
| 2 | `player` | Player `CharacterBody2D` |
| 3 | `enemy` | Enemy and boss bodies |
| 4 | `player_hitbox` | Player weapon swings & projectile hitboxes |
| 5 | `enemy_hitbox` | Enemy attack hitboxes |
| 6 | `hazard` | Spikes, thorns, acid, pit triggers |
| 7 | `interactable` | Doors, checkpoints, NPCs, item pickups |

## Controls (Input Map)

| Action | Keyboard | Gamepad |
| --- | --- | --- |
| `move_left` | `A`, `Left Arrow` | Left Stick Left, D-Pad Left |
| `move_right` | `D`, `Right Arrow` | Left Stick Right, D-Pad Right |
| `move_up` | `W`, `Up Arrow` | Left Stick Up, D-Pad Up |
| `move_down` | `S`, `Down Arrow` | Left Stick Down, D-Pad Down |
| `jump` | `Space`, `Z` | South Button (`A` / Cross) |
| `attack` | `J`, `X` | West Button (`X` / Square) |
| `dash` | `Shift`, `K`, `C` | `RB` / `R1`, East Button (`B` / Circle) |
| `interact` | `E`, `F` | North Button (`Y` / Triangle) |
| `pause` | `Esc` | `Start` / Options |

## Folder Structure

```text
res://
├── assets/
│   ├── sprites/
│   ├── tilesets/
│   ├── backgrounds/
│   ├── ui/
│   ├── audio/
│   └── fonts/
├── scenes/
│   ├── player/        # player.tscn (starter CharacterBody2D)
│   ├── enemies/
│   ├── bosses/
│   ├── rooms/         # room_01_start.tscn (starter room)
│   ├── ui/
│   └── props/
├── scripts/
│   ├── player/        # player.gd
│   ├── enemies/
│   ├── bosses/
│   ├── systems/       # spawn_point.gd, room_door.gd
│   └── ui/
├── autoload/
│   ├── event_bus.gd
│   ├── game_state.gd
│   ├── save_manager.gd
│   └── room_manager.gd
└── resources/
```

## Autoload Singletons

Autoloads are registered in dependency order in `project.godot`:

1. **`EventBus`** (`res://autoload/event_bus.gd`) — Global signal hub:
   - `player_damaged(amount, current_hp, max_hp, source_position)`
   - `boss_started(boss_id, boss_name, max_hp)`
   - `boss_defeated(boss_id)`
   - `item_collected(item_id, item_type, amount)`
   - `room_entered(room_path, spawn_point_id)`
   - Additional helper signals: `ability_unlocked`, `checkpoint_activated`, `flag_changed`, `save_completed`, `load_completed`.
2. **`GameState`** (`res://autoload/game_state.gd`) — Persistent run state:
   - Abilities: `double_jump`, `dash`, `wall_cling` (`has_ability()`, `unlock_ability()`).
   - Collectibles: `ember_shards` (`0..4`, `collect_ember_shard()`) and unique `collected_items` tracking.
   - World tracking: `current_room`, `current_spawn_id`, `checkpoint_room`, `checkpoint_spawn_id`, `flags`.
   - Serialization: `to_dict()` and `from_dict()`.
3. **`SaveManager`** (`res://autoload/save_manager.gd`) — 3-slot JSON persistence in `user://save.json`:
   - `save_game(slot)` / `load_game(slot)` / `delete_slot(slot)` (1-based slots `1..3`).
   - `has_save(slot)`, `get_slot_summary(slot)`, `get_all_slot_summaries()`.
   - Writes to a temp file before replacing `user://save.json` to protect against corruption.
4. **`RoomManager`** (`res://autoload/room_manager.gd`) — Fade transitions & spawning:
   - `change_room(room_path, spawn_point_id, fade_duration)` fades out, swaps scenes via `change_scene_to_file()`, positions the player at the matching `SpawnPoint` (in group `"spawn_points"`), emits `EventBus.room_entered`, and fades back in.
   - `respawn_at_checkpoint()` and `load_from_game_state()`.

## Quick Usage Examples

```gdscript
# Unlock an ability
GameState.unlock_ability(GameState.ABILITY_DASH)

# Collect an Ember Shard (unique ID prevents respawning)
GameState.collect_ember_shard(&"moss_glade_shard_01")

# Save to slot 1 and load later
SaveManager.save_game(1)
if SaveManager.load_game(1):
	RoomManager.load_from_game_state()

# Transition to another room at a specific door/spawn point
RoomManager.change_room("res://scenes/rooms/room_02_cavern.tscn", &"from_west")
```
