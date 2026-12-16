class_name QuestSystem
extends Node

enum QuestState { INACTIVE, ACTIVE, COMPLETED, FAILED }

signal quest_state_changed(quest_id: StringName, new_state: int)

## Region journal catalog (id -> title, base description, giver, rewards, objectives).
const QUEST_CATALOG: Dictionary = {
	&"secure_the_gate":
	{
		"title": "Secure the Gate",
		"description": "Clear bandits from the Kingsroad and report back to Reeve Mara.",
		"giver": &"mara",
		"bandits_required": 4,
		"rewards": {"xp": 48, "items": [{"item_id": &"scrap", "quantity": 6}]},
	},
	&"deliver_supplies":
	{
		"title": "Deliver Supplies",
		"description": "Carry Bram's supplies to Sister Halden in Ashford.",
		"giver": &"bram",
		"delivery_npc": &"halden",
		"delivery_item_id": &"bram_supplies",
		"delivery_quantity": 1,
		"rewards": {"xp": 36, "items": [{"item_id": &"leather_cap", "quantity": 1}]},
	},
	&"map_the_causeway":
	{
		"title": "Map the Causeway",
		"description": "Survey the Sunken Causeway, then return to Cartographer Venn in Ashford.",
		"giver": &"venn",
		"from_map": &"sunken_causeway",
		"to_map": &"ashford",
		"rewards": {"xp": 40, "items": [{"item_id": &"scrap", "quantity": 8}]},
	},
	&"iron_warrant":
	{
		"title": "Iron Warrant",
		"description": "Slay the delve warden and return to Reeve Mara.",
		"giver": &"mara",
		"requires_completed": &"secure_the_gate",
		"rewards": {"xp": 70, "items": [{"item_id": &"iron_sword", "quantity": 1}]},
	},
}

## quest_id -> state
var _states: Dictionary = {}
## quest_id -> runtime payload (kill counts, flags, etc.)
var _runtime: Dictionary = {}


func get_state(quest_id: StringName) -> int:
	return int(_states.get(quest_id, QuestState.INACTIVE))


func get_quest_title(quest_id: StringName) -> String:
	var e: Variant = QUEST_CATALOG.get(quest_id)
	if e == null:
		return String(quest_id)
	return String((e as Dictionary).get("title", quest_id))


func get_quest_description(quest_id: StringName) -> String:
	var e: Variant = QUEST_CATALOG.get(quest_id)
	if e == null:
		return "No description available."
	var base: String = String((e as Dictionary).get("description", ""))
	if get_state(quest_id) != QuestState.ACTIVE:
		return base
	var progress: String = _format_progress(quest_id)
	if progress.is_empty():
		return base
	return "%s\n%s" % [base, progress]


func get_journal_rows_ordered() -> Array:
	var active: Array = []
	var done: Array = []
	var failed: Array = []
	for qid in QUEST_CATALOG.keys():
		var st: int = get_state(qid)
		if st == QuestState.INACTIVE:
			continue
		var title: String = get_quest_title(qid)
		var row: Dictionary = {"id": qid, "state": st, "title": title}
		match st:
			QuestState.ACTIVE:
				active.append(row)
			QuestState.COMPLETED:
				done.append(row)
			QuestState.FAILED:
				failed.append(row)
			_:
				pass
	var out: Array = []
	out.append_array(active)
	out.append_array(done)
	out.append_array(failed)
	return out


func activate(quest_id: StringName) -> void:
	if not QUEST_CATALOG.has(quest_id):
		return
	_states[quest_id] = QuestState.ACTIVE
	_runtime[quest_id] = _default_runtime(quest_id)
	quest_state_changed.emit(quest_id, QuestState.ACTIVE)


func complete(quest_id: StringName) -> void:
	_states[quest_id] = QuestState.COMPLETED
	_runtime.erase(quest_id)
	quest_state_changed.emit(quest_id, QuestState.COMPLETED)


func fail(quest_id: StringName) -> void:
	_states[quest_id] = QuestState.FAILED
	_runtime.erase(quest_id)
	quest_state_changed.emit(quest_id, QuestState.FAILED)


func abandon(quest_id: StringName) -> void:
	if get_state(quest_id) != QuestState.ACTIVE:
		return
	_states[quest_id] = QuestState.INACTIVE
	_runtime.erase(quest_id)
	quest_state_changed.emit(quest_id, QuestState.INACTIVE)


## Clears journal state without activating any quests (quests stay inactive).
func seed_demo_journal() -> void:
	_states.clear()
	_runtime.clear()


func is_offerable(quest_id: StringName) -> bool:
	if not QUEST_CATALOG.has(quest_id):
		return false
	if get_state(quest_id) != QuestState.INACTIVE:
		return false
	var entry: Dictionary = QUEST_CATALOG[quest_id] as Dictionary
	var req: Variant = entry.get("requires_completed", &"")
	if req != null and StringName(req) != &"":
		if get_state(StringName(req)) != QuestState.COMPLETED:
			return false
	return true


func can_turn_in(quest_id: StringName) -> bool:
	if get_state(quest_id) != QuestState.ACTIVE:
		return false
	return _is_objective_ready(quest_id)


func mark_delivery_handed_in(quest_id: StringName) -> void:
	if get_state(quest_id) != QuestState.ACTIVE:
		return
	if _delivery_payload(quest_id).is_empty():
		return
	_set_flag(quest_id, "delivered", true)


func get_rewards(quest_id: StringName) -> Dictionary:
	var e: Variant = QUEST_CATALOG.get(quest_id)
	if e == null:
		return {"xp": 0, "items": []}
	var rewards: Variant = (e as Dictionary).get("rewards", {})
	if typeof(rewards) != TYPE_DICTIONARY:
		return {"xp": 0, "items": []}
	var src: Dictionary = rewards as Dictionary
	var items_out: Array = []
	var raw_items: Variant = src.get("items", [])
	if typeof(raw_items) == TYPE_ARRAY:
		for it in raw_items as Array:
			if typeof(it) != TYPE_DICTIONARY:
				continue
			var d: Dictionary = it as Dictionary
			(
				items_out
				. append(
					{
						"item_id": StringName(str(d.get("item_id", ""))),
						"quantity": int(d.get("quantity", 1)),
					}
				)
			)
	return {"xp": int(src.get("xp", 0)), "items": items_out}


## Awards rewards then marks the quest completed. Empty dict if not ready.
func turn_in(quest_id: StringName) -> Dictionary:
	if not can_turn_in(quest_id):
		return {}
	var rewards: Dictionary = get_rewards(quest_id)
	complete(quest_id)
	return rewards


## Combat hook: count bandit/warden kills toward active objectives.
func notify_enemy_killed(role: String) -> void:
	var role_key: String = role.strip_edges().to_lower()
	if role_key == "bandit":
		_bump_kill(&"secure_the_gate", "bandits_killed")
	elif role_key == "warden":
		_set_flag(&"iron_warrant", "warden_killed", true)


## Travel hook: causeway survey completes when entering Ashford from the causeway.
func notify_travel(from_map: StringName, to_map: StringName) -> void:
	if get_state(&"map_the_causeway") != QuestState.ACTIVE:
		return
	var entry: Dictionary = QUEST_CATALOG[&"map_the_causeway"] as Dictionary
	if (
		from_map == StringName(entry.get("from_map", &""))
		and to_map == StringName(entry.get("to_map", &""))
	):
		_set_flag(&"map_the_causeway", "mapped", true)


## NPC dialogue + offer / delivery / turn-in readiness. Shell applies rewards separately via turn_in.
func talk_npc(npc_id: StringName) -> Dictionary:
	var lines: PackedStringArray = PackedStringArray()
	var activated: StringName = &""
	var ready_turn_in: StringName = &""
	var opened_merchant: bool = false
	var grant_items: Array = []
	var consume_item: Dictionary = {}

	match npc_id:
		&"mara":
			var mara_result: Dictionary = _talk_mara()
			lines = mara_result.get("lines", PackedStringArray()) as PackedStringArray
			activated = StringName(mara_result.get("activated", &""))
			ready_turn_in = StringName(mara_result.get("ready_turn_in", &""))
		&"bram":
			var bram_result: Dictionary = _talk_bram()
			lines = bram_result.get("lines", PackedStringArray()) as PackedStringArray
			activated = StringName(bram_result.get("activated", &""))
			ready_turn_in = StringName(bram_result.get("ready_turn_in", &""))
			opened_merchant = bool(bram_result.get("opened_merchant", false))
			grant_items = bram_result.get("grant_items", []) as Array
		&"halden":
			var halden_result: Dictionary = _talk_halden()
			lines = halden_result.get("lines", PackedStringArray()) as PackedStringArray
			ready_turn_in = StringName(halden_result.get("ready_turn_in", &""))
			consume_item = halden_result.get("consume_item", {}) as Dictionary
		&"venn":
			var venn_result: Dictionary = _talk_venn()
			lines = venn_result.get("lines", PackedStringArray()) as PackedStringArray
			activated = StringName(venn_result.get("activated", &""))
			ready_turn_in = StringName(venn_result.get("ready_turn_in", &""))
		_:
			lines.append("They have nothing to say right now.")

	return {
		"lines": lines,
		"activated": activated,
		"ready_turn_in": ready_turn_in,
		"opened_merchant": opened_merchant,
		"grant_items": grant_items,
		"consume_item": consume_item,
	}


func _talk_mara() -> Dictionary:
	var lines: PackedStringArray = PackedStringArray()
	var activated: StringName = &""
	var ready_turn_in: StringName = &""

	if can_turn_in(&"iron_warrant"):
		lines.append("The warrant is satisfied. Speak the word and claim your due.")
		ready_turn_in = &"iron_warrant"
		return {"lines": lines, "activated": activated, "ready_turn_in": ready_turn_in}

	if can_turn_in(&"secure_the_gate"):
		lines.append("The road is quieter. Good work — I'll mark the gate secured.")
		ready_turn_in = &"secure_the_gate"
		return {"lines": lines, "activated": activated, "ready_turn_in": ready_turn_in}

	if get_state(&"iron_warrant") == QuestState.ACTIVE:
		var rt: Dictionary = _runtime.get(&"iron_warrant", {}) as Dictionary
		if bool(rt.get("warden_killed", false)):
			lines.append("Return when you're ready to settle the warrant.")
		else:
			lines.append("Find the delve warden. Bring proof in steel.")
		return {"lines": lines, "activated": activated, "ready_turn_in": ready_turn_in}

	if get_state(&"secure_the_gate") == QuestState.ACTIVE:
		var gate_rt: Dictionary = _runtime.get(&"secure_the_gate", {}) as Dictionary
		var killed: int = int(gate_rt.get("bandits_killed", 0))
		var need: int = int(
			(QUEST_CATALOG[&"secure_the_gate"] as Dictionary).get("bandits_required", 4)
		)
		lines.append("Bandits still haunt the Kingsroad. %d of %d down." % [killed, need])
		return {"lines": lines, "activated": activated, "ready_turn_in": ready_turn_in}

	if is_offerable(&"iron_warrant"):
		activate(&"iron_warrant")
		activated = &"iron_warrant"
		(
			lines
			. append(
				"The gate holds, but the delve still answers to a warden. Take the iron warrant — end them."
			)
		)
		return {"lines": lines, "activated": activated, "ready_turn_in": ready_turn_in}

	if is_offerable(&"secure_the_gate"):
		activate(&"secure_the_gate")
		activated = &"secure_the_gate"
		lines.append("Bandits choke the Kingsroad. Cut down four of them, then return to me.")
		return {"lines": lines, "activated": activated, "ready_turn_in": ready_turn_in}

	if get_state(&"iron_warrant") == QuestState.COMPLETED:
		lines.append("Millhaven owes you a quiet road. Keep your steel sharp.")
	elif get_state(&"secure_the_gate") == QuestState.COMPLETED:
		lines.append("The gate stands. Come back when you're ready for harder work.")
	else:
		lines.append("Reeve Mara keeps her eyes on the south road.")
	return {"lines": lines, "activated": activated, "ready_turn_in": ready_turn_in}


func _talk_bram() -> Dictionary:
	var lines: PackedStringArray = PackedStringArray()
	var activated: StringName = &""
	var ready_turn_in: StringName = &""
	var opened_merchant: bool = true

	if get_state(&"deliver_supplies") == QuestState.ACTIVE:
		var rt: Dictionary = _runtime.get(&"deliver_supplies", {}) as Dictionary
		if bool(rt.get("delivered", false)):
			lines.append("Halden has the crates? Good — take what you need from my stock.")
		else:
			lines.append("Those crates are for Sister Halden in Ashford. Don't dawdle.")
		return {
			"lines": lines,
			"activated": activated,
			"ready_turn_in": ready_turn_in,
			"opened_merchant": opened_merchant,
			"grant_items": _delivery_grant_items(&"deliver_supplies"),
		}

	if is_offerable(&"deliver_supplies"):
		activate(&"deliver_supplies")
		activated = &"deliver_supplies"
		lines.append(
			"Ashford's running thin. Take these supplies to Sister Halden, then browse if you like."
		)
		return {
			"lines": lines,
			"activated": activated,
			"ready_turn_in": ready_turn_in,
			"opened_merchant": opened_merchant,
			"grant_items": _delivery_grant_items(&"deliver_supplies"),
		}

	if get_state(&"deliver_supplies") == QuestState.COMPLETED:
		lines.append("Trade's steadier with Halden stocked. What do you need?")
	else:
		lines.append("Bram's cart is open. Coin talks.")
	return {
		"lines": lines,
		"activated": activated,
		"ready_turn_in": ready_turn_in,
		"opened_merchant": opened_merchant,
	}


func _talk_halden() -> Dictionary:
	var lines: PackedStringArray = PackedStringArray()
	var ready_turn_in: StringName = &""

	if get_state(&"deliver_supplies") == QuestState.ACTIVE:
		var rt: Dictionary = _runtime.get(&"deliver_supplies", {}) as Dictionary
		var delivered := bool(rt.get("delivered", false))
		if delivered:
			lines.append("The supplies are logged. Claim your reward when ready.")
			if can_turn_in(&"deliver_supplies"):
				ready_turn_in = &"deliver_supplies"
		else:
			lines.append("Set Bram's supplies down and I'll take them.")
		return {
			"lines": lines,
			"ready_turn_in": ready_turn_in,
			"consume_item": {} if delivered else _delivery_payload(&"deliver_supplies"),
		}

	if get_state(&"deliver_supplies") == QuestState.COMPLETED:
		lines.append("Ashford remembers kindness. Rest if you need it.")
	else:
		lines.append("Sister Halden tends the chapel. Travel safe.")
	return {"lines": lines, "ready_turn_in": ready_turn_in}


func _talk_venn() -> Dictionary:
	var lines: PackedStringArray = PackedStringArray()
	var activated: StringName = &""
	var ready_turn_in: StringName = &""

	if can_turn_in(&"map_the_causeway"):
		lines.append("Your route marks match the flood line. I'll update the charts.")
		ready_turn_in = &"map_the_causeway"
		return {"lines": lines, "activated": activated, "ready_turn_in": ready_turn_in}

	if get_state(&"map_the_causeway") == QuestState.ACTIVE:
		var rt: Dictionary = _runtime.get(&"map_the_causeway", {}) as Dictionary
		if bool(rt.get("mapped", false)):
			lines.append("You walked the causeway — tell me when you're ready to close the ledger.")
		else:
			lines.append("Enter Ashford from the Sunken Causeway so I can trust the survey.")
		return {"lines": lines, "activated": activated, "ready_turn_in": ready_turn_in}

	if is_offerable(&"map_the_causeway"):
		activate(&"map_the_causeway")
		activated = &"map_the_causeway"
		(
			lines
			. append(
				"Wagons need a safe line through the flood. Walk the Sunken Causeway into Ashford, then report."
			)
		)
		return {"lines": lines, "activated": activated, "ready_turn_in": ready_turn_in}

	if get_state(&"map_the_causeway") == QuestState.COMPLETED:
		lines.append("The causeway chart is current. Safe roads make good maps.")
	else:
		lines.append("Cartographer Venn studies every ford and washout.")
	return {"lines": lines, "activated": activated, "ready_turn_in": ready_turn_in}


func _delivery_payload(quest_id: StringName) -> Dictionary:
	var entry: Variant = QUEST_CATALOG.get(quest_id)
	if typeof(entry) != TYPE_DICTIONARY:
		return {}
	var src: Dictionary = entry as Dictionary
	var item_id := StringName(str(src.get("delivery_item_id", "")))
	if item_id == &"":
		return {}
	return {
		"quest_id": quest_id,
		"item_id": item_id,
		"quantity": maxi(1, int(src.get("delivery_quantity", 1))),
	}


func _delivery_grant_items(quest_id: StringName) -> Array:
	if get_state(quest_id) == QuestState.COMPLETED:
		return []
	var rt: Dictionary = _runtime.get(quest_id, {}) as Dictionary
	if bool(rt.get("delivered", false)):
		return []
	var payload: Dictionary = _delivery_payload(quest_id)
	if payload.is_empty():
		return []
	return [payload]


func _default_runtime(quest_id: StringName) -> Dictionary:
	match quest_id:
		&"secure_the_gate":
			return {"bandits_killed": 0}
		&"deliver_supplies":
			return {"delivered": false}
		&"map_the_causeway":
			return {"mapped": false}
		&"iron_warrant":
			return {"warden_killed": false}
		_:
			return {"objective_index": 0}


func _is_objective_ready(quest_id: StringName) -> bool:
	var rt: Dictionary = _runtime.get(quest_id, {}) as Dictionary
	match quest_id:
		&"secure_the_gate":
			var need: int = int((QUEST_CATALOG[quest_id] as Dictionary).get("bandits_required", 4))
			return int(rt.get("bandits_killed", 0)) >= need
		&"deliver_supplies":
			return bool(rt.get("delivered", false))
		&"map_the_causeway":
			return bool(rt.get("mapped", false))
		&"iron_warrant":
			return bool(rt.get("warden_killed", false))
		_:
			return false


func _format_progress(quest_id: StringName) -> String:
	var rt: Dictionary = _runtime.get(quest_id, {}) as Dictionary
	match quest_id:
		&"secure_the_gate":
			var need: int = int((QUEST_CATALOG[quest_id] as Dictionary).get("bandits_required", 4))
			var have: int = mini(int(rt.get("bandits_killed", 0)), need)
			return "Bandits %d/%d" % [have, need]
		&"deliver_supplies":
			if bool(rt.get("delivered", false)):
				return "Bram's Supplies 1/1 — ready to turn in."
			return "Bram's Supplies 0/1"
		&"map_the_causeway":
			if bool(rt.get("mapped", false)):
				return "Causeway surveyed 1/1 — report to Venn."
			return "Causeway surveyed 0/1"
		&"iron_warrant":
			if bool(rt.get("warden_killed", false)):
				return "Warden 1/1 — return to Mara."
			return "Warden 0/1"
		_:
			return ""


func _bump_kill(quest_id: StringName, key: String) -> void:
	if get_state(quest_id) != QuestState.ACTIVE:
		return
	var rt: Dictionary = _runtime.get(quest_id, {}) as Dictionary
	rt[key] = int(rt.get(key, 0)) + 1
	_runtime[quest_id] = rt
	quest_state_changed.emit(quest_id, QuestState.ACTIVE)


func _set_flag(quest_id: StringName, key: String, value: bool) -> void:
	if get_state(quest_id) != QuestState.ACTIVE:
		return
	var rt: Dictionary = _runtime.get(quest_id, {}) as Dictionary
	if bool(rt.get(key, false)) == value:
		return
	rt[key] = value
	_runtime[quest_id] = rt
	quest_state_changed.emit(quest_id, QuestState.ACTIVE)
