extends "res://scripts/player_controller.gd"
## In-world body for a logged-in character; only one actor receives movement input at a time.
## Drawn by a child WorldFigure (procedural lantern ink).

signal meditation_resource_tick(character_id: StringName, kind: StringName, amount: float)

## While actual speed exceeds this, facing follows velocity instead of raw WASD.
## Keeps the last diagonal when A and S are released out of order.
const FACE_FROM_VELOCITY_SPEED_SQ := 400.0

var character_id: StringName = &""
var is_controlled: bool = false
var is_meditating: bool = false
var _automation_velocity: Vector2 = Vector2.ZERO
var _hunt_nav_active: bool = false
var _med_hp_t: float = 0.0
var _med_st_t: float = 0.0

@onready var _cam: Camera2D = $Camera2D
@onready var _figure: WorldFigure = $Figure
@onready var _nav_agent: NavigationAgent2D = $NavigationAgent2D


func _ready() -> void:
	add_to_group(&"world_party_actors")
	if _cam != null:
		_cam.enabled = false
	if _nav_agent != null:
		_nav_agent.path_desired_distance = 8.0
		_nav_agent.target_desired_distance = 22.0
	if _figure != null:
		_figure.set_kind("hero")


func _process(_delta: float) -> void:
	if _figure == null:
		return
	_figure.set_facing(_facing_velocity())


func set_actor_id(id: StringName) -> void:
	character_id = id


func set_glyph_color(col: Color) -> void:
	col.a = 1.0
	if _figure == null:
		return
	_figure.set_tint(col)


## Shell/equipment bridge: main-hand silhouette ("sword"/"staff"/"bow"/aliases) plus optional offhand ("shield").
func refresh_equipment_visual(main_hand_kind: String, offhand_kind: String = "") -> void:
	if _figure == null:
		return
	var main := main_hand_kind.strip_edges()
	if main.is_empty():
		_figure.clear_weapon()
	else:
		_figure.set_weapon_kind(main)
	var off := offhand_kind.strip_edges()
	if off.is_empty():
		_figure.clear_offhand()
	else:
		_figure.set_offhand_kind(off)


## Convenience when only main-hand changes; does not clear offhand.
func set_weapon_visual(kind: String) -> void:
	if _figure == null:
		return
	var next := kind.strip_edges()
	if next.is_empty():
		_figure.clear_weapon()
	else:
		_figure.set_weapon_kind(next)


func clear_weapon_visual() -> void:
	if _figure == null:
		return
	_figure.clear_equipment_visuals()


func set_meditating(on: bool) -> void:
	is_meditating = on
	if on:
		set_hunt_navigation_active(false)
		_automation_velocity = Vector2.ZERO
		_med_hp_t = 0.0
		_med_st_t = 0.0
	else:
		_med_hp_t = 0.0
		_med_st_t = 0.0


func set_controlled(on: bool) -> void:
	is_controlled = on
	if _cam != null:
		_cam.enabled = on
		if on:
			_cam.make_current()
			_apply_default_play_zoom()
			snap_follow_camera()
			call_deferred(&"_apply_default_play_zoom")
			call_deferred(&"snap_follow_camera")


## Snap Camera2D after teleports — position smoothing otherwise lags from the pre-move spot.
func snap_follow_camera() -> void:
	if _cam == null or not is_instance_valid(_cam):
		return
	if is_controlled and _cam.enabled and _cam.is_inside_tree():
		_cam.make_current()
	_cam.reset_smoothing()
	_cam.force_update_scroll()


func adjust_camera_zoom_wheel(zoom_in: bool) -> void:
	if _cam == null:
		return
	var f: float = GameConstants.CAMERA_ZOOM_WHEEL_FACTOR
	var z: float = _cam.zoom.x
	if zoom_in:
		z *= f
	else:
		z /= f
	z = clampf(z, GameConstants.CAMERA_ZOOM_MIN, GameConstants.CAMERA_ZOOM_MAX)
	_cam.zoom = Vector2(z, z)


func _apply_default_play_zoom() -> void:
	if _cam == null or not is_instance_valid(_cam):
		return
	var vp: Vector2 = get_viewport().get_visible_rect().size
	if vp.x < 8.0 or vp.y < 8.0:
		var sv := get_viewport() as SubViewport
		vp = Vector2(sv.size) if sv != null else Vector2(960, 540)
	var z: float = GameConstants.default_camera_zoom_for_viewport(vp)
	if z > 0.0:
		z = clampf(z, GameConstants.CAMERA_ZOOM_MIN, GameConstants.CAMERA_ZOOM_MAX)
		_cam.zoom = Vector2(z, z)
	snap_follow_camera()


func set_automation_velocity(v: Vector2) -> void:
	_automation_velocity = v


func set_hunt_navigation_active(on: bool) -> void:
	_hunt_nav_active = on
	if not on and _nav_agent != null:
		_nav_agent.target_position = global_position


func update_hunt_navigation_goal(world_pos: Vector2) -> void:
	if _nav_agent == null:
		return
	_nav_agent.target_position = world_pos


func _unhandled_input(event: InputEvent) -> void:
	if not is_meditating:
		return
	if event is InputEventKey:
		var k: InputEventKey = event as InputEventKey
		if k.pressed:
			set_meditating(false)


func _hunt_ally_separation_velocity() -> Vector2:
	var min_d: float = float(GameConstants.HUNT_PARTY_SEPARATION_PX)
	var acc := Vector2.ZERO
	var self_p: Vector2 = global_position
	for n in get_tree().get_nodes_in_group(&"world_party_actors"):
		if n == self or not (n is Node2D):
			continue
		var op: Vector2 = (n as Node2D).global_position
		var d: Vector2 = self_p - op
		var dist: float = d.length()
		if dist >= min_d or dist < 0.001:
			continue
		var push: float = (min_d - dist) / min_d
		acc += d.normalized() * push
	if acc.length_squared() < 1e-8:
		return Vector2.ZERO
	return acc.normalized() * move_speed


func _apply_meditation_ticks(delta: float) -> void:
	set_hunt_navigation_active(false)
	_automation_velocity = Vector2.ZERO
	_med_hp_t += delta
	while _med_hp_t >= GameConstants.MEDITATION_HEALTH_INTERVAL_SEC:
		_med_hp_t -= GameConstants.MEDITATION_HEALTH_INTERVAL_SEC
		meditation_resource_tick.emit(
			character_id, &"health", GameConstants.MEDITATION_HEALTH_AMOUNT
		)
	_med_st_t += delta
	while _med_st_t >= GameConstants.MEDITATION_STAMINA_INTERVAL_SEC:
		_med_st_t -= GameConstants.MEDITATION_STAMINA_INTERVAL_SEC
		meditation_resource_tick.emit(
			character_id, &"stamina", GameConstants.MEDITATION_STAMINA_AMOUNT
		)
	velocity = velocity.move_toward(Vector2.ZERO, friction * delta)
	move_and_slide()


func _physics_process(delta: float) -> void:
	if is_meditating:
		if is_controlled and _movement_input() != Vector2.ZERO:
			set_meditating(false)
		else:
			_apply_meditation_ticks(delta)
			return
	if is_controlled and _movement_input() != Vector2.ZERO:
		_hunt_nav_active = false
		if _nav_agent != null:
			_nav_agent.target_position = global_position
		super._physics_process(delta)
		return
	## Hunt pathing and follow velocity run for the controlled character too, unless movement keys are held.
	if _hunt_nav_active and _nav_agent != null:
		if _nav_agent.is_navigation_finished():
			velocity = velocity.move_toward(Vector2.ZERO, friction * delta)
		else:
			var next_pos: Vector2 = _nav_agent.get_next_path_position()
			var to_next: Vector2 = next_pos - global_position
			if to_next.length_squared() < 0.25:
				velocity = velocity.move_toward(Vector2.ZERO, friction * delta)
			else:
				var nav_vel: Vector2 = to_next.normalized() * move_speed
				var sep_vel: Vector2 = _hunt_ally_separation_velocity()
				var blend: float = float(GameConstants.HUNT_PARTY_SEPARATION_BLEND)
				var combined: Vector2 = nav_vel * (1.0 - blend) + sep_vel * blend
				if combined.length() > move_speed:
					combined = combined.normalized() * move_speed
				velocity = combined
		move_and_slide()
		return
	if _automation_velocity.length_squared() > 4.0:
		velocity = _automation_velocity
		move_and_slide()
		return
	if is_controlled:
		super._physics_process(delta)
		return
	velocity = velocity.move_toward(Vector2.ZERO, friction * delta)
	move_and_slide()


func _facing_velocity() -> Vector2:
	var v := velocity
	if is_controlled:
		const INP_DEAD := 0.25
		var inp: Vector2 = _movement_input()
		if inp.length_squared() <= INP_DEAD:
			pass
		elif velocity.length_squared() > FACE_FROM_VELOCITY_SPEED_SQ:
			v = velocity
		else:
			return inp
	if _hunt_nav_active and _nav_agent != null and not _nav_agent.is_navigation_finished():
		var next_pos: Vector2 = _nav_agent.get_next_path_position()
		v = next_pos - global_position
	elif _automation_velocity.length_squared() > 4.0:
		v = _automation_velocity
	return v
