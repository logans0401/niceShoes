extends Node2D
## Data-driven region map: one scene, configured by WorldCatalog map id.

const _EnemyScene := preload("res://maps/combat_test_enemy.tscn")
const _WorldFigureScr := preload("res://scripts/world_figure.gd")

const PORTAL_HALF_SIZE := Vector2(28.0, 28.0)
const NPC_LABEL_Y := -36.0

signal portal_body_entered(
	portal_id: StringName, to_map: StringName, arrival_portal: StringName, body: Node
)

var _map_id: StringName = &""
var _portal_nodes: Dictionary = {}


func configure(map_id: StringName) -> void:
	_map_id = map_id
	_portal_nodes.clear()
	_clear_runtime_hosts()
	_apply_floor()
	_ensure_navigation_region()
	_spawn_portals()
	_spawn_npcs()
	_spawn_enemies()


func get_map_id() -> StringName:
	return _map_id


func get_actors_root() -> Node2D:
	return $Actors as Node2D


func get_portal_position(portal_id: StringName) -> Vector2:
	if _portal_nodes.has(portal_id):
		var node: Node2D = _portal_nodes[portal_id] as Node2D
		if node != null and is_instance_valid(node):
			return node.global_position
	return WorldCatalog.portal_position(_map_id, portal_id)


func _clear_runtime_hosts() -> void:
	for host_name in [&"Portals", &"Npcs", &"Enemies", &"NavigationRegion2D"]:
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
		var marker := Polygon2D.new()
		marker.polygon = PackedVector2Array(
			[
				Vector2(-18, -10),
				Vector2(18, -10),
				Vector2(18, 10),
				Vector2(-18, 10),
			]
		)
		marker.color = Color(0.35, 0.55, 0.75, 0.55)
		area.add_child(marker)
		var label := Label.new()
		label.text = str(p.get("label", String(portal_id)))
		label.position = Vector2(-40.0, -34.0)
		label.add_theme_font_size_override("font_size", 11)
		area.add_child(label)
		area.body_entered.connect(_on_portal_body_entered.bind(portal_id, to_map, arrival))
		host.add_child(area)
		_portal_nodes[portal_id] = area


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
		var enemy: Node = _EnemyScene.instantiate()
		enemy.position = e.get("position", Vector2.ZERO) as Vector2
		enemy.name = str(e.get("name", "enemy"))
		if enemy.has_method("apply_role"):
			enemy.call("apply_role", str(e.get("role", "")))
		host.add_child(enemy)
