class_name HudOverlay
extends Control
## Top-left gameplay HUD displaying the skill/ability icon frame, health masks,
## special-skill energy bar, 4 radial-cooldown special skill slots, and Ember Shard progress.

const SKILL_SLOT_COUNT: int = 4

@export var mask_full_texture: Texture2D
@export var mask_empty_texture: Texture2D
@export var icon_default_skill: Texture2D
@export var icon_double_jump: Texture2D
@export var icon_dash: Texture2D
@export var icon_wall_cling: Texture2D

@export_group("Skill Slot Feedback")
## Tint applied to locked or empty special skill slots.
@export var locked_slot_modulate: Color = Color(0.28, 0.32, 0.30, 0.52)
## Tint applied when unlocked but player does not have enough energy.
@export var low_energy_slot_modulate: Color = Color(0.55, 0.60, 0.58, 0.72)
## Tint applied when unlocked and castable.
@export var ready_slot_modulate: Color = Color(1.0, 1.0, 1.0, 1.0)
## Brief flash color played when a skill cooldown completes.
@export var ready_flash_color: Color = Color(0.84, 1.0, 0.90, 0.88)
## Duration in seconds of the ready flash tween.
@export_range(0.05, 0.6, 0.02) var ready_flash_duration: float = 0.24

var _mask_nodes: Array[TextureRect] = []
var _shake_tween: Tween = null
var _base_masks_x: float = 0.0
var _low_hp_active: bool = false
var _low_hp_pulse_time: float = 0.0
var _low_hp_edges: Array[ColorRect] = []

var _slot_roots: Array[Control] = []
var _slot_icons: Array[TextureRect] = []
var _slot_radials: Array[TextureProgressBar] = []
var _slot_flashes: Array[ColorRect] = []
var _slot_key_hints: Array[Label] = []
var _slot_flash_tweens: Array[Tween] = [null, null, null, null]
var _slot_skills: Array[SkillData] = [null, null, null, null]
var _slot_on_cooldown: Array[bool] = [false, false, false, false]
var _slot_was_ready: Array[bool] = [false, false, false, false]
const SLOT_KEY_LABELS: Array[String] = ["U", "I", "O", "P"]

@onready var _skill_icon: TextureRect = $TopLeftMargin/RootRow/SkillColumn/AbilityFrame/SkillIcon
@onready var _ability_pips: Label = $TopLeftMargin/RootRow/SkillColumn/AbilityPips
@onready var _masks_row: HBoxContainer = $TopLeftMargin/RootRow/VitalsColumn/MasksRow
@onready var _energy_bar: ProgressBar = $TopLeftMargin/RootRow/VitalsColumn/EnergyBarFrame/EnergyBar
@onready var _skill_slots_row: HBoxContainer = $TopLeftMargin/RootRow/VitalsColumn/SkillSlotsRow
@onready var _shard_label: Label = $TopLeftMargin/RootRow/VitalsColumn/ShardRow/ShardCountLabel
@onready var _orb_label: Label = get_node_or_null("TopLeftMargin/RootRow/VitalsColumn/OrbRow/OrbCountLabel") as Label


func _ready() -> void:
	_base_masks_x = _masks_row.position.x
	_cache_skill_slot_nodes()
	_build_low_hp_vignette()

	EventBus.player_health_changed.connect(_on_player_health_changed)
	EventBus.player_damaged.connect(_on_player_damaged)
	EventBus.player_energy_changed.connect(_on_player_energy_changed)
	EventBus.ability_unlocked.connect(_on_ability_unlocked)
	EventBus.item_collected.connect(_on_item_collected)
	EventBus.room_entered.connect(_on_room_entered)
	EventBus.skill_slots_changed.connect(_on_skill_slots_changed)
	EventBus.skill_unlocked.connect(_on_skill_unlocked)
	EventBus.skill_cooldown_changed.connect(_on_skill_cooldown_changed)
	EventBus.moss_orbs_changed.connect(_on_moss_orbs_changed)

	refresh_all()


## Refreshes masks, energy bar, ability frame, special skill slots, and shard readout from GameState.
func refresh_all() -> void:
	_update_masks(GameState.current_hp, GameState.max_hp)
	_on_player_energy_changed(GameState.energy, GameState.max_energy)
	_refresh_skill_frame()
	_sync_slots_from_active_player()
	_refresh_all_skill_slots()
	_refresh_shards()
	_refresh_orbs()


func _cache_skill_slot_nodes() -> void:
	_slot_roots.clear()
	_slot_icons.clear()
	_slot_radials.clear()
	_slot_flashes.clear()
	_slot_key_hints.clear()

	for i: int in range(SKILL_SLOT_COUNT):
		var slot_root: Control = _skill_slots_row.get_node_or_null("Slot%d" % i) as Control
		if slot_root == null:
			continue
		_slot_roots.append(slot_root)
		_slot_icons.append(slot_root.get_node("Icon") as TextureRect)
		_slot_radials.append(slot_root.get_node("CooldownRadial") as TextureProgressBar)
		_slot_flashes.append(slot_root.get_node("ReadyFlash") as ColorRect)
		_slot_key_hints.append(slot_root.get_node("KeyHint") as Label)


func _sync_slots_from_active_player() -> void:
	var player: Player = get_tree().get_first_node_in_group(RoomManager.PLAYER_GROUP) as Player
	if player == null:
		return
	var caster: SkillCaster = player.get_skill_caster()
	if caster == null:
		return
	for i: int in range(SKILL_SLOT_COUNT):
		_slot_skills[i] = caster.get_skill(i)
		var rem: float = caster.get_cooldown_remaining(i)
		var dur: float = caster.get_cooldown_duration(i)
		_slot_on_cooldown[i] = rem > 0.0
		if i < _slot_radials.size():
			_slot_radials[i].value = clampf(rem / dur, 0.0, 1.0) if (dur > 0.0 and rem > 0.0) else 0.0


func _on_player_health_changed(current_hp: int, max_hp: int) -> void:
	_update_masks(current_hp, max_hp)


func _on_player_damaged(_amount: int, current_hp: int, max_hp: int, _source_pos: Vector2) -> void:
	_update_masks(current_hp, max_hp)
	_shake_masks()


func _on_player_energy_changed(current_energy: float, max_energy: float) -> void:
	_energy_bar.max_value = maxf(max_energy, 1.0)
	_energy_bar.value = clampf(current_energy, 0.0, max_energy)
	_refresh_all_skill_slots()


func _on_ability_unlocked(_ability_name: StringName) -> void:
	_refresh_skill_frame()


func _on_item_collected(_item_id: StringName, _item_type: StringName, _amount: int) -> void:
	_refresh_shards()


func _on_room_entered(_room_path: String, _spawn_id: StringName) -> void:
	refresh_all()


func _on_skill_slots_changed(slots: Array) -> void:
	for i: int in range(SKILL_SLOT_COUNT):
		if i < slots.size() and slots[i] is SkillData:
			_slot_skills[i] = slots[i] as SkillData
		else:
			_slot_skills[i] = null
	_refresh_all_skill_slots()


func _on_skill_unlocked(_skill_id: StringName) -> void:
	_refresh_all_skill_slots()


func _on_skill_cooldown_changed(slot_index: int, _skill_id: StringName, remaining: float, duration: float) -> void:
	if slot_index < 0 or slot_index >= _slot_radials.size():
		return

	var ratio: float = clampf(remaining / duration, 0.0, 1.0) if (duration > 0.0 and remaining > 0.0) else 0.0
	_slot_radials[slot_index].value = ratio

	var was_cooling: bool = _slot_on_cooldown[slot_index]
	var is_cooling: bool = remaining > 0.0
	_slot_on_cooldown[slot_index] = is_cooling

	if was_cooling and not is_cooling:
		_refresh_all_skill_slots()
	elif not was_cooling and is_cooling:
		_slot_was_ready[slot_index] = false


func _refresh_all_skill_slots() -> void:
	for i: int in range(mini(SKILL_SLOT_COUNT, _slot_roots.size())):
		var skill: SkillData = _slot_skills[i]
		var slot_root: Control = _slot_roots[i]
		var icon_rect: TextureRect = _slot_icons[i]
		var key_hint: Label = _slot_key_hints[i] if i < _slot_key_hints.size() else null

		if skill == null:
			icon_rect.texture = null
			slot_root.modulate = locked_slot_modulate
			icon_rect.modulate = Color.WHITE
			if key_hint != null:
				key_hint.text = ""
			_slot_was_ready[i] = false
			continue

		icon_rect.texture = skill.icon
		var unlocked: bool = GameState.has_skill(skill.id, skill.unlock_flag)
		var enough_energy: bool = GameState.energy >= skill.energy_cost
		var is_ready_now: bool = unlocked and enough_energy and not _slot_on_cooldown[i]

		if not unlocked:
			slot_root.modulate = Color(0.55, 0.58, 0.56, 0.72)
			icon_rect.modulate = locked_slot_modulate
			if key_hint != null:
				key_hint.text = "X"
				key_hint.modulate = Color(0.65, 0.55, 0.48, 0.85)
		elif not enough_energy:
			slot_root.modulate = Color(0.85, 0.88, 0.86, 0.92)
			icon_rect.modulate = low_energy_slot_modulate
			if key_hint != null:
				key_hint.text = SLOT_KEY_LABELS[i]
				key_hint.modulate = Color(0.65, 0.72, 0.68, 0.85)
		else:
			slot_root.modulate = ready_slot_modulate
			icon_rect.modulate = Color.WHITE
			if key_hint != null:
				key_hint.text = SLOT_KEY_LABELS[i]
				key_hint.modulate = Color(1.0, 0.96, 0.82, 1.0)
			if is_ready_now and not _slot_was_ready[i]:
				_play_slot_ready_flash(i)

		_slot_was_ready[i] = is_ready_now


func _play_slot_ready_flash(slot_index: int) -> void:
	if slot_index < 0 or slot_index >= _slot_flashes.size():
		return
	var flash_rect: ColorRect = _slot_flashes[slot_index]
	if _slot_flash_tweens[slot_index] != null and _slot_flash_tweens[slot_index].is_valid():
		_slot_flash_tweens[slot_index].kill()

	flash_rect.color = ready_flash_color
	var target_color: Color = Color(ready_flash_color.r, ready_flash_color.g, ready_flash_color.b, 0.0)
	var tween: Tween = create_tween()
	tween.tween_property(flash_rect, "color", target_color, maxf(ready_flash_duration, 0.05))
	_slot_flash_tweens[slot_index] = tween


func _update_masks(current_hp: int, max_hp: int) -> void:
	var target_count: int = maxi(max_hp, 1)
	if _mask_nodes.size() != target_count:
		for child: Node in _masks_row.get_children():
			child.queue_free()
		_mask_nodes.clear()

		for _i: int in range(target_count):
			var tex_rect: TextureRect = TextureRect.new()
			tex_rect.custom_minimum_size = Vector2(16, 16)
			tex_rect.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
			tex_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
			_masks_row.add_child(tex_rect)
			_mask_nodes.append(tex_rect)

	var exact_hp: float = clampf(GameState.current_hp_exact, 0.0, float(target_count))
	for i: int in range(_mask_nodes.size()):
		var mask_rect: TextureRect = _mask_nodes[i]
		var half_cover: ColorRect = mask_rect.get_node_or_null("HalfCover") as ColorRect
		if float(i + 1) <= exact_hp + 0.01:
			mask_rect.texture = mask_full_texture
			mask_rect.modulate = Color.WHITE
			if half_cover != null:
				half_cover.visible = false
		elif float(i) < exact_hp - 0.01:
			mask_rect.texture = mask_full_texture
			mask_rect.modulate = Color(1.0, 0.88, 0.65, 1.0)
			if half_cover == null:
				half_cover = ColorRect.new()
				half_cover.name = "HalfCover"
				half_cover.color = Color(0.05, 0.07, 0.07, 0.88)
				half_cover.mouse_filter = Control.MOUSE_FILTER_IGNORE
				half_cover.position = Vector2(8.0, 0.0)
				half_cover.size = Vector2(8.0, 16.0)
				mask_rect.add_child(half_cover)
			half_cover.visible = true
		else:
			mask_rect.texture = mask_empty_texture
			mask_rect.modulate = Color(0.85, 0.88, 0.86, 0.92)
			if half_cover != null:
				half_cover.visible = false

	_set_low_hp_active(exact_hp <= 1.0)


func _process(delta: float) -> void:
	if not _low_hp_active or _low_hp_edges.is_empty():
		return
	_low_hp_pulse_time += delta * 5.2
	var beat: float = pow(0.5 + 0.5 * sin(_low_hp_pulse_time), 2.0)
	var alpha: float = lerpf(0.06, 0.28, beat)
	for edge: ColorRect in _low_hp_edges:
		edge.color.a = alpha


func _build_low_hp_vignette() -> void:
	var thickness: float = 6.0
	var defs: Array[Dictionary] = [
		{"name": "LowHpTop", "al": 0.0, "at": 0.0, "ar": 1.0, "ab": 0.0, "ol": 0.0, "ot": 0.0, "or": 0.0, "ob": thickness},
		{"name": "LowHpBottom", "al": 0.0, "at": 1.0, "ar": 1.0, "ab": 1.0, "ol": 0.0, "ot": -thickness, "or": 0.0, "ob": 0.0},
		{"name": "LowHpLeft", "al": 0.0, "at": 0.0, "ar": 0.0, "ab": 1.0, "ol": 0.0, "ot": thickness, "or": thickness, "ob": -thickness},
		{"name": "LowHpRight", "al": 1.0, "at": 0.0, "ar": 1.0, "ab": 1.0, "ol": -thickness, "ot": thickness, "or": 0.0, "ob": -thickness},
	]
	for d: Dictionary in defs:
		var edge: ColorRect = ColorRect.new()
		edge.name = String(d["name"])
		edge.mouse_filter = Control.MOUSE_FILTER_IGNORE
		edge.anchor_left = float(d["al"])
		edge.anchor_top = float(d["at"])
		edge.anchor_right = float(d["ar"])
		edge.anchor_bottom = float(d["ab"])
		edge.offset_left = float(d["ol"])
		edge.offset_top = float(d["ot"])
		edge.offset_right = float(d["or"])
		edge.offset_bottom = float(d["ob"])
		edge.color = Color(0.86, 0.14, 0.16, 0.0)
		edge.visible = false
		add_child(edge)
		_low_hp_edges.append(edge)


func _set_low_hp_active(active: bool) -> void:
	_low_hp_active = active
	if not active:
		_low_hp_pulse_time = 0.0
	for edge: ColorRect in _low_hp_edges:
		edge.visible = active
		if not active:
			edge.color.a = 0.0


func _refresh_skill_frame() -> void:
	var has_wc: bool = GameState.has_ability(GameState.ABILITY_WALL_CLING)
	var has_dash: bool = GameState.has_ability(GameState.ABILITY_DASH)
	var has_dj: bool = GameState.has_ability(GameState.ABILITY_DOUBLE_JUMP)

	if has_wc and icon_wall_cling != null:
		_skill_icon.texture = icon_wall_cling
	elif has_dash and icon_dash != null:
		_skill_icon.texture = icon_dash
	elif has_dj and icon_double_jump != null:
		_skill_icon.texture = icon_double_jump
	else:
		_skill_icon.texture = icon_default_skill

	var pips: PackedStringArray = []
	if has_dj:
		pips.append("DJ")
	if has_dash:
		pips.append("DS")
	if has_wc:
		pips.append("WC")
	_ability_pips.text = " ".join(pips) if not pips.is_empty() else "--"


func _refresh_shards() -> void:
	_shard_label.text = "%d/%d" % [GameState.ember_shards, GameState.MAX_EMBER_SHARDS]


func _on_moss_orbs_changed(_current_orbs: int) -> void:
	_refresh_orbs()


func _refresh_orbs() -> void:
	if _orb_label != null:
		_orb_label.text = str(GameState.moss_orbs)


func _shake_masks() -> void:
	if _shake_tween != null and _shake_tween.is_valid():
		_shake_tween.kill()
	_shake_tween = create_tween()
	_shake_tween.tween_property(_masks_row, "position:x", _base_masks_x - 2.0, 0.04)
	_shake_tween.tween_property(_masks_row, "position:x", _base_masks_x + 2.0, 0.04)
	_shake_tween.tween_property(_masks_row, "position:x", _base_masks_x - 1.0, 0.04)
	_shake_tween.tween_property(_masks_row, "position:x", _base_masks_x, 0.04)
