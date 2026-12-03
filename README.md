# Mosswake (Quillwake 2D)

> **A dark-fantasy 2D pixel-art Metroidvania built in Godot 4 with statically typed GDScript, 8 interconnected rooms, 4 Special Skills, animated enemies, a Mini-Boss, and a multi-phase Boss encounter.**

## Live Gameplay Demo

[![Mosswake Live Gameplay Demo](media/demo_preview.gif)](media/demo_gameplay.mp4)

> **Click the preview above** (or open **[`media/demo_gameplay.mp4`](media/demo_gameplay.mp4)**) to watch the full **1080p 30 FPS gameplay video with original BGM & SFX** showcasing `Mosswake Yards`, `Rust Foundry`, `Skyfall Crypt`, all **4 Special Skills**, and **The Rootmother** boss encounter.

---

## Key Features

### 1. Interconnected 8-Room Metroidvania World
- **Multi-tier exploration** across distinct atmospheric areas (`warm_fog` sunlit moss ruins & `glow_dark` bioluminescent caverns) with one-way shortcuts, ladders, breakable secret walls, two-way lever-operated iron gates, and rhythmic foundry steam traps:
  - `room_01_mosswake_yards` *(960×352)* — Starting yard, West Crane Deck, 3-Tier Moss Tower, **Ember Crescent Shrine**, **Double Jump**
  - `room_02_whispering_arch` — **Spore Bloom Shrine**, **Dash**, shortcut to Ember Belfry
  - `room_03_sunken_hollow` — Bioluminescent cavern & checkpoint leading to the Boss Sanctum and Cistern
  - `room_04_rootmother_sanctum` — **The Rootmother** multi-phase Boss Arena with dynamic Boss BGM crossfade
  - `room_05_skyfall_crypt` — **Skyfall Talon Shrine**, breakable stone floor & Ember Shard #1
  - `room_06_rust_foundry` *(896×336)* — Industrial gantry, **Rootsnare Shrine**, **Rustbound Warden** Mini-Boss, two-way Lever + Iron Gate shortcut
  - `room_07_mycelium_cistern` — Cracked floor vault, secret `BreakableWall` cache & Ember Shard #2
  - `room_08_ember_belfry` *(768×336)* — Vertical climb tower, Ember Shard #3 & shortcut back to Whispering Arch
- **Minimap & 3-Slot Save System**: Persistent stone-tablet checkpoints (`Checkpoint`), visited room tracking, and 3-slot JSON saves in `user://save.json`.
- **4 Ember Shards Upgrade**: Collecting all `4/4` Ember Shards permanently empowers the vessel (`+1 Max HP` & full heal).

### 2. Four Special Skills (Unlockable via World Shrines)
| Slot | Skill | Key / Gamepad | Role & Metroidvania Interaction |
| --- | --- | --- | --- |
| 1 | **Ember Crescent** | `U` / `LT + A` | Horizontal or upward-arcing fire wave; burns `BurnableBarrier` wood barricades & shatters enemy shields |
| 2 | **Spore Bloom** | `I` / `LT + B` | Persistent dithered toxic cloud applying `-40%` Slow & Poison DoT |
| 3 | **Rootsnare** | `O` / `LT + X` | Pins enemies in place (canceling attacks) or summons a climbable root pillar platform |
| 4 | **Skyfall Talon** | `P` / `LT + Y` *(Air)* | High-speed aerial plunge with pogo bounce chains & shatters `BreakableFloor` slabs |

### 3. Combat, Enemies, Mini-Boss & VFX Polish
- **Focus Heal (`Q` / `H` / `LB`)**: Hold on the ground to channel Energy into `+1` Health Mask with an overhead progress bar, rising emerald aura particles, and heal ring.
- **6 Enemy Types + Boss**: `MossCrawler`, `SporeDrifter`, `CeilingDropper`, shielded **`IronbarkGuard`** (block frontal melee; break shield with Ember Crescent or Skyfall Talon), ranged **`SporeSpitter`**, Mini-Boss **`RustboundWarden`**, and 3-phase Boss **`The Rootmother`**.
- **Combat Juice & VFX**: Enemy attack telegraphs (`!` + flash + SFX), floating pixel damage numbers (`BLOCKED` / `BREAK!`), Dash afterimage ghosts, Double-Jump air rings, heavy landing dust, Checkpoint light-pillar wave, death mask-shatter particles, and Low-HP heartbeat border.
- **Audio Suite**: Seamless looping exploration BGM, dynamic Boss BGM crossfade (`MusicManager`), and full movement, combat, skill, enemy, pickup, and UI SFX.

---

## Controls

| Action | Keyboard | Gamepad |
| --- | --- | --- |
| Move | `A` / `D` or `Left` / `Right` | Left Stick / D-Pad |
| Climb / Aim Up | `W` / `S` or `Up` / `Down` | Left Stick / D-Pad |
| Jump / Double Jump | `Space`, `Z` | `A` / Cross |
| Melee Attack | `J`, `X` | `X` / Square |
| Dash | `Shift`, `K`, `C` | `RB` / `R1`, `B` / Circle |
| Interact / Save | `E`, `F` | `Y` / Triangle |
| Focus Heal (Hold) | `Q`, `H` | `LB` / `L1` |
| Special Skills 1–4 | `U`, `I`, `O`, `P` | `LT` + `A` / `B` / `X` / `Y` |
| Pause / Map / Options | `Esc` | `Start` |
| Skill Debug Panel | `F10` / `F8` | — |

---

## How to Run

### Requirements
- **Godot 4.3+** (project initialized on **Godot 4.7 Forward Plus**; all GDScript uses Godot 4.3+ compatible static typing).

### Via Godot Editor
1. Open **Godot Project Manager** → click **Import** → select `project.godot`.
2. Press **F5** to launch from `MainMenu.tscn`.

### Via Command Line
```bash
godot --path .
```

---

## Project Architecture

| Setting / System | Details |
| --- | --- |
| Base Viewport | `480 × 270` (`integer` scaling, `Nearest` texture filter, pixel-snapped transforms) |
| Autoload Singletons | `EventBus`, `GameState`, `SaveManager`, `RoomManager`, `PostFX`, `Juice`, `MusicManager` |
| Physics Layers | `1: world`, `2: player`, `3: enemy`, `4: player_hitbox`, `5: enemy_hitbox`, `6: hazard`, `7: interactable` |
| Special Skills Docs | See [`docs/SPECIAL_SKILLS_README.md`](docs/SPECIAL_SKILLS_README.md) |
