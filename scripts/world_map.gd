extends Node2D
## Data-driven region map: one scene, configured by WorldCatalog map id.

const _EnemyScene := preload("res://maps/combat_test_enemy.tscn")
const _WorldFigureScr := preload("res://scripts/world_figure.gd")

## Portal Area2D half-extents (full hitbox = 2×). Large enough for party CharacterBody2D.
const PORTAL_HALF_SIZE := Vector2(52.0, 52.0)
const NPC_LABEL_Y := -36.0

## Lantern-ink scenery palette (matches WorldFigure language).
const INK := Color(0.10, 0.07, 0.05, 1.0)
const ROAD_FILL := Color(0.40, 0.32, 0.22, 0.92)
const ROAD_EDGE := Color(0.22, 0.16, 0.10, 0.85)
const WATER_FILL := Color(0.16, 0.36, 0.40, 0.88)
const WATER_EDGE := Color(0.08, 0.18, 0.22, 0.95)
const BRIDGE_FILL := Color(0.42, 0.30, 0.18, 0.95)
const CANOPY := Color(0.20, 0.36, 0.24, 0.95)
const TRUNK := Color(0.28, 0.18, 0.12, 1.0)
const ROCK_FILL := Color(0.38, 0.36, 0.34, 0.95)
const PORTAL_FILL := Color(0.98, 0.76, 0.28, 0.42)
const PORTAL_CORE := Color(0.98, 0.86, 0.45, 0.72)

signal portal_body_entered(
	portal_id: StringName, to_map: StringName, arrival_portal: StringName, body: Node
)

var _map_id: StringName = &""
var _portal_nodes: Dictionary = {}
var _overview_camera: Camera2D = null


func configure(map_id: StringName) -> void:
	_map_id = map_id
	_portal_nodes.clear()
	_clear_runtime_hosts()
	_apply_floor()
	_ensure_navigation_region()
	_spawn_scenery()
	_spawn_portals()
	_spawn_npcs()
	_spawn_enemies()
	_ensure_overview_camera()


func get_map_id() -> StringName:
	return _map_id


func get_actors_root() -> Node2D:
	return $Actors as Node2D


## Holds the view on the login spawn until a controlled character's camera takes over.
func _ensure_overview_camera() -> void:
	var cam := get_node_or_null("OverviewCamera") as Camera2D
	if cam == null:
		cam = Camera2D.new()
		cam.name = "OverviewCamera"
		add_child(cam)
	_overview_camera = cam
	var map_id := _map_id if _map_id != &"" else WorldCatalog.START_MAP_ID
	cam.position = WorldCatalog.default_spawn_position(map_id)
	cam.position_smoothing_enabled = false
	cam.enabled = true
	_apply_overview_zoom()
	_make_overview_current()
	var vp := get_viewport()
	if vp != null and not vp.size_changed.is_connected(_on_overview_viewport_resized):
		vp.size_changed.connect(_on_overview_viewport_resized)
	call_deferred(&"_apply_overview_zoom")
	call_deferred(&"_make_overview_current")


func _make_overview_current() -> bool:
	if _overview_camera == null or not is_instance_valid(_overview_camera):
		return false
	## A character who just arrived already owns the view. Do not steal it back to the spawn.
	if _has_enabled_actor_camera():
		return false
	if not _overview_camera.enabled or not _overview_camera.is_inside_tree():
		return false
	_overview_camera.make_current()
	_overview_camera.reset_smoothing()
	_overview_camera.force_update_scroll()
	return true


func _has_enabled_actor_camera() -> bool:
	var actors := get_node_or_null("Actors") as Node2D
	if actors == null:
		return false
	for child in actors.get_children():
		var cam := child.get_node_or_null("Camera2D") as Camera2D
		if cam != null and cam.enabled:
			return true
	return false


func _on_overview_viewport_resized() -> void:
	_apply_overview_zoom()


func _apply_overview_zoom() -> void:
	if _overview_camera == null or not is_instance_valid(_overview_camera):
		return
	var vp := get_viewport()
	if vp == null:
		return
	var size := vp.get_visible_rect().size
	if size.x < 8.0 or size.y < 8.0:
		var sub := vp as SubViewport
		size = Vector2(sub.size) if sub != null else Vector2(960, 540)
	var z: float = GameConstants.default_camera_zoom_for_viewport(size)
	if z > 0.0:
		z = clampf(z, GameConstants.CAMERA_ZOOM_MIN, GameConstants.CAMERA_ZOOM_MAX)
		_overview_camera.zoom = Vector2(z, z)


func get_portal_position(portal_id: StringName) -> Vector2:
	if _portal_nodes.has(portal_id):
		var node: Node2D = _portal_nodes[portal_id] as Node2D
		if node != null and is_instance_valid(node):
			return node.global_position
	return WorldCatalog.portal_position(_map_id, portal_id)


func _clear_runtime_hosts() -> void:
	for host_name in [&"Portals", &"Npcs", &"Enemies", &"Scenery", &"NavigationRegion2D"]:
		var old: Node = get_node_or_null(NodePath(String(host_name)))
		if old != null:
			old.free()


func _half_size() -> Vector2:
	if _map_id == &"":
		return WorldCatalog.half_size_px(WorldCatalog.START_MAP_ID)
	return WorldCatalog.half_size_px(_map_id)


func _apply_floor() -> void:
	var floor_node: Polygon2D = get_node_or_null("Floor") as Polygon2D
	if floor_node == null:
		floor_node = Polygon2D.new()
		floor_node.name = "Floor"
		add_child(floor_node)
		move_child(floor_node, 0)
	var h: Vector2 = _half_size()
	floor_node.polygon = PackedVector2Array(
		[
			Vector2(-h.x, -h.y),
			Vector2(h.x, -h.y),
			Vector2(h.x, h.y),
			Vector2(-h.x, h.y),
		]
	)
	floor_node.color = WorldCatalog.map_floor_color(_map_id)


func _ensure_navigation_region() -> void:
	var region := NavigationRegion2D.new()
	region.name = "NavigationRegion2D"
	var poly := NavigationPolygon.new()
	var h: Vector2 = _half_size()
	var inset: float = float(GameConstants.TILE_SIZE_PX) * 0.5
	var outline := PackedVector2Array(
		[
			Vector2(-h.x + inset, -h.y + inset),
			Vector2(h.x - inset, -h.y + inset),
			Vector2(h.x - inset, h.y - inset),
			Vector2(-h.x + inset, h.y - inset),
		]
	)
	poly.add_outline(outline)
	poly.make_polygons_from_outlines()
	region.navigation_polygon = poly
	add_child(region)
	move_child(region, 0)


func _spawn_scenery() -> void:
	var scenery := SceneryCanvas.new()
	scenery.name = "Scenery"
	scenery.build_for_map(_map_id, _half_size())
	add_child(scenery)
	## Draw under Actors / portals / NPCs / enemies (decorative only — no collision).
	var actors: Node = get_node_or_null("Actors")
	if actors != null:
		move_child(scenery, actors.get_index())
	else:
		move_child(scenery, mini(2, get_child_count() - 1))


func _spawn_portals() -> void:
	var host := Node2D.new()
	host.name = "Portals"
	add_child(host)
	var def: Dictionary = WorldCatalog.get_map_def(_map_id)
	for raw in def.get("portals", []) as Array:
		var p: Dictionary = raw as Dictionary
		var portal_id: StringName = p.get("portal_id", &"") as StringName
		var to_map: StringName = p.get("to_map", &"") as StringName
		var arrival: StringName = p.get("arrival_portal", &"") as StringName
		var pos: Vector2 = p.get("position", Vector2.ZERO) as Vector2
		var area := Area2D.new()
		area.name = "Portal_%s" % String(portal_id)
		area.position = pos
		area.monitoring = true
		area.monitorable = false
		area.collision_layer = 0
		## Detect party CharacterBody2D (layer bit PHY_LAYER_CHARACTER) and enemies.
		area.collision_mask = GameConstants.PHY_LAYER_CHARACTER | GameConstants.PHY_LAYER_ENEMY
		area.add_to_group(&"world_portals")
		area.set_meta("portal_id", portal_id)
		area.set_meta("to_map", to_map)
		area.set_meta("arrival_portal", arrival)
		var shape := CollisionShape2D.new()
		var rect := RectangleShape2D.new()
		rect.size = PORTAL_HALF_SIZE * 2.0
		shape.shape = rect
		area.add_child(shape)
		_add_portal_marker(area)
		var label := Label.new()
		label.text = str(p.get("label", String(portal_id)))
		label.position = Vector2(-48.0, -44.0)
		label.add_theme_font_size_override("font_size", 11)
		area.add_child(label)
		area.body_entered.connect(_on_portal_body_entered.bind(portal_id, to_map, arrival))
		host.add_child(area)
		_portal_nodes[portal_id] = area


func _add_portal_marker(area: Area2D) -> void:
	## Lantern-ink gate plaque: warm fill + ink rim (procedural, no sprites).
	var glow := Polygon2D.new()
	glow.polygon = PackedVector2Array(
		[
			Vector2(-26, -16),
			Vector2(26, -16),
			Vector2(26, 16),
			Vector2(-26, 16),
		]
	)
	glow.color = PORTAL_FILL
	area.add_child(glow)
	var core := Polygon2D.new()
	core.polygon = PackedVector2Array(
		[
			Vector2(-14, -8),
			Vector2(14, -8),
			Vector2(14, 8),
			Vector2(-14, 8),
		]
	)
	core.color = PORTAL_CORE
	area.add_child(core)
	var ink := Polygon2D.new()
	ink.polygon = PackedVector2Array(
		[
			Vector2(-28, -18),
			Vector2(28, -18),
			Vector2(28, -14),
			Vector2(-28, -14),
		]
	)
	ink.color = INK
	area.add_child(ink)
	var ink_b := Polygon2D.new()
	ink_b.polygon = PackedVector2Array(
		[
			Vector2(-28, 14),
			Vector2(28, 14),
			Vector2(28, 18),
			Vector2(-28, 18),
		]
	)
	ink_b.color = INK
	area.add_child(ink_b)
	var post_l := Polygon2D.new()
	post_l.polygon = PackedVector2Array(
		[
			Vector2(-28, -18),
			Vector2(-24, -18),
			Vector2(-24, 18),
			Vector2(-28, 18),
		]
	)
	post_l.color = INK
	area.add_child(post_l)
	var post_r := Polygon2D.new()
	post_r.polygon = PackedVector2Array(
		[
			Vector2(24, -18),
			Vector2(28, -18),
			Vector2(28, 18),
			Vector2(24, 18),
		]
	)
	post_r.color = INK
	area.add_child(post_r)


func _on_portal_body_entered(
	body: Node, portal_id: StringName, to_map: StringName, arrival_portal: StringName
) -> void:
	portal_body_entered.emit(portal_id, to_map, arrival_portal, body)


func _spawn_npcs() -> void:
	var host := Node2D.new()
	host.name = "Npcs"
	add_child(host)
	var def: Dictionary = WorldCatalog.get_map_def(_map_id)
	for raw in def.get("npcs", []) as Array:
		var n: Dictionary = raw as Dictionary
		var npc_id: StringName = n.get("npc_id", &"") as StringName
		var display_name: String = str(n.get("display_name", String(npc_id)))
		var kind: String = str(n.get("kind", "npc"))
		var pos: Vector2 = n.get("position", Vector2.ZERO) as Vector2
		var node := Node2D.new()
		node.name = "Npc_%s" % String(npc_id)
		node.position = pos
		node.add_to_group(&"world_npcs")
		node.set_meta("npc_id", npc_id)
		node.set_meta("display_name", display_name)
		if kind == "merchant":
			var merchant_id: StringName = n.get("merchant_id", &"default_merchant") as StringName
			node.add_to_group(&"world_merchants")
			node.set_meta("merchant_id", merchant_id)
			node.set_meta("label", display_name)
		var figure: Node = _WorldFigureScr.new()
		figure.name = "Figure"
		if figure.has_method("set_kind"):
			figure.call("set_kind", kind)
		node.add_child(figure)
		var label := Label.new()
		label.text = display_name
		label.position = Vector2(-48.0, NPC_LABEL_Y)
		label.add_theme_font_size_override("font_size", 12)
		node.add_child(label)
		host.add_child(node)


func _spawn_enemies() -> void:
	var host := Node2D.new()
	host.name = "Enemies"
	add_child(host)
	var def: Dictionary = WorldCatalog.get_map_def(_map_id)
	for raw in def.get("enemies", []) as Array:
		var e: Dictionary = raw as Dictionary
		var role: String = str(e.get("role", ""))
		var enemy: Node = _EnemyScene.instantiate()
		enemy.position = e.get("position", Vector2.ZERO) as Vector2
		enemy.name = str(e.get("name", "enemy"))
		enemy.set_meta("quest_tag", role)
		if enemy.has_method("apply_role"):
			enemy.call("apply_role", role)
		host.add_child(enemy)


## Procedural lantern-ink scenery drawn under actors. Decorative only — no collision.
class SceneryCanvas:
	extends Node2D
	var _roads: Array[PackedVector2Array] = []
	var _waters: Array[PackedVector2Array] = []
	var _bridges: Array[PackedVector2Array] = []
	var _trees: Array[Dictionary] = []
	var _rocks: Array[PackedVector2Array] = []

	func build_for_map(map_id: StringName, h: Vector2) -> void:
		_roads.clear()
		_waters.clear()
		_bridges.clear()
		_trees.clear()
		_rocks.clear()
		match map_id:
			&"millhaven":
				_layout_millhaven(h)
			&"kingsroad":
				_layout_kingsroad(h)
			&"ashford":
				_layout_ashford(h)
			&"sunken_causeway":
				_layout_sunken(h)
			&"iron_delve":
				_layout_delve(h)
			_:
				_layout_sparse(h)
		queue_redraw()

	func _layout_millhaven(h: Vector2) -> void:
		## Clear N–S road axis toward South Gate.
		var road_w := 56.0
		_roads.append(_rect_poly(-road_w * 0.5, -h.y * 0.55, road_w, h.y * 1.35))
		## Small stream east of road with bridge on the south approach.
		(
			_waters
			. append(
				PackedVector2Array(
					[
						Vector2(h.x * 0.18, h.y * 0.12),
						Vector2(h.x * 0.72, h.y * 0.28),
						Vector2(h.x * 0.70, h.y * 0.42),
						Vector2(h.x * 0.14, h.y * 0.26),
					]
				)
			)
		)
		_bridges.append(_rect_poly(h.x * 0.22, h.y * 0.22, 72.0, 22.0))
		_add_tree(Vector2(-h.x * 0.55, -h.y * 0.4), 22.0)
		_add_tree(Vector2(-h.x * 0.42, h.y * 0.05), 18.0)
		_add_tree(Vector2(h.x * 0.48, -h.y * 0.45), 20.0)
		_add_tree(Vector2(h.x * 0.58, h.y * 0.55), 16.0)
		_add_tree(Vector2(-h.x * 0.62, h.y * 0.5), 19.0)
		_add_rock(Vector2(h.x * 0.35, -h.y * 0.25), 14.0)
		_add_rock(Vector2(-h.x * 0.3, h.y * 0.35), 12.0)
		_add_rock(Vector2(h.x * 0.15, -h.y * 0.55), 10.0)

	func _layout_kingsroad(h: Vector2) -> void:
		## Strong N–S road spine (full map).
		var road_w := 64.0
		_roads.append(_rect_poly(-road_w * 0.5, -h.y * 0.92, road_w, h.y * 1.84))
		## Stream crossing mid-map with bridge on the road.
		(
			_waters
			. append(
				PackedVector2Array(
					[
						Vector2(-h.x * 0.95, -28.0),
						Vector2(h.x * 0.95, 12.0),
						Vector2(h.x * 0.95, 48.0),
						Vector2(-h.x * 0.95, 8.0),
					]
				)
			)
		)
		_bridges.append(_rect_poly(-48.0, -6.0, 96.0, 28.0))
		_add_tree(Vector2(-h.x * 0.55, -h.y * 0.55), 24.0)
		_add_tree(Vector2(h.x * 0.5, -h.y * 0.4), 20.0)
		_add_tree(Vector2(-h.x * 0.62, h.y * 0.2), 22.0)
		_add_tree(Vector2(h.x * 0.58, h.y * 0.45), 18.0)
		_add_tree(Vector2(-h.x * 0.4, h.y * 0.6), 16.0)
		_add_tree(Vector2(h.x * 0.35, -h.y * 0.7), 19.0)
		_add_rock(Vector2(-h.x * 0.7, -h.y * 0.15), 16.0)
		_add_rock(Vector2(h.x * 0.65, h.y * 0.15), 14.0)
		_add_rock(Vector2(h.x * 0.25, h.y * 0.55), 12.0)
		_add_rock(Vector2(-h.x * 0.25, -h.y * 0.65), 11.0)

	func _layout_ashford(h: Vector2) -> void:
		_roads.append(_rect_poly(-28.0, -h.y * 0.9, 56.0, h.y * 0.95))
		_add_tree(Vector2(-h.x * 0.5, -h.y * 0.35), 18.0)
		_add_tree(Vector2(h.x * 0.45, h.y * 0.2), 16.0)
		_add_rock(Vector2(h.x * 0.2, -h.y * 0.4), 12.0)
		_add_rock(Vector2(-h.x * 0.35, h.y * 0.4), 14.0)

	func _layout_sunken(h: Vector2) -> void:
		(
			_waters
			. append(
				PackedVector2Array(
					[
						Vector2(-h.x * 0.7, -h.y * 0.2),
						Vector2(h.x * 0.7, -h.y * 0.35),
						Vector2(h.x * 0.65, h.y * 0.35),
						Vector2(-h.x * 0.65, h.y * 0.25),
					]
				)
			)
		)
		_bridges.append(_rect_poly(-40.0, -12.0, 80.0, 24.0))
		_add_rock(Vector2(-h.x * 0.4, -h.y * 0.5), 14.0)
		_add_rock(Vector2(h.x * 0.45, h.y * 0.4), 16.0)

	func _layout_delve(h: Vector2) -> void:
		_add_rock(Vector2(-h.x * 0.45, -h.y * 0.35), 18.0)
		_add_rock(Vector2(h.x * 0.4, -h.y * 0.2), 20.0)
		_add_rock(Vector2(-h.x * 0.2, h.y * 0.35), 16.0)
		_add_rock(Vector2(h.x * 0.3, h.y * 0.4), 14.0)
		_add_rock(Vector2(0.0, -h.y * 0.55), 12.0)

	func _layout_sparse(h: Vector2) -> void:
		_add_tree(Vector2(-h.x * 0.4, 0.0), 16.0)
		_add_rock(Vector2(h.x * 0.35, h.y * 0.2), 12.0)

	func _rect_poly(x: float, y: float, w: float, ht: float) -> PackedVector2Array:
		return PackedVector2Array(
			[Vector2(x, y), Vector2(x + w, y), Vector2(x + w, y + ht), Vector2(x, y + ht)]
		)

	func _add_tree(pos: Vector2, radius: float) -> void:
		var canopy := PackedVector2Array(
			[
				pos + Vector2(0.0, -radius * 1.1),
				pos + Vector2(radius * 0.85, -radius * 0.2),
				pos + Vector2(radius * 0.45, radius * 0.55),
				pos + Vector2(-radius * 0.45, radius * 0.55),
				pos + Vector2(-radius * 0.85, -radius * 0.2),
			]
		)
		var trunk := PackedVector2Array(
			[
				pos + Vector2(-4.0, radius * 0.35),
				pos + Vector2(4.0, radius * 0.35),
				pos + Vector2(5.0, radius * 0.95),
				pos + Vector2(-5.0, radius * 0.95),
			]
		)
		_trees.append({"canopy": canopy, "trunk": trunk})

	func _add_rock(pos: Vector2, radius: float) -> void:
		(
			_rocks
			. append(
				PackedVector2Array(
					[
						pos + Vector2(-radius, -radius * 0.35),
						pos + Vector2(radius * 0.35, -radius * 0.7),
						pos + Vector2(radius, -radius * 0.1),
						pos + Vector2(radius * 0.55, radius * 0.55),
						pos + Vector2(-radius * 0.4, radius * 0.45),
					]
				)
			)
		)

	func _draw() -> void:
		for road in _roads:
			draw_colored_polygon(road, ROAD_FILL)
			_stroke_poly(road, ROAD_EDGE, 2.0)
		for water in _waters:
			draw_colored_polygon(water, WATER_FILL)
			_stroke_poly(water, WATER_EDGE, 2.0)
		for bridge in _bridges:
			draw_colored_polygon(bridge, BRIDGE_FILL)
			_stroke_poly(bridge, INK, 2.0)
		for rock in _rocks:
			draw_colored_polygon(rock, ROCK_FILL)
			_stroke_poly(rock, INK, 1.5)
		for tree in _trees:
			var trunk: PackedVector2Array = tree["trunk"] as PackedVector2Array
			var canopy: PackedVector2Array = tree["canopy"] as PackedVector2Array
			draw_colored_polygon(trunk, TRUNK)
			_stroke_poly(trunk, INK, 1.5)
			draw_colored_polygon(canopy, CANOPY)
			_stroke_poly(canopy, INK, 1.5)

	func _stroke_poly(poly: PackedVector2Array, color: Color, width: float) -> void:
		var n: int = poly.size()
		if n < 2:
			return
		for i in range(n):
			draw_line(poly[i], poly[(i + 1) % n], color, width, true)
