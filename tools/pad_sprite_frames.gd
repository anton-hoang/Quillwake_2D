@tool
extends EditorScript
## Audits sprite sheets in `res://assets/sprites/` to guarantee every frame has
## at least 1px of transparent padding on all 4 edges so `pixel_outline.gdshader`
## never clips or bleeds across adjacent atlas frames.
##
## Run from the Godot Script Editor via: File -> Run (Ctrl+Shift+X).

## Mapping of sprite sheet paths to their frame size (`Vector2i(width, height)`).
const SPRITE_SHEETS: Dictionary = {
	"res://assets/sprites/player_wanderer_sheet.png": Vector2i(32, 32),
	"res://assets/sprites/enemy_moss_crawler_sheet.png": Vector2i(32, 32),
	"res://assets/sprites/enemy_spore_drifter_sheet.png": Vector2i(32, 32),
	"res://assets/sprites/boss_rootmother_sheet.png": Vector2i(160, 160),
}

const ALPHA_THRESHOLD: float = 0.05


func _run() -> void:
	var changed_files: PackedStringArray = []
	var checked_count: int = 0

	for path_variant: Variant in SPRITE_SHEETS.keys():
		var res_path: String = String(path_variant)
		var frame_size: Vector2i = SPRITE_SHEETS[path_variant] as Vector2i
		if not ResourceLoader.exists(res_path):
			push_warning("PadSpriteFrames: Missing file '%s', skipping." % res_path)
			continue

		checked_count += 1
		var fixed_frames: int = _audit_and_pad_sheet(res_path, frame_size)
		if fixed_frames > 0:
			changed_files.append("%s (%d frame(s) adjusted)" % [res_path, fixed_frames])

	if changed_files.is_empty():
		print("PadSpriteFrames: Checked %d sheet(s) — all frames already have >= 1px transparent padding." % checked_count)
	else:
		print("PadSpriteFrames: Checked %d sheet(s). Modified %d file(s):" % [checked_count, changed_files.size()])
		for entry: String in changed_files:
			print("  - %s" % entry)
		var fs: EditorFileSystem = EditorInterface.get_resource_filesystem()
		if fs != null:
			fs.scan()


func _audit_and_pad_sheet(res_path: String, frame_size: Vector2i) -> int:
	var abs_path: String = ProjectSettings.globalize_path(res_path)
	var img: Image = Image.new()
	var err: Error = img.load(abs_path)
	if err != OK:
		push_error("PadSpriteFrames: Failed to load '%s' (err %d)." % [res_path, err])
		return 0

	if img.get_format() != Image.FORMAT_RGBA8:
		img.convert(Image.FORMAT_RGBA8)

	var fw: int = frame_size.x
	var fh: int = frame_size.y
	var cols: int = img.get_width() / fw
	var rows: int = img.get_height() / fh
	var modified_frames: int = 0

	for row: int in range(rows):
		for col: int in range(cols):
			var ox: int = col * fw
			var oy: int = row * fh
			var bounds: Rect2i = _get_opaque_bounds(img, ox, oy, fw, fh)
			if bounds.size.x <= 0 or bounds.size.y <= 0:
				continue

			var touches_left: bool = bounds.position.x == 0
			var touches_right: bool = bounds.end.x >= fw
			var touches_top: bool = bounds.position.y == 0
			var touches_bottom: bool = bounds.end.y >= fh
			if not (touches_left or touches_right or touches_top or touches_bottom):
				continue

			# Compute inward shift that preserves exact frame dimensions when opposite side has room.
			var shift_x: int = 0
			var shift_y: int = 0
			if touches_left and not touches_right and bounds.end.x <= fw - 2:
				shift_x = 1
			elif touches_right and not touches_left and bounds.position.x >= 2:
				shift_x = -1

			if touches_top and not touches_bottom and bounds.end.y <= fh - 2:
				shift_y = 1
			elif touches_bottom and not touches_top and bounds.position.y >= 2:
				shift_y = -1

			var frame_copy: Image = img.get_region(Rect2i(ox, oy, fw, fh))
			# Clear destination cell cleanly.
			img.fill_rect(Rect2i(ox, oy, fw, fh), Color(0.0, 0.0, 0.0, 0.0))

			# Copy pixels shifted inward, keeping the 1px outer frame border strictly transparent.
			for py: int in range(fh):
				var dy: int = py + shift_y
				if dy < 1 or dy >= fh - 1:
					continue
				for px: int in range(fw):
					var dx: int = px + shift_x
					if dx < 1 or dx >= fw - 1:
						continue
					var c: Color = frame_copy.get_pixel(px, py)
					if c.a > ALPHA_THRESHOLD:
						img.set_pixel(ox + dx, oy + dy, c)

			modified_frames += 1

	if modified_frames > 0:
		var save_err: Error = img.save_png(abs_path)
		if save_err != OK:
			push_error("PadSpriteFrames: Failed to save '%s' (err %d)." % [res_path, save_err])
			return 0

	return modified_frames


func _get_opaque_bounds(img: Image, ox: int, oy: int, fw: int, fh: int) -> Rect2i:
	var min_x: int = fw
	var min_y: int = fh
	var max_x: int = -1
	var max_y: int = -1

	for py: int in range(fh):
		for px: int in range(fw):
			if img.get_pixel(ox + px, oy + py).a > ALPHA_THRESHOLD:
				if px < min_x:
					min_x = px
				if py < min_y:
					min_y = py
				if px > max_x:
					max_x = px
				if py > max_y:
					max_y = py

	if max_x < min_x or max_y < min_y:
		return Rect2i()
	return Rect2i(min_x, min_y, max_x - min_x + 1, max_y - min_y + 1)
