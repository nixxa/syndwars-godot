extends Node3D

const VisualRigScript = preload("res://scripts/visual_rig.gd")

var _character_rigs: Array = []


func _sample_ground_y(heightmap: PackedInt32Array, world_x: float, world_z: float, tile_size_m: float = 4.0) -> float:
	if heightmap.size() < 16384:
		return 0.0
	var tx: int = clampi(int(floor(world_x / tile_size_m)), 0, 127)
	var tz: int = clampi(int(floor(world_z / tile_size_m)), 0, 127)
	var alt: int = heightmap[tz * 128 + tx]
	return float(alt) * (tile_size_m / 32.0)


func _role_for_person_subtype(sub_type: int) -> String:
	match sub_type:
		1, 2:
			return "agent"
		8:
			return "police"
		3, 6, 7, 9, 10, 11, 12:
			return "enemy"
		_:
			return "civilian"


func spawn_from_level(
	level_things: Array,
	heightmap: PackedInt32Array,
	sprite_packs: Dictionary,
	primveh_res: Dictionary,
	vehicle_materials: Array,
	fallback_material: Material,
	camera_ref: Camera3D,
	tile_size_m: float = 4.0
) -> Dictionary:
	for child in get_children():
		child.queue_free()
	_character_rigs.clear()

	var unit_scale: float = tile_size_m / 256.0
	var models: Dictionary = primveh_res.get("models", {})
	for model_id in models.keys():
		var m_dict: Dictionary = models[model_id]
		var mesh: ArrayMesh = m_dict.get("mesh", null)
		if mesh == null:
			continue
		var surface_pages: PackedInt32Array = m_dict.get("surface_pages", PackedInt32Array())
		for s_idx in range(surface_pages.size()):
			var page: int = surface_pages[s_idx]
			var mat: Material = fallback_material
			if page >= 0 and page < vehicle_materials.size() and vehicle_materials[page] != null:
				mat = vehicle_materials[page]
			if mat != null:
				mesh.surface_set_material(s_idx, mat)

	var persons_spawned: int = 0
	var vehicles_spawned: int = 0
	var skipped_player_agents: int = 0

	for item in level_things:
		var t: Dictionary = item
		var t_type: int = int(t.get("type", 0))
		var t_sub: int = int(t.get("sub_type", 0))
		var mp: Vector3i = t.get("map_pos", Vector3i.ZERO)
		var world_x: float = float(mp.x) * unit_scale
		var world_z: float = float(mp.z) * unit_scale
		var ground_y: float = _sample_ground_y(heightmap, world_x, world_z, tile_size_m)

		if t_type == 3:
			if (t_sub == 1 or t_sub == 2) and skipped_player_agents < 4:
				skipped_player_agents += 1
				continue
			var role: String = _role_for_person_subtype(t_sub)
			var pack: Dictionary = sprite_packs.get(role, {})
			if pack.is_empty():
				continue
			var rig := Node3D.new()
			rig.set_script(VisualRigScript)
			rig.name = "Person_%d_%s" % [persons_spawned, role]
			rig.position = Vector3(world_x, ground_y, world_z)
			add_child(rig)
			rig.setup(role, pack, camera_ref, float(persons_spawned % 8) * (TAU / 8.0))
			_character_rigs.append(rig)
			persons_spawned += 1
		elif t_type == 2:
			var model_key: int = int(t.get("start_frame", 0))
			if model_key <= 0 or not models.has(model_key):
				model_key = 1
			if not models.has(model_key):
				continue
			var model_dict: Dictionary = models[model_key]
			var v_mesh: ArrayMesh = model_dict.get("mesh", null)
			if v_mesh == null:
				continue

			var veh_node := Node3D.new()
			veh_node.name = "Vehicle_%d_m%d" % [vehicles_spawned, model_key]
			veh_node.position = Vector3(world_x, ground_y, world_z)
			veh_node.rotation.y = float(t.get("yaw_rad", 0.0))

			var mi := MeshInstance3D.new()
			mi.name = "VehicleMesh"
			mi.mesh = v_mesh
			veh_node.add_child(mi)
			add_child(veh_node)
			vehicles_spawned += 1

	return {
		"ok": true,
		"persons_spawned": persons_spawned,
		"vehicles_spawned": vehicles_spawned,
		"primveh_models": models.size(),
	}


func set_proxy_3d_mode(enabled: bool) -> void:
	for rig in _character_rigs:
		if is_instance_valid(rig):
			rig.set_use_3d_proxy(enabled)


func set_sprites_shaded(enabled: bool) -> void:
	for rig in _character_rigs:
		if is_instance_valid(rig):
			rig.set_shaded(enabled)
