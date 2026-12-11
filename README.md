# Mosswake (Quillwake 2D)

![Mosswake Banner](media/banner_mosswake.jpg)

> **A dark-fantasy 2D pixel-art Metroidvania built in Godot 4 with statically typed GDScript, 15 interconnected rooms across 3 distinct Acts, 4 Special Skills, 3 traversal abilities (Double Jump, Dash, Wall Cling), 12 enemy types, a Mini-Boss, and 3 multi-phase Boss encounters leading to a True Ending.**

## Live Gameplay Demo

[![Mosswake Live Gameplay Demo](media/demo_preview.gif)](media/demo_gameplay.mp4)

> **Click the preview above** (or open **[`media/demo_gameplay.mp4`](media/demo_gameplay.mp4)**) to watch the full **1080p 30 FPS gameplay video with original BGM & SFX**.

---

## Key Features

### 1. Interconnected 15-Room, 3-Act Metroidvania World
Each Act features its own custom pixel-art biome tileset, backdrop, mood lighting, hazards, and enemy roster:

#### Act 1 — Mosswake & Sunken Roots (`warm_fog` & `glow_dark`, mossy ruins)
- `room_01_mosswake_yards` *(960×352)* — Starting yard, Shop NPC, Moss Tower, **Ember Crescent Shrine**, **Double Jump**, pixel-art thorn brambles
- `room_02_whispering_arch` — **Spore Bloom Shrine**, **Dash**, balcony passage (`[E]`) to Ember Belfry
- `room_03_sunken_hollow` — Bioluminescent cavern, checkpoint, upper passage (`[E]`) to Mycelium Cistern
- `room_04_rootmother_sanctum` — **Boss #1: The Rootmother** arena & post-boss **Ashen Portal** (`WakingAltar`) to Act 2
- `room_05_skyfall_crypt` — **Skyfall Talon Shrine**, breakable stone floor & Ember Shard #1
- `room_06_rust_foundry` *(896×336)* — Industrial gantry, **Rootsnare Shrine**, **Rustbound Warden** Mini-Boss, Lever + Iron Gate shortcut
- `room_07_mycelium_cistern` — Cracked floor vault, secret `BreakableWall` cache & Ember Shard #2
- `room_08_ember_belfry` *(768×336)* — Vertical climb tower, Ember Shard #3 & upper-right passage to Ashen Canopy

#### Act 2 — Ashen Canopy (`dim_amber_red`, charred obsidian-basalt & volcanic ember crust)
- `room_09_ashen_canopy_entry` — Fallen Boughs, `AshenBackdrop`, Pogo rune hint, **Longblade Charm**, `AshBeetle` & `EmberWisp`
- `room_10_ashen_canopy_bridge` — Swinging Bridges, rhythmic steam vents, **Orb Magnet** & **Ember Dash** Charms, secret orb caches
- `room_11_ashen_canopy_hollow` — Charred Hollow, crumbling stone slabs, ember fissures, **Ironbark Shell** Charm, `CinderKnight` gauntlet & pre-boss checkpoint
- `room_12_cinder_warden_arena` — **Boss #2: The Cinder Warden** (3 phases, unlocks **Wall Cling** & Challenge Mode) + **Iron Scaffold Portal** to Act 3

#### Act 3 — Iron Scaffold (`glow_dark`, riveted industrial steel decking & stormy crane skyway)
- `room_13_iron_scaffold_entry` — Rusted Skyway, `IronFoundryBackdrop`, Wall-Cling iron shafts, `RivetHound` & `ArcDrone`
- `room_14_iron_gantry_approach` — Gantry Approach, staggered steam vents, `IronJuggernaut` bruisers, secret healing orb & pre-boss checkpoint
- `CraneYardArena` — **Boss #3: The Gantry Warden** (3 phases, collapsing caution-striped center bridge, riveted steel ledges & pillars) + **Final Waking Altar** & **True Ending (`3/3` Bosses)**

### 2. Traversal, Red Health Bar HUD & Four Special Skills
- **Traversal & Combat Mechanics**: **Double Jump**, **Dash** (with input buffering), **Wall Cling / Wall Jump**, **Down-Slash Pogo** bounces off enemies/hazards, and **Focus Heal** (`Q` / `H` / `LB`).
- **Pixel-Art HUD (`HudOverlay`)**: Ornate **Red Health Bar** with smooth amber damage-lag drain and exact HP readout, teal **Energy Bar**, 4 radial-cooldown **Special Skill Slots**, ability indicator frame (`DJ / DS / WC`), Ember Shards (`0/4`), and Moss Orbs counter.
- **Charms, Shop & Progression**: Permanent upgrades at the Moss Orb Shop, 4 collectible Charms, 4 Ember Shards (`+1 Max HP`), 15-room interactive `MapScreen`, 3-slot JSON Save System (`user://save.json`), and persistent BGM/SFX volume settings (`user://settings.cfg`).

| Slot | Skill | Key / Gamepad | Role & Metroidvania Interaction |
| --- | --- | --- | --- |
| 1 | **Ember Crescent** | `U` / `LT + A` | Horizontal or upward-arcing fire wave; burns `BurnableBarrier` wood barricades & shatters enemy shields |
| 2 | **Spore Bloom** | `I` / `LT + B` | Persistent dithered toxic cloud applying `-40%` Slow & Poison DoT |
| 3 | **Rootsnare** | `O` / `LT + X` | Pins enemies in place (canceling attacks) or summons a climbable root pillar platform |
| 4 | **Skyfall Talon** | `P` / `LT + Y` *(Air)* | High-speed aerial plunge with pogo bounce chains & shatters `BreakableFloor` slabs |

### 3. Enemies & Multi-Phase Bosses
- **Act 1 Enemies**: `MossCrawler`, `SporeDrifter`, `CeilingDropper`, shielded `IronbarkGuard`, ranged `SporeSpitter`, Mini-Boss `RustboundWarden`.
- **Act 2 Enemies**: `AshBeetle` (ember ram), `EmberWisp` (flying twin-ember caster), `CinderKnight` (frontal guard & fiery lunge).
- **Act 3 Enemies**: `RivetHound` (fast leaping pounce), `ArcDrone` (hovering cyan arc-bolt sentinel), `IronJuggernaut` (high-poise steam-hammer slammer).
- **3 Boss Encounters**: **The Rootmother** (Act 1) → **The Cinder Warden** (Act 2) → **The Gantry Warden** (Act 3), tracked on `VictoryScreen` (`BOSSES VANQUISHED: X / 3`, `ROOMS EXPLORED: X / 15`).

---

## Controls

| Action | Keyboard | Gamepad |
| --- | --- | --- |
| Move | `A` / `D` or `Left` / `Right` | Left Stick / D-Pad |
| Climb / Aim Up / Down-Slash | `W` / `S` or `Up` / `Down` | Left Stick / D-Pad |
| Jump / Double Jump / Wall Jump | `Space`, `Z` | `A` / Cross |
| Melee Attack (incl. Air Pogo) | `J`, `X` | `X` / Square |
| Dash | `Shift`, `K`, `C` | `RB` / `R1`, `B` / Circle |
| Interact / Enter Side Door / Save | `E`, `F` | `Y` / Triangle |
| Focus Heal (Hold) | `Q`, `H` | `LB` / `L1` |
| Special Skills 1–4 | `U`, `I`, `O`, `P` | `LT` + `A` / `B` / `X` / `Y` |
| Pause / Map / Controls / Audio | `Esc` | `Start` |
| Skill & Room Debug Panel | `F10` / `F8` | — |

---

## How to Run

### Requirements
- **Godot 4.3+** (developed and verified on **Godot 4.7.2 Forward Plus**; all GDScript uses Godot 4.3+ compatible static typing).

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
| Audio Buses | `Master`, `Music`, `SFX` (persisted via `user://settings.cfg`) |
| Physics Layers | `1: world`, `2: player`, `3: enemy`, `4: player_hitbox`, `5: enemy_hitbox`, `6: hazard`, `7: interactable` |
| Additional Docs | [`docs/SPECIAL_SKILLS_README.md`](docs/SPECIAL_SKILLS_README.md), [`docs/GANTRY_WARDEN_README.md`](docs/GANTRY_WARDEN_README.md) |
