class_name PixelRingBurst
extends Node2D
## Crisp pixel-art expanding ring VFX (used for Double Jump, Focus Heal, Checkpoint, and Shield Break).

var ring_color: Color = Color(0.68, 1.0, 0.88, 0.9)
var start_radius: float = 4.0
var end_radius: float = 20.0
var squash_y: float = 0.45
var duration: float = 0.28

var _elapsed: float = 0.0


func _process(delta: float) -> void:
	_elapsed += delta
	if _elapsed >= duration:
		queue_free()
		return
	queue_redraw()


func _draw() -> void:
	var t: float = clampf(_elapsed / maxf(duration, 0.01), 0.0, 1.0)
	var ease_t: float = 1.0 - pow(1.0 - t, 2.0)
	var rx: float = roundf(lerpf(start_radius, end_radius, ease_t))
	var ry: float = maxf(roundf(rx * squash_y), 1.0)
	var alpha: float = ring_color.a * (1.0 - t)
	var col: Color = Color(ring_color.r, ring_color.g, ring_color.b, alpha)

	var segments: int = 16
	var pts: PackedVector2Array = PackedVector2Array()
	for i: int in range(segments + 1):
		var a: float = (float(i) / float(segments)) * TAU
		pts.append(Vector2(roundf(cos(a) * rx), roundf(sin(a) * ry)))
	draw_polyline(pts, col, 1.0, false)
