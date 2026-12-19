extends Node3D

const AgentUnitScript = preload("res://scripts/agent_unit.gd")

const FORMATION_OFFSETS: Array[Vector3] = [
	Vector3(-1.4, 0.0, -1.4),
	Vector3(1.4, 0.0, -1.4),
	Vector3(-1.4, 0.0, 1.4),
	Vector3(1.4, 0.0, 1.4),
]

var _agents: Array = []
var _camera_rig: Node3D = null
var _navigation_root: Node3D = null
var _weapon_system: Node3D = null
var _cycle_state: int = -1 # -1 = all living, 0..3 = single agent index
var _move_marker: MeshInstance3D = null
var _move_marker_timer: float = 0.0
var _fire_button_held: bool = false


func _sample_ground_y(heightmap: PackedInt32Array, world_x: float, world_z: float, tile_size_m: float = 4.0) -> float:
	if heightmap.size() < 16384:
		return 0.0
	var tx: int = clampi(int(floor(world_x / tile_size_m)), 0, 127)
	var tz: int = clampi(int(floor(world_z / tile_size_m)), 0, 127)
	return float(heightmap[tz * 128 + tx]) * (tile_size_m / 32.0)


func _ensure_move_marker() -> void:
	if _move_marker != null and is_instance_valid(_move_marker):
		return
	_move_marker = MeshInstance3D.new()
	_move_marker.name = "MoveOrderMarker"
	var ring := TorusMesh.new()
	ring.inner_radius = 0.55
	ring.outer_radius = 0.72
	ring.rings = 20
	ring.ring_segments = 6
	_move_marker.mesh = ring
	_move_marker.scale = Vector3(1.0, 0.14, 1.0)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(0.20, 0.95, 1.0, 0.85)
	_move_marker.material_override = mat
	_move_marker.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_move_marker.visible = false
	add_child(_move_marker)


func spawn_squad(
	focus_pos: Vector3,
	heightmap: PackedInt32Array,
	agent_sprite_pack: Dictionary,
	camera_rig_node: Node3D,
	nav_root_node: Node3D,
	weapon_system_node: Node3D = null
) -> Dictionary:
	for a in _agents:
		if is_instance_valid(a):
			(a as Node).queue_free()
	_agents.clear()

	_camera_rig = camera_rig_node
	_navigation_root = nav_root_node
	_weapon_system = weapon_system_node
	_ensure_move_marker()

	if agent_sprite_pack.is_empty():
		return {"ok": false, "agents": 0, "selected": 0, "weapon": "none"}

	var cam_ref: Camera3D = _camera_rig.camera if _camera_rig != null else null
	var has_nav_map: bool = is_inside_tree() and get_world_3d() != null
	var nav_map: RID = get_world_3d().navigation_map if has_nav_map else RID()

	for i in range(4):
		var raw_pos: Vector3 = focus_pos + FORMATION_OFFSETS[i]
		raw_pos.y = _sample_ground_y(heightmap, raw_pos.x, raw_pos.z, 4.0)
		if has_nav_map:
			var snapped: Vector3 = NavigationServer3D.map_get_closest_point(nav_map, raw_pos)
			if snapped.length_squared() > 0.01 and snapped.distance_to(raw_pos) < 16.0:
				raw_pos = snapped

		var unit := CharacterBody3D.new()
		unit.set_script(AgentUnitScript)
		add_child(unit)
		unit.setup(i, raw_pos, agent_sprite_pack, cam_ref)
		unit.set_selected(true)
		unit.died.connect(_on_agent_died)
		_agents.append(unit)

	_cycle_state = -1
	return {
		"ok": true,
		"agents": _agents.size(),
		"selected": get_selected_agents().size(),
		"weapon": "Uzi",
	}


func _on_agent_died(_agent: Node) -> void:
	if get_selected_agents().is_empty():
		for item in _agents:
			if is_instance_valid(item) and bool(item.is_alive):
				item.set_selected(true)
				break


func get_agents() -> Array:
	return _agents


func get_selected_agents() -> Array:
	var out: Array = []
	for item in _agents:
		if is_instance_valid(item) and bool(item.is_alive) and bool(item.is_selected):
			out.append(item)
	return out


func select_all_living() -> void:
	_cycle_state = -1
	for item in _agents:
		if is_instance_valid(item) and bool(item.is_alive):
			item.set_selected(true)


func select_agent(idx: int, toggle: bool = false) -> void:
	if idx < 0 or idx >= _agents.size():
		return
	var target: Node = _agents[idx]
	if not is_instance_valid(target) or not bool(target.is_alive):
		return
	if toggle:
		target.set_selected(not bool(target.is_selected))
	else:
		_cycle_state = idx
		for i in range(_agents.size()):
			var u: Node = _agents[i]
			if is_instance_valid(u):
				u.set_selected(i == idx and bool(u.is_alive))


func _cycle_selection() -> void:
	_cycle_state += 1
	if _cycle_state >= _agents.size():
		select_all_living()
		return
	var attempts: int = 0
	while attempts < _agents.size():
		var u: Node = _agents[_cycle_state]
		if is_instance_valid(u) and bool(u.is_alive):
			select_agent(_cycle_state, false)
			return
		_cycle_state += 1
		if _cycle_state >= _agents.size():
			select_all_living()
			return
		attempts += 1


func _select_weapon_for_selected(slot_idx: int) -> void:
	for item in get_selected_agents():
		item.select_weapon(slot_idx)


func _issue_move_order(hit_pos: Vector3) -> void:
	var sel: Array = get_selected_agents()
	if sel.is_empty():
		return
	var nav_ok: bool = is_inside_tree() and get_world_3d() != null
	var nav_map: RID = get_world_3d().navigation_map if nav_ok else RID()

	for i in range(sel.size()):
		var agent: Node = sel[i]
		var dst: Vector3 = hit_pos
		if sel.size() > 1:
			var slot: int = int(agent.agent_index) % 4
			dst = hit_pos + FORMATION_OFFSETS[slot] * 0.9
		if nav_ok:
			var snapped: Vector3 = NavigationServer3D.map_get_closest_point(nav_map, dst)
			if snapped.length_squared() > 0.01 and snapped.distance_to(dst) < 12.0:
				dst = snapped
		agent.command_move_to(dst)

	if _move_marker != null:
		_move_marker.global_position = hit_pos + Vector3(0.0, 0.12, 0.0)
		_move_marker.scale = Vector3(1.0, 0.14, 1.0)
		_move_marker.visible = true
		_move_marker_timer = 0.65


func _find_agent_near(world_pos: Vector3, max_radius_m: float = 1.9) -> int:
	var best_idx: int = -1
	var best_dist_sq: float = max_radius_m * max_radius_m
	for i in range(_agents.size()):
		var u: Node3D = _agents[i] as Node3D
		if u == null or not bool(u.is_alive):
			continue
		var dx: float = u.global_position.x - world_pos.x
		var dz: float = u.global_position.z - world_pos.z
		var d2: float = dx * dx + dz * dz
		if d2 <= best_dist_sq:
			best_dist_sq = d2
			best_idx = i
	return best_idx


func set_proxy_3d_mode(enabled: bool) -> void:
	for item in _agents:
		if is_instance_valid(item):
			item.set_proxy_3d_mode(enabled)


func set_sprites_shaded(enabled: bool) -> void:
	for item in _agents:
		if is_instance_valid(item):
			item.set_sprites_shaded(enabled)


func get_squad_hud_line() -> String:
	var parts: Array[String] = []
	for item in _agents:
		if is_instance_valid(item):
			parts.append(str(item.get_status_token()))
	return "Squad [LMB Move/Sel | Space Fire | 1-4 Wep | X Reload | Tab Sel]: " + "  ".join(parts)


func _get_aim_world_pos() -> Vector3:
	if _camera_rig != null:
		var hit: Dictionary = _camera_rig.last_cursor_hit
		if bool(hit.get("hit", false)):
			return hit.get("position", Vector3.ZERO)
		return _camera_rig.target_pos
	return Vector3(256.0, 0.0, 256.0)


func _process(delta: float) -> void:
	if _move_marker != null and _move_marker.visible:
		_move_marker_timer -= delta
		if _move_marker_timer <= 0.0:
			_move_marker.visible = false
		else:
			var s: float = lerpf(1.35, 0.7, clampf(_move_marker_timer / 0.65, 0.0, 1.0))
			_move_marker.scale = Vector3(s, 0.14, s)

	if _weapon_system != null and (Input.is_key_pressed(KEY_SPACE) or _fire_button_held):
		var aim_pos: Vector3 = _get_aim_world_pos()
		for item in get_selected_agents():
			if item.can_fire():
				var wep: Dictionary = item.consume_shot(aim_pos)
				if not wep.is_empty():
					_weapon_system.fire_weapon(item, wep, item.get_muzzle_position(), aim_pos)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT:
			if not mb.pressed:
				_fire_button_held = false
			elif mb.ctrl_pressed:
				_fire_button_held = true
			elif _camera_rig != null:
				var hit: Dictionary = _camera_rig.raycast_screen_point(mb.position)
				if bool(hit.get("hit", false)):
					var hit_pos: Vector3 = hit.get("position", Vector3.ZERO)
					var near_idx: int = _find_agent_near(hit_pos, 1.9)
					if near_idx >= 0:
						select_agent(near_idx, mb.shift_pressed)
					else:
						_issue_move_order(hit_pos)
	elif event is InputEventKey:
		var ke := event as InputEventKey
		if ke.pressed and not ke.echo:
			if ke.keycode == KEY_1:
				_select_weapon_for_selected(0)
			elif ke.keycode == KEY_2:
				_select_weapon_for_selected(1)
			elif ke.keycode == KEY_3:
				_select_weapon_for_selected(2)
			elif ke.keycode == KEY_4:
				_select_weapon_for_selected(3)
			elif ke.keycode == KEY_X:
				for item in get_selected_agents():
					item.reload_active_weapon()
			elif ke.keycode == KEY_F5:
				select_agent(0, ke.shift_pressed)
			elif ke.keycode == KEY_F6:
				select_agent(1, ke.shift_pressed)
			elif ke.keycode == KEY_F7:
				select_agent(2, ke.shift_pressed)
			elif ke.keycode == KEY_F8:
				select_agent(3, ke.shift_pressed)
			elif ke.keycode == KEY_TAB:
				_cycle_selection()
				get_viewport().set_input_as_handled()
			elif ke.keycode == KEY_QUOTELEFT:
				select_all_living()
			elif ke.keycode == KEY_K:
				for item in get_selected_agents():
					item.apply_damage(35.0)
