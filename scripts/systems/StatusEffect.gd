class_name StatusEffect
extends Node
## Reusable status effect component supporting movement Slow and Damage-Over-Time (DoT).
##
## Attach as a child of any `BaseEnemy`, boss, or character — or call
## `StatusEffect.get_or_create(target)` to attach lazily at runtime.

const NODE_NAME: StringName = &"StatusEffect"

## Emitted whenever the combined movement speed multiplier changes (1.0 = normal).
signal speed_multiplier_changed(multiplier: float)
## Emitted when rooted state toggles on or off.
signal rooted_changed(is_rooted_now: bool)
## Emitted when a slow, root, or DoT status effect is added or refreshed.
signal status_applied(effect_id: StringName, kind: StringName)
## Emitted when a slow, root, or DoT status effect expires or is explicitly removed.
signal status_expired(effect_id: StringName, kind: StringName)
## Emitted each time a DoT deals damage to the host.
signal dot_ticked(effect_id: StringName, damage: int)

## Lowest speed multiplier allowed even when stacking heavy slows.
@export_range(0.1, 0.9, 0.05) var min_speed_multiplier: float = 0.25
## Subtle tint blended onto the host visual while slowed.
@export var slow_tint_color: Color = Color(0.62, 0.98, 0.84, 1.0)
## Subtle tint blended onto the host visual while rooted.
@export var root_tint_color: Color = Color(0.84, 0.96, 0.62, 1.0)
## Subtle tint blended onto the host visual while afflicted by a DoT.
@export var dot_tint_color: Color = Color(0.72, 1.0, 0.78, 1.0)

# Active slow effects: effect_id (StringName) -> { "amount": float, "remaining": float }
var _slows: Dictionary = {}
# Active root effects: effect_id (StringName) -> float (remaining seconds)
var _roots: Dictionary = {}
# Active DoT effects: effect_id (StringName) -> { "damage": int, "interval": float, "tick_timer": float, "remaining": float }
var _dots: Dictionary = {}
var _current_speed_multiplier: float = 1.0
var _was_rooted: bool = false
var _host_visual: CanvasItem = null
var _host_base_modulate: Color = Color.WHITE


## Helper that finds an existing StatusEffect child on `target` or creates and attaches one.
static func get_or_create(target: Node) -> StatusEffect:
	if target == null or not is_instance_valid(target):
		return null
	var existing: StatusEffect = target.get_node_or_null(NodePath(String(NODE_NAME))) as StatusEffect
	if existing != null:
		return existing
	for child: Node in target.get_children():
		if child is StatusEffect:
			return child as StatusEffect
	var created: StatusEffect = StatusEffect.new()
	created.name = String(NODE_NAME)
	target.add_child(created)
	return created


func _ready() -> void:
	_cache_host_visual()


func _process(delta: float) -> void:
	_tick_slows(delta)
	_tick_roots(delta)
	_tick_dots(delta)


## Applies or refreshes a Root status (immobilizes host) for `duration` seconds.
func apply_root(effect_id: StringName, duration: float) -> void:
	if duration <= 0.0:
		return
	var is_new: bool = not _roots.has(effect_id)
	var prev_rem: float = float(_roots.get(effect_id, 0.0))
	_roots[effect_id] = maxf(prev_rem, duration)
	_update_rooted_state()
	_refresh_visual_tint()
	if is_new:
		status_applied.emit(effect_id, &"root")


## Applies or refreshes a movement slow (`slow_fraction = 0.4` means -40% speed) for `duration` seconds.
func apply_slow(effect_id: StringName, slow_fraction: float, duration: float) -> void:
	if duration <= 0.0 or slow_fraction <= 0.0:
		return
	var clamped: float = clampf(slow_fraction, 0.0, 1.0 - min_speed_multiplier)
	var is_new: bool = not _slows.has(effect_id)
	_slows[effect_id] = {
		"amount": clamped,
		"remaining": duration,
	}
	_recompute_speed_multiplier()
	_refresh_visual_tint()
	if is_new:
		status_applied.emit(effect_id, &"slow")


## Applies or refreshes a Damage-over-Time effect without resetting its active tick countdown.
func apply_dot(
	effect_id: StringName,
	damage_per_tick: int,
	tick_interval: float,
	duration: float,
	tick_immediately: bool = false
) -> void:
	if damage_per_tick <= 0 or tick_interval <= 0.0 or duration <= 0.0:
		return
	var is_new: bool = not _dots.has(effect_id)
	if is_new:
		_dots[effect_id] = {
			"damage": damage_per_tick,
			"interval": tick_interval,
			"tick_timer": 0.0 if tick_immediately else tick_interval,
			"remaining": duration,
		}
		status_applied.emit(effect_id, &"dot")
	else:
		var entry: Dictionary = _dots[effect_id] as Dictionary
		entry["damage"] = damage_per_tick
		entry["interval"] = tick_interval
		entry["remaining"] = maxf(float(entry["remaining"]), duration)
	_refresh_visual_tint()


## Removes a specific slow, root, and/or DoT source immediately.
func remove_effect(effect_id: StringName) -> void:
	var changed: bool = false
	if _slows.has(effect_id):
		_slows.erase(effect_id)
		changed = true
		status_expired.emit(effect_id, &"slow")
	if _roots.has(effect_id):
		_roots.erase(effect_id)
		changed = true
		status_expired.emit(effect_id, &"root")
	if _dots.has(effect_id):
		_dots.erase(effect_id)
		changed = true
		status_expired.emit(effect_id, &"dot")
	if changed:
		_recompute_speed_multiplier()
		_update_rooted_state()
		_refresh_visual_tint()


## Clears all active slows, roots, and DoTs.
func clear_all() -> void:
	var had_any: bool = not _slows.is_empty() or not _roots.is_empty() or not _dots.is_empty()
	_slows.clear()
	_roots.clear()
	_dots.clear()
	if had_any:
		_recompute_speed_multiplier()
		_update_rooted_state()
		_refresh_visual_tint()


## Returns the current movement speed multiplier (0.0 when rooted, e.g. 0.6 when slowed by 40%).
func get_speed_multiplier() -> float:
	if is_rooted():
		return 0.0
	return _current_speed_multiplier


## Returns true if at least one slow status is currently active.
func is_slowed() -> bool:
	return not _slows.is_empty()


## Returns true if at least one root status is currently active.
func is_rooted() -> bool:
	return not _roots.is_empty()


## Returns true if at least one DoT status is currently active.
func has_dot() -> bool:
	return not _dots.is_empty()


func _tick_slows(delta: float) -> void:
	if _slows.is_empty():
		return
	var expired: Array[StringName] = []
	for key: Variant in _slows.keys():
		var entry: Dictionary = _slows[key] as Dictionary
		var rem: float = float(entry["remaining"]) - delta
		if rem <= 0.0:
			expired.append(key as StringName)
		else:
			entry["remaining"] = rem

	if not expired.is_empty():
		for eid: StringName in expired:
			_slows.erase(eid)
			status_expired.emit(eid, &"slow")
		_recompute_speed_multiplier()
		_refresh_visual_tint()


func _tick_roots(delta: float) -> void:
	if _roots.is_empty():
		return
	var expired: Array[StringName] = []
	for key: Variant in _roots.keys():
		var rem: float = float(_roots[key]) - delta
		if rem <= 0.0:
			expired.append(key as StringName)
		else:
			_roots[key] = rem

	if not expired.is_empty():
		for eid: StringName in expired:
			_roots.erase(eid)
			status_expired.emit(eid, &"root")
		_update_rooted_state()
		_refresh_visual_tint()


func _update_rooted_state() -> void:
	var now_rooted: bool = not _roots.is_empty()
	if now_rooted != _was_rooted:
		_was_rooted = now_rooted
		rooted_changed.emit(now_rooted)


func _tick_dots(delta: float) -> void:
	if _dots.is_empty():
		return
	var host: Node = get_parent()
	if host == null or not is_instance_valid(host):
		_dots.clear()
		return
	if host is BaseEnemy and (host as BaseEnemy).current_state == BaseEnemy.State.DEAD:
		clear_all()
		return

	var expired: Array[StringName] = []
	for key: Variant in _dots.keys():
		var entry: Dictionary = _dots[key] as Dictionary
		var rem: float = float(entry["remaining"]) - delta
		var tick_timer: float = float(entry["tick_timer"]) - delta
		var interval: float = maxf(float(entry["interval"]), 0.05)

		while tick_timer <= 0.0 and rem > -delta:
			tick_timer += interval
			_apply_dot_damage(host, key as StringName, int(entry["damage"]))
			if host is BaseEnemy and (host as BaseEnemy).current_state == BaseEnemy.State.DEAD:
				clear_all()
				return

		if rem <= 0.0:
			expired.append(key as StringName)
		else:
			entry["remaining"] = rem
			entry["tick_timer"] = tick_timer

	if not expired.is_empty():
		for eid: StringName in expired:
			_dots.erase(eid)
			status_expired.emit(eid, &"dot")
		_refresh_visual_tint()


func _apply_dot_damage(host: Node, effect_id: StringName, dmg: int) -> void:
	if dmg <= 0 or not host.has_method("take_damage"):
		return
	var pos: Vector2 = (host as Node2D).global_position if host is Node2D else Vector2.ZERO
	if host is BaseEnemy:
		# Apply DoT without knocking the enemy around or interrupting its slow walk.
		host.call("take_damage", dmg, Vector2.ZERO, pos)
		GameState.notify_combat_activity()
	else:
		host.call("take_damage", dmg, pos)
	dot_ticked.emit(effect_id, dmg)


func _recompute_speed_multiplier() -> void:
	var strongest_slow: float = 0.0
	for entry_v: Variant in _slows.values():
		var entry: Dictionary = entry_v as Dictionary
		strongest_slow = maxf(strongest_slow, float(entry["amount"]))

	var next_mult: float = clampf(1.0 - strongest_slow, min_speed_multiplier, 1.0)
	if not is_equal_approx(next_mult, _current_speed_multiplier):
		_current_speed_multiplier = next_mult
		speed_multiplier_changed.emit(_current_speed_multiplier)


func _cache_host_visual() -> void:
	var host: Node = get_parent()
	if host == null:
		return
	var visual: CanvasItem = host.get_node_or_null("Visual") as CanvasItem
	if visual == null:
		visual = host.get_node_or_null("AnimatedSprite2D") as CanvasItem
	if visual != null:
		_host_visual = visual
		_host_base_modulate = visual.modulate


func _refresh_visual_tint() -> void:
	if _host_visual == null or not is_instance_valid(_host_visual):
		_cache_host_visual()
	if _host_visual == null:
		return

	if is_rooted():
		_host_visual.modulate = _host_base_modulate * root_tint_color
	elif is_slowed():
		_host_visual.modulate = _host_base_modulate * slow_tint_color
	elif has_dot():
		_host_visual.modulate = _host_base_modulate * dot_tint_color
	else:
		_host_visual.modulate = _host_base_modulate
