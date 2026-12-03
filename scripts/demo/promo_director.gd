extends Node
## Automated live-gameplay director for recording real in-engine promo footage via `--write-movie`.
## Calls `SkillCaster.try_cast_slot(0..3)` directly so all 4 Special Skills fire reliably on cue.
## Never modifies the user's save files (all state changes are strictly in-memory).

var _running: bool = false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	call_deferred(&"_detach_and_start")


func _detach_and_start() -> void:
	var root_vp: Window = get_tree().root
	if get_parent() != root_vp:
		reparent(root_vp)
	if not _running:
		_running = true
		print("PROMO: Starting live gameplay showcase with all 4 skills...")
		_run_showcase()


func _setup_showcase_state() -> void:
	GameState.reset_new_game()
	GameState.abilities["double_jump"] = true
	GameState.abilities["dash"] = true
	for flag_name: StringName in [&"skill_ember_crescent", &"skill_spore_bloom", &"skill_rootsnare", &"skill_skyfall_talon"]:
		GameState.set_flag(flag_name, true)
	GameState.unlock_skills_batch(
		[&"ember_crescent", &"spore_bloom", &"rootsnare", &"skyfall_talon"],
		false
	)
	GameState.max_hp = 5
	GameState.current_hp = 5
	GameState.refill_energy()


func _keep_player_ready() -> void:
	GameState.refill_energy()
	var player: Player = get_tree().get_first_node_in_group(RoomManager.PLAYER_GROUP) as Player
	if player != null and player.health < 3:
		player.heal(3)


func _cast_skill(slot_idx: int, label: String) -> bool:
	for _attempt: int in range(30):
		_keep_player_ready()
		var player: Player = get_tree().get_first_node_in_group(RoomManager.PLAYER_GROUP) as Player
		if player == null:
			return false
		var caster: SkillCaster = player.get_skill_caster()
		if caster == null:
			return false
		caster.reset_all_cooldowns()
		if caster.try_cast_slot(slot_idx):
			print("PROMO: Cast [%d] %s -> OK!" % [slot_idx, label])
			return true
		await get_tree().physics_frame
	print("PROMO: Cast [%d] %s -> TIMED OUT" % [slot_idx, label])
	return false


func _tap(action: StringName, hold_time: float = 0.12) -> void:
	Input.action_press(action)
	await get_tree().create_timer(hold_time).timeout
	Input.action_release(action)


func _release_all() -> void:
	for a: StringName in [&"move_left", &"move_right", &"move_up", &"move_down", &"jump", &"dash", &"attack"]:
		Input.action_release(a)


func _run_showcase() -> void:
	_setup_showcase_state()

	# =========================================================================
	# SEGMENT 1: MOSSWAKE YARDS — Dash, Double Jump, Ember Crescent [U] & Rootsnare [O]
	# =========================================================================
	await RoomManager.change_room("res://scenes/rooms/room_01_mosswake_yards.tscn", &"default", 0.25)
	_keep_player_ready()
	await get_tree().create_timer(0.45).timeout

	# Run right across West Deck & Dash with afterimages
	Input.action_press(&"move_right")
	await get_tree().create_timer(0.45).timeout
	await _tap(&"dash", 0.10)
	await get_tree().create_timer(0.40).timeout
	Input.action_release(&"move_right")

	# SKILL 1: EMBER CRESCENT [U] (horizontal fire wave)
	await _cast_skill(0, "Ember Crescent")
	await get_tree().create_timer(0.95).timeout

	# SKILL 3: ROOTSNARE [O] (summon climbable root pillar & jump onto it!)
	await _cast_skill(2, "Rootsnare")
	await get_tree().create_timer(0.85).timeout
	Input.action_press(&"move_right")
	await _tap(&"jump", 0.22)
	await get_tree().create_timer(0.16).timeout
	await _tap(&"jump", 0.22) # Double Jump air ring!
	await get_tree().create_timer(0.75).timeout
	Input.action_release(&"move_right")

	# SKILL 1 (Upward Arc): EMBER CRESCENT [U] while holding Up
	Input.action_press(&"move_up")
	await _cast_skill(0, "Ember Crescent (Arc)")
	await get_tree().create_timer(0.20).timeout
	Input.action_release(&"move_up")
	await get_tree().create_timer(0.85).timeout

	# =========================================================================
	# SEGMENT 2: RUST FOUNDRY — Spore Bloom [I], Rootsnare [O] & Mini-Boss
	# =========================================================================
	_release_all()
	await RoomManager.change_room("res://scenes/rooms/room_06_rust_foundry.tscn", &"from_south_crypt", 0.22)
	_keep_player_ready()
	await get_tree().create_timer(0.35).timeout

	# Run & Dash right toward RustboundWarden
	Input.action_press(&"move_right")
	await get_tree().create_timer(0.45).timeout
	await _tap(&"jump", 0.20)
	await get_tree().create_timer(0.35).timeout
	await _tap(&"dash", 0.10)
	await get_tree().create_timer(0.55).timeout
	Input.action_release(&"move_right")

	# SKILL 2: SPORE BLOOM [I] (toxic slow + DoT cloud!)
	await _cast_skill(1, "Spore Bloom")
	await get_tree().create_timer(1.10).timeout

	# SKILL 3: ROOTSNARE [O]
	await _cast_skill(2, "Rootsnare")
	await get_tree().create_timer(0.95).timeout

	# SKILL 1: EMBER CRESCENT [U]
	await _cast_skill(0, "Ember Crescent")
	await get_tree().create_timer(0.90).timeout

	# =========================================================================
	# SEGMENT 3: SKYFALL CRYPT — Skyfall Talon [P] Dive & Shatter BreakableFloor
	# =========================================================================
	_release_all()
	await RoomManager.change_room("res://scenes/rooms/room_05_skyfall_crypt.tscn", &"from_east", 0.22)
	_keep_player_ready()
	await get_tree().create_timer(0.30).timeout

	# Run left directly over the cracked stone floor
	Input.action_press(&"move_left")
	await get_tree().create_timer(1.05).timeout
	Input.action_release(&"move_left")

	# Jump + Double Jump high above floor, then SKILL 4: SKYFALL TALON [P]!
	await _tap(&"jump", 0.22)
	await get_tree().create_timer(0.12).timeout
	await _tap(&"jump", 0.22)
	await get_tree().create_timer(0.10).timeout
	await _cast_skill(3, "Skyfall Talon")
	await get_tree().create_timer(1.55).timeout

	# =========================================================================
	# SEGMENT 4: ROOTMOTHER SANCTUM — Boss Fight + Full 4-Skill Showcase
	# =========================================================================
	_release_all()
	await RoomManager.change_room("res://scenes/rooms/room_04_rootmother_sanctum.tscn", &"from_west", 0.25)
	_keep_player_ready()
	await get_tree().create_timer(0.30).timeout

	# Walk into Boss Arena trigger zone
	Input.action_press(&"move_right")
	await get_tree().create_timer(1.20).timeout
	Input.action_release(&"move_right")

	# Wait for Boss roar & Boss Health Bar
	await get_tree().create_timer(1.05).timeout

	# Cast Ember Crescent [U], Spore Bloom [I], and aerial Skyfall Talon [P] vs The Rootmother!
	await _cast_skill(0, "Ember Crescent (Boss)")
	await get_tree().create_timer(0.85).timeout
	await _cast_skill(1, "Spore Bloom (Boss)")
	await get_tree().create_timer(0.95).timeout
	await _tap(&"jump", 0.20)
	await get_tree().create_timer(0.12).timeout
	await _tap(&"jump", 0.18)
	await get_tree().create_timer(0.08).timeout
	await _cast_skill(3, "Skyfall Talon (Boss)")
	await get_tree().create_timer(1.30).timeout

	_release_all()
	print("PROMO: Showcase complete!")
	get_tree().quit()
