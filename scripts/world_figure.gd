extends Node2D
class_name WorldFigure
## Procedural lantern-ink figure. One ink language for every kind; no sprite sheets.

const INK := Color(0.10, 0.07, 0.05, 1.0)
const CLOAK_WARM := Color(0.64, 0.36, 0.18, 1.0)
const FACE_CREAM := Color(0.96, 0.90, 0.76, 1.0)
const LANTERN := Color(0.98, 0.76, 0.28, 1.0)
const RUST := Color(0.70, 0.32, 0.16, 1.0)
const TEAL := Color(0.15, 0.48, 0.46, 1.0)
const IRON := Color(0.45, 0.47, 0.51, 1.0)
const GOLD := Color(0.84, 0.64, 0.22, 1.0)
const NPC_CLOTH := Color(0.46, 0.32, 0.22, 1.0)

const BOB_AMPLITUDE := 1.45
const BOB_SPEED := 2.2
const HEAD_LEAN := 4.5
const LANTERN_REACH := 11.0
const LANTERN_SIDE := 4.5

var _kind: String = "hero"
var _facing: Vector2 = Vector2.DOWN
var _cloak: Color = CLOAK_WARM
var _has_tint: bool = false
var _time: float = 0.0


func _process(delta: float) -> void:
	_time += delta
	queue_redraw()


func set_tint(col: Color) -> void:
	col.a = 1.0
	_cloak = col
	_has_tint = true
	queue_redraw()


func set_facing(dir: Vector2) -> void:
	if dir.length_squared() > 0.01:
		_facing = dir.normalized()
	queue_redraw()


func set_kind(kind: String) -> void:
	_kind = _normalize_kind(kind)
	if not _has_tint:
		_cloak = _palette_for(_kind)
	queue_redraw()


func _normalize_kind(kind: String) -> String:
	var next := kind.strip_edges().to_lower()
	match next:
		"npc", "merchant", "bandit", "lurker", "warden", "hero":
			return next
		_:
			return "hero"


func _palette_for(kind: String) -> Color:
	match kind:
		"npc":
			return NPC_CLOTH
		"merchant":
			return GOLD
		"bandit":
			return RUST
		"lurker":
			return TEAL
		"warden":
			return IRON
		_:
			return CLOAK_WARM


func _face_dir() -> Vector2:
	if _facing.length_squared() < 0.0001:
		return Vector2.DOWN
	return _facing.normalized()


func _draw() -> void:
	var bob := sin(_time * BOB_SPEED) * BOB_AMPLITUDE
	var face := _face_dir()
	var side := Vector2(-face.y, face.x)
	var origin := Vector2(0.0, bob)
	_draw_ground_glow(origin, face)
	_draw_cloak(origin, face)
	_draw_kind_marks(origin, face)
	_draw_head(origin, face, side)
	_draw_lantern(origin, face, side)


func _draw_ground_glow(origin: Vector2, face: Vector2) -> void:
	var pool := origin + Vector2(0.0, 16.0) + face * 6.0
	var glow := Color(LANTERN.r, LANTERN.g, LANTERN.b, 0.16)
	draw_circle(pool, 12.0, glow)


func _body_metrics() -> Vector4:
	## x shoulder half-width, y hem half-width, z cloak top, w hem foot.
	match _kind:
		"lurker":
			return Vector4(11.0, 16.0, -8.0, 10.0)
		"warden":
			return Vector4(13.0, 12.0, -26.0, 14.0)
		"merchant":
			return Vector4(10.0, 15.0, -22.0, 14.0)
		"bandit":
			return Vector4(9.0, 12.0, -20.0, 14.0)
		"npc":
			return Vector4(8.0, 11.0, -20.0, 13.0)
		_:
			return Vector4(9.0, 13.0, -22.0, 14.0)


func _cloak_points(origin: Vector2, face: Vector2) -> PackedVector2Array:
	var m := _body_metrics()
	var shoulder := m.x
	var hem := m.y
	var top := m.z
	var foot := m.w
	var lean := face.x * 2.4
	if _kind == "lurker":
		return PackedVector2Array(
			[
				origin + Vector2(-hem, 2.0),
				origin + Vector2(-shoulder * 0.7, top),
				origin + Vector2(shoulder * 0.7, top),
				origin + Vector2(hem, 2.0),
				origin + Vector2(hem * 0.4, foot),
				origin + Vector2(-hem * 0.4, foot),
			]
		)
	return PackedVector2Array(
		[
			origin + Vector2(-shoulder + lean, top),
			origin + Vector2(shoulder + lean, top),
			origin + Vector2(hem + lean * 0.3, foot),
			origin + Vector2(-hem + lean * 0.3, foot),
		]
	)


func _draw_cloak(origin: Vector2, face: Vector2) -> void:
	var pts := _cloak_points(origin, face)
	draw_colored_polygon(pts, _cloak)
	_stroke(pts, INK, 1.6)
	if pts.size() >= 2:
		draw_line(pts[0], pts[1], _cloak.lightened(0.22), 1.2, true)


func _draw_kind_marks(origin: Vector2, face: Vector2) -> void:
	if _kind == "merchant":
		var pack := origin + Vector2(0.0, -6.0) - face * 7.0
		draw_circle(pack, 6.5, _cloak.darkened(0.22))
		draw_arc(pack, 6.5, 0.0, TAU, 14, INK, 1.3, true)
	elif _kind == "warden":
		var seam := Color(0.78, 0.79, 0.82, 0.85)
		draw_line(origin + Vector2(-14.0, -18.0), origin + Vector2(14.0, -18.0), INK, 2.2, true)
		draw_line(origin + Vector2(0.0, -26.0), origin + Vector2(0.0, 10.0), seam, 1.4, true)
	elif _kind == "bandit":
		var peak := origin + Vector2(face.x * 2.0, -32.0)
		var hood := PackedVector2Array(
			[
				peak,
				origin + Vector2(8.0, -18.0),
				origin + Vector2(-8.0, -18.0),
			]
		)
		draw_colored_polygon(hood, _cloak.darkened(0.2))
		_stroke(hood, INK, 1.5)


func _head_y() -> float:
	match _kind:
		"lurker":
			return -10.0
		"warden":
			return -30.0
		"bandit":
			return -22.0
		_:
			return -26.0


func _draw_head(origin: Vector2, face: Vector2, side: Vector2) -> void:
	var center := origin + Vector2(0.0, _head_y()) + face * HEAD_LEAN
	var hood_r := 7.0
	if _kind == "lurker":
		hood_r = 5.2
	elif _kind == "warden":
		hood_r = 6.2
	draw_circle(center, hood_r, _cloak.darkened(0.18))
	draw_arc(center, hood_r, 0.0, TAU, 16, INK, 1.4, true)
	var face_c := center + face * 2.2
	if _kind == "lurker":
		draw_circle(face_c + side * 2.0, 1.3, FACE_CREAM)
		draw_circle(face_c - side * 2.0, 1.3, FACE_CREAM)
		return
	var face_r := 3.8
	if _kind == "bandit":
		face_r = 2.3
	draw_circle(face_c, face_r, FACE_CREAM)
	draw_circle(face_c + face * 1.5, 1.0, INK)


func _draw_lantern(origin: Vector2, face: Vector2, side: Vector2) -> void:
	var at := origin + Vector2(0.0, -6.0) + face * LANTERN_REACH + side * LANTERN_SIDE
	var radius := 3.4
	if _kind == "warden":
		at = origin + Vector2(0.0, -32.0) + face * 3.0
		radius = 2.6
	elif _kind == "lurker":
		at = origin + Vector2(0.0, 2.0) + face * 12.0
		radius = 2.2
	elif _kind == "npc":
		radius = 2.4
	var halo := Color(LANTERN.r, LANTERN.g, LANTERN.b, 0.22)
	draw_circle(at, radius * 2.4, halo)
	draw_circle(at, radius, LANTERN)
	draw_circle(at, radius * 0.45, Color(1.0, 0.96, 0.82, 1.0))
	draw_line(at + Vector2(0.0, -radius), at + Vector2(0.0, -radius - 3.5), INK, 1.2, true)


func _stroke(pts: PackedVector2Array, color: Color, width: float) -> void:
	if pts.size() < 2:
		return
	var closed := pts.duplicate()
	closed.append(pts[0])
	draw_polyline(closed, color, width, true)
