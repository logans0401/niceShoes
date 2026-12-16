extends RefCounted
class_name WorldCatalog
## Data-driven Millhaven region: maps, portals, NPCs, and enemy spawns.

const WORLD_MAP_SCENE := "res://maps/world_map.tscn"
const START_MAP_ID := &"millhaven"

const MAP_IDS: Array[StringName] = [
	&"millhaven",
	&"kingsroad",
	&"ashford",
	&"sunken_causeway",
	&"iron_delve",
]


static func map_display_name(map_id: StringName) -> String:
	match map_id:
		&"millhaven":
			return "Millhaven"
		&"kingsroad":
			return "Kingsroad"
		&"ashford":
			return "Ashford"
		&"sunken_causeway":
			return "Sunken Causeway"
		&"iron_delve":
			return "Iron Delve"
		_:
			return String(map_id)


static func map_size_tiles(map_id: StringName) -> Vector2i:
	match map_id:
		&"kingsroad":
			return Vector2i(GameConstants.MAP_MAIN_TILES_X, GameConstants.MAP_MAIN_TILES_Y)
		&"iron_delve", &"sunken_causeway":
			return Vector2i(GameConstants.MAP_SMALL_TILES_X, GameConstants.MAP_SMALL_TILES_Y)
		_:
			return Vector2i(GameConstants.MAP_SMALL_TILES_X, GameConstants.MAP_SMALL_TILES_Y)


static func map_floor_color(map_id: StringName) -> Color:
	match map_id:
		&"millhaven":
			return Color(0.22, 0.28, 0.24, 1.0)
		&"kingsroad":
			return Color(0.28, 0.24, 0.18, 1.0)
		&"ashford":
			return Color(0.24, 0.26, 0.32, 1.0)
		&"sunken_causeway":
			return Color(0.12, 0.28, 0.30, 1.0)
		&"iron_delve":
			return Color(0.16, 0.15, 0.18, 1.0)
		_:
			return Color(0.18, 0.22, 0.3, 1.0)


static func half_size_px(map_id: StringName) -> Vector2:
	var tiles: Vector2i = map_size_tiles(map_id)
	return Vector2(
		float(tiles.x * GameConstants.TILE_SIZE_PX) * 0.5,
		float(tiles.y * GameConstants.TILE_SIZE_PX) * 0.5,
	)


static func get_map_def(map_id: StringName) -> Dictionary:
	var h: Vector2 = half_size_px(map_id)
	match map_id:
		&"millhaven":
			return {
				"id": map_id,
				"npcs":
				[
					{
						"npc_id": &"mara",
						"display_name": "Reeve Mara",
						"kind": "npc",
						"position": Vector2(-h.x * 0.25, -h.y * 0.35),
					},
					{
						"npc_id": &"bram",
						"display_name": "Bram",
						"kind": "merchant",
						"merchant_id": &"default_merchant",
						"position": Vector2(h.x * 0.28, -h.y * 0.1),
					},
				],
				"enemies":
				[
					{
						"role": "bandit",
						"name": "millhaven_bandit_1",
						## South road approach — fightable without leaving starter town.
						"position": Vector2(h.x * 0.1, h.y * 0.45),
					},
				],
				"portals":
				[
					{
						"portal_id": &"south_gate",
						"label": "South Gate",
						"position": Vector2(0.0, h.y * 0.78),
						"to_map": &"kingsroad",
						"arrival_portal": &"north_gate",
					},
				],
			}
		&"kingsroad":
			return {
				"id": map_id,
				"npcs": [],
				"enemies":
				[
					{
						"role": "bandit",
						"name": "bandit_1",
						"position": Vector2(-h.x * 0.35, -h.y * 0.1)
					},
					{
						"role": "bandit",
						"name": "bandit_2",
						"position": Vector2(h.x * 0.3, -h.y * 0.2)
					},
					{
						"role": "bandit",
						"name": "bandit_3",
						"position": Vector2(-h.x * 0.15, h.y * 0.15)
					},
					{
						"role": "bandit",
						"name": "bandit_4",
						"position": Vector2(h.x * 0.2, h.y * 0.25)
					},
				],
				"portals":
				[
					{
						"portal_id": &"north_gate",
						"label": "North to Millhaven",
						"position": Vector2(0.0, -h.y * 0.82),
						"to_map": &"millhaven",
						"arrival_portal": &"south_gate",
					},
					{
						"portal_id": &"south_gate",
						"label": "South to Ashford",
						"position": Vector2(0.0, h.y * 0.82),
						"to_map": &"ashford",
						"arrival_portal": &"north_gate",
					},
					{
						"portal_id": &"old_well",
						"label": "Old Well",
						"position": Vector2(h.x * 0.55, h.y * 0.05),
						"to_map": &"sunken_causeway",
						"arrival_portal": &"well_mouth",
					},
					{
						"portal_id": &"delve_mouth",
						"label": "Delve Mouth",
						"position": Vector2(-h.x * 0.55, h.y * 0.35),
						"to_map": &"iron_delve",
						"arrival_portal": &"road_return",
					},
				],
			}
		&"ashford":
			return {
				"id": map_id,
				"npcs":
				[
					{
						"npc_id": &"halden",
						"display_name": "Sister Halden",
						"kind": "npc",
						"position": Vector2(-h.x * 0.3, -h.y * 0.2),
					},
					{
						"npc_id": &"venn",
						"display_name": "Cartographer Venn",
						"kind": "npc",
						"position": Vector2(h.x * 0.32, -h.y * 0.15),
					},
				],
				"enemies": [],
				"portals":
				[
					{
						"portal_id": &"north_gate",
						"label": "North Gate",
						"position": Vector2(0.0, -h.y * 0.78),
						"to_map": &"kingsroad",
						"arrival_portal": &"south_gate",
					},
					{
						"portal_id": &"chapel_cellar",
						"label": "Chapel Cellar",
						"position": Vector2(-h.x * 0.45, h.y * 0.35),
						"to_map": &"iron_delve",
						"arrival_portal": &"ashford_return",
					},
				],
			}
		&"sunken_causeway":
			return {
				"id": map_id,
				"npcs": [],
				"enemies":
				[
					{"role": "lurker", "name": "lurker_1", "position": Vector2(-h.x * 0.25, 0.0)},
					{
						"role": "lurker",
						"name": "lurker_2",
						"position": Vector2(h.x * 0.2, -h.y * 0.15)
					},
					{"role": "lurker", "name": "lurker_3", "position": Vector2(0.0, h.y * 0.2)},
				],
				"portals":
				[
					{
						"portal_id": &"well_mouth",
						"label": "Well Shaft",
						"position": Vector2(0.0, -h.y * 0.75),
						"to_map": &"kingsroad",
						"arrival_portal": &"old_well",
					},
					{
						"portal_id": &"causeway_exit",
						"label": "Causeway Exit",
						"position": Vector2(0.0, h.y * 0.75),
						"to_map": &"ashford",
						"arrival_portal": &"north_gate",
					},
				],
			}
		&"iron_delve":
			return {
				"id": map_id,
				"npcs": [],
				"enemies":
				[
					{
						"role": "bandit",
						"name": "delve_grunt_1",
						"position": Vector2(-h.x * 0.3, -h.y * 0.1)
					},
					{
						"role": "bandit",
						"name": "delve_grunt_2",
						"position": Vector2(h.x * 0.25, 0.05 * h.y)
					},
					{
						"role": "bandit",
						"name": "delve_grunt_3",
						"position": Vector2(-h.x * 0.1, h.y * 0.25)
					},
					{
						"role": "warden",
						"name": "delve_warden",
						"position": Vector2(0.0, h.y * 0.45)
					},
				],
				"portals":
				[
					{
						"portal_id": &"road_return",
						"label": "Return to Kingsroad",
						"position": Vector2(0.0, -h.y * 0.78),
						"to_map": &"kingsroad",
						"arrival_portal": &"delve_mouth",
					},
					{
						"portal_id": &"ashford_return",
						"label": "Return to Ashford",
						"position": Vector2(h.x * 0.55, -h.y * 0.2),
						"to_map": &"ashford",
						"arrival_portal": &"chapel_cellar",
					},
				],
			}
		_:
			return {"id": map_id, "npcs": [], "enemies": [], "portals": []}


static func portal_position(map_id: StringName, portal_id: StringName) -> Vector2:
	var def: Dictionary = get_map_def(map_id)
	for p in def.get("portals", []) as Array:
		var d: Dictionary = p as Dictionary
		if d.get("portal_id", &"") == portal_id:
			return d.get("position", Vector2.ZERO) as Vector2
	return Vector2.ZERO


## Default login / first-spawn point for a map (map center for Millhaven region).
static func default_spawn_position(_map_id: StringName = START_MAP_ID) -> Vector2:
	return Vector2.ZERO


static func list_outgoing_portals(map_id: StringName) -> Array:
	var def: Dictionary = get_map_def(map_id)
	return def.get("portals", []) as Array


## BFS next hop: portal entry on `from_map` that leads toward `goal_map`.
static func next_portal_toward(from_map: StringName, goal_map: StringName) -> Dictionary:
	if from_map == goal_map:
		return {}
	var queue: Array = [from_map]
	var came_from: Dictionary = {}
	var via_portal: Dictionary = {}
	var seen: Dictionary = {from_map: true}
	while not queue.is_empty():
		var cur: StringName = queue.pop_front() as StringName
		if cur == goal_map:
			break
		for p in list_outgoing_portals(cur):
			var d: Dictionary = p as Dictionary
			var nxt: StringName = d.get("to_map", &"") as StringName
			if nxt == &"" or seen.has(nxt):
				continue
			seen[nxt] = true
			came_from[nxt] = cur
			via_portal[nxt] = d
			queue.append(nxt)
	if not came_from.has(goal_map):
		return {}
	var step: StringName = goal_map
	while came_from.has(step) and came_from[step] != from_map:
		step = came_from[step] as StringName
	if not via_portal.has(step):
		## Direct neighbor case: first hop key is the neighbor map id.
		if via_portal.has(goal_map) and came_from.get(goal_map) == from_map:
			return via_portal[goal_map] as Dictionary
		return {}
	## Reconstruct first portal from from_map.
	var walk: StringName = goal_map
	var first_portal: Dictionary = {}
	while came_from.has(walk):
		var prev: StringName = came_from[walk] as StringName
		if prev == from_map:
			first_portal = via_portal[walk] as Dictionary
			break
		walk = prev
	return first_portal
