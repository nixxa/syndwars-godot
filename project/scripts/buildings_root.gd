extends Node3D

const ModularGen = preload("res://scripts/modular_building_generator.gd")
const PhysicsLayers = preload("res://scripts/physics_layers.gd")

var _buildings: Array = []
var _rubble_mat: StandardMaterial3D = null


func _ensure_rubble_mat() -> void:
	if _rubble_mat == null:
		_rubble_mat = StandardMaterial3D.new()
		_rubble_mat.albedo_color = Color(0.14, 0.14, 0.16, 1.0)
		_rubble_mat.roughness = 0.94
		_rubble_mat.metallic = 0.0


func _register_building_node(
	obj_idx: int,
	world_pos: Vector3,
	mesh: ArrayMesh,
	col_shape: Shape3D,
	gi_mode: GeometryInstance3D.GIMode = GeometryInstance3D.GI_MODE_DISABLED,
	cast_shadow: GeometryInstance3D.ShadowCastingSetting = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
) -> Dictionary:
	var obj_node := Node3D.new()
	obj_node.name = "Building_%d" % obj_idx
	obj_node.position = world_pos
	add_child(obj_node)

	var obj_mi: MeshInstance3D = null
	var obj_body: StaticBody3D = null
	var local_aabb := AABB(Vector3(-2.0, 0.0, -2.0), Vector3(4.0, 6.0, 4.0))
	var has_mesh: int = 0
	var has_body: int = 0

	if mesh != null:
		var mi := MeshInstance3D.new()
		mi.name = "BuildingMesh"
		mi.mesh = mesh
		mi.gi_mode = gi_mode
		mi.cast_shadow = cast_shadow
		local_aabb = mesh.get_aabb()
		obj_node.add_child(mi)
		obj_mi = mi
		has_mesh = 1

	if col_shape != null:
		var body := StaticBody3D.new()
		body.name = "BuildingBody"
		body.collision_layer = PhysicsLayers.LAYER_BUILDINGS
		body.collision_mask = 0
		var col := CollisionShape3D.new()
		col.name = "BuildingCollider"
		col.shape = col_shape
		body.add_child(col)
		obj_node.add_child(body)
		obj_body = body
		has_body = 1

	var world_aabb := AABB(local_aabb.position + world_pos, local_aabb.size)
	var max_hp: float = clampf(local_aabb.size.length() * 10.0, 120.0, 260.0)
	_buildings.append({
		"node": obj_node,
		"mesh_instance": obj_mi,
		"body": obj_body,
		"local_aabb": local_aabb,
		"world_aabb": world_aabb,
		"max_hp": max_hp,
		"hp": max_hp,
		"destroyed": false,
	})
	return {"mesh": has_mesh, "body": has_body}


func build_from_blueprint(
	footprints: Array,
	role_materials: Dictionary,
	static_shadows_baked: bool = true
) -> Dictionary:
	for child in get_children():
		child.queue_free()
	_buildings.clear()
	_ensure_rubble_mat()

	var mesh_instances: int = 0
	var static_bodies: int = 0
	var total_triangles: int = 0
	var total_surfaces: int = 0

	# Pre-collect bridge & ramp footprints to infer axis, level pedestrian chains & bank pedestals
	var bridge_fps: Array = []
	var ped_chain_ids: Dictionary = {}
	for fp_item in footprints:
		var bfp: Dictionary = fp_item
		var b_arch: String = str(bfp.get("archetype", ""))
		if b_arch == "bridge_or_overpass" or b_arch == "bridge_ramp":
			var bsz: Vector3 = bfp.get("size", Vector3(4.0, 4.0, 4.0))
			var bmin_b: Vector3 = bfp.get("bounds_min", Vector3.ZERO)
			var bmax_b: Vector3 = bfp.get("bounds_max", Vector3.ZERO)
			var gy_b: float = float(bfp.get("ground_y", 0.0))
			var deck_y0_b: float = maxf(bmin_b.y - gy_b, 1.5)
			var deck_y1_b: float = maxf(bmax_b.y - gy_b, deck_y0_b + 1.4)
			var deck_h_b: float = clampf(deck_y1_b - deck_y0_b, 0.8, 2.4)
			var deck_top_world: float = gy_b + deck_y0_b + deck_h_b
			var b_idx: int = int(bfp.get("object_index", 0))
			bridge_fps.append({
				"idx": b_idx,
				"arch": b_arch,
				"center": bfp.get("center", Vector3.ZERO),
				"hx": maxf(bsz.x, 1.8) * 0.5,
				"hz": maxf(bsz.z, 1.8) * 0.5,
				"max_y": bmax_b.y,
				"ground_y": gy_b,
				"deck_top_world": deck_top_world,
			})
			if b_arch == "bridge_ramp":
				ped_chain_ids[b_idx] = true

	# Flood-fill ped_chain_ids along collinear bridge segments so pedestrian canal bridges sit flush
	for _pass in range(10):
		var added_any: bool = false
		for ob_a in bridge_fps:
			var a: Dictionary = ob_a
			var id_a: int = int(a["idx"])
			if not ped_chain_ids.has(id_a):
				continue
			var c_a: Vector3 = a["center"]
			var hx_a: float = float(a["hx"])
			var hz_a: float = float(a["hz"])
			for ob_b in bridge_fps:
				var b: Dictionary = ob_b
				var id_b: int = int(b["idx"])
				if ped_chain_ids.has(id_b):
					continue
				var c_b: Vector3 = b["center"]
				var hx_b: float = float(b["hx"])
				var hz_b: float = float(b["hz"])
				var dx: float = absf(c_b.x - c_a.x)
				var dz: float = absf(c_b.z - c_a.z)
				if (dx <= hx_a + hx_b + 2.0 and dz <= minf(hz_a, hz_b) + 1.5) or (dz <= hz_a + hz_b + 2.0 and dx <= minf(hx_a, hx_b) + 1.5):
					ped_chain_ids[id_b] = true
					added_any = true
		if not added_any:
			break

	for fp_item in footprints:
		var fp: Dictionary = fp_item
		var fp_arch: String = str(fp.get("archetype", ""))
		if fp_arch == "bridge_or_overpass" or fp_arch == "bridge_ramp":
			var c_a: Vector3 = fp.get("center", Vector3.ZERO)
			var sz_a: Vector3 = fp.get("size", Vector3(4.0, 4.0, 4.0))
			var gy_a: float = float(fp.get("ground_y", 0.0))
			var hx_a: float = maxf(sz_a.x, 1.8) * 0.5
			var hz_a: float = maxf(sz_a.z, 1.8) * 0.5
			var idx_a: int = int(fp.get("object_index", 0))
			var adj_x: bool = false
			var adj_z: bool = false
			var has_neg_x: bool = false
			var has_pos_x: bool = false
			var has_neg_z: bool = false
			var has_pos_z: bool = false
			var shore_neg_x: bool = false
			var shore_pos_x: bool = false
			var shore_neg_z: bool = false
			var shore_pos_z: bool = false
			for ob in bridge_fps:
				var o: Dictionary = ob
				if int(o["idx"]) == idx_a:
					continue
				var c_b: Vector3 = o["center"]
				var hx_b: float = float(o["hx"])
				var hz_b: float = float(o["hz"])
				var gy_b: float = float(o["ground_y"])
				var dx: float = absf(c_b.x - c_a.x)
				var dz: float = absf(c_b.z - c_a.z)
				if dx <= hx_a + hx_b + 2.0 and dz <= minf(hz_a, hz_b) + 1.5 and dx > dz:
					adj_x = true
					if c_b.x < c_a.x:
						has_neg_x = true
						if gy_a > -3.5 and gy_b <= -3.5:
							shore_neg_x = true
					else:
						has_pos_x = true
						if gy_a > -3.5 and gy_b <= -3.5:
							shore_pos_x = true
				elif dz <= hz_a + hz_b + 2.0 and dx <= minf(hx_a, hx_b) + 1.5 and dz > dx:
					adj_z = true
					if c_b.z < c_a.z:
						has_neg_z = true
						if gy_a > -3.5 and gy_b <= -3.5:
							shore_neg_z = true
					else:
						has_pos_z = true
						if gy_a > -3.5 and gy_b <= -3.5:
							shore_pos_z = true
			fp = fp.duplicate()
			var axis_choice: String = "x" if (adj_x and not adj_z) else ("z" if (adj_z and not adj_x) else ("x" if hx_a >= hz_a else "z"))
			fp["bridge_axis"] = axis_choice
			if ped_chain_ids.has(idx_a):
				fp["level_ped_bridge"] = true
			if axis_choice == "x":
				fp["abutment_neg"] = (not has_neg_x) or shore_neg_x
				fp["abutment_pos"] = (not has_pos_x) or shore_pos_x
				fp["shore_neg"] = shore_neg_x
				fp["shore_pos"] = shore_pos_x
			else:
				fp["abutment_neg"] = (not has_neg_z) or shore_neg_z
				fp["abutment_pos"] = (not has_pos_z) or shore_pos_z
				fp["shore_neg"] = shore_neg_z
				fp["shore_pos"] = shore_pos_z
		if fp_arch == "bridge_ramp" and not bool(fp.get("level_ped_bridge", false)):
			var c_r: Vector3 = fp.get("center", Vector3.ZERO)
			var sz_r: Vector3 = fp.get("size", Vector3(4.0, 4.0, 4.0))
			var bmax_r: Vector3 = fp.get("bounds_max", Vector3(0.0, 5.5, 0.0))
			var hx_r: float = maxf(sz_r.x, 1.8) * 0.5
			var hz_r: float = maxf(sz_r.z, 1.8) * 0.5
			var best_dist: float = 1e9
			var best_dir: String = "+z"
			var best_top: float = bmax_r.y
			for ob in bridge_fps:
				var o: Dictionary = ob
				if str(o["arch"]) != "bridge_or_overpass" or float(o["max_y"]) <= 3.0:
					continue
				var c_b: Vector3 = o["center"]
				var hx_b: float = float(o["hx"])
				var hz_b: float = float(o["hz"])
				var dx: float = absf(c_b.x - c_r.x)
				var dz: float = absf(c_b.z - c_r.z)
				var is_collinear_x: bool = (dz <= 1.5 and dx <= hx_r + hx_b + 2.0)
				var is_collinear_z: bool = (dx <= 1.5 and dz <= hz_r + hz_b + 2.0)
				if not (is_collinear_x or is_collinear_z):
					continue
				var dist: float = c_b.distance_to(c_r)
				if dist < best_dist:
					best_dist = dist
					best_top = float(o["deck_top_world"])
					if is_collinear_x and dx >= dz:
						best_dir = "+x" if c_b.x >= c_r.x else "-x"
					else:
						best_dir = "+z" if c_b.z >= c_r.z else "-z"
			fp["ramp_up_dir"] = best_dir
			fp["ramp_top_world"] = best_top
		var gen: Dictionary = ModularGen.generate_from_footprint(fp)
		if not bool(gen.get("ok", false)):
			continue

		var obj_idx: int = int(gen.get("object_index", 0))
		var world_pos: Vector3 = gen.get("world_pos", Vector3.ZERO)
		var mesh: ArrayMesh = gen.get("mesh", null)
		var surface_roles: PackedInt32Array = gen.get("surface_roles", PackedInt32Array())
		if mesh != null:
			for s_idx in range(surface_roles.size()):
				var role: int = surface_roles[s_idx]
				var mat: Material = role_materials.get(role, null)
				if mat != null:
					mesh.surface_set_material(s_idx, mat)
			total_surfaces += mesh.get_surface_count()
		total_triangles += int(gen.get("triangle_count", 0))

		var shadow_mode := (
			GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			if static_shadows_baked
			else GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		)
		var reg: Dictionary = _register_building_node(
			obj_idx,
			world_pos,
			mesh,
			gen.get("collision_shape", null),
			GeometryInstance3D.GI_MODE_STATIC,
			shadow_mode
		)
		mesh_instances += int(reg["mesh"])
		static_bodies += int(reg["body"])

	return {
		"ok": true,
		"error": "",
		"object_count": _buildings.size(),
		"mesh_instances": mesh_instances,
		"static_bodies": static_bodies,
		"total_triangles": total_triangles,
		"total_surfaces": total_surfaces,
		"skipped_faces": 0,
	}


func build_from_mad(
	core: SWCore,
	mad_path: String,
	page_materials: Array,
	fallback_material: Material
) -> Dictionary:
	for child in get_children():
		child.queue_free()
	_buildings.clear()
	_ensure_rubble_mat()

	var obj_res: Dictionary = core.build_map_objects(mad_path, 4.0, true)
	if not bool(obj_res.get("ok", false)):
		return {
			"ok": false,
			"error": str(obj_res.get("error", "Unknown buildings build error")),
			"object_count": 0,
			"mesh_instances": 0,
			"static_bodies": 0,
			"total_triangles": 0,
			"total_surfaces": 0,
			"skipped_faces": 0,
		}

	var objects: Array = obj_res.get("objects", [])
	var mesh_instances: int = 0
	var static_bodies: int = 0

	for item in objects:
		var obj_dict: Dictionary = item
		var obj_idx: int = int(obj_dict.get("object_index", 0))
		var world_pos: Vector3 = obj_dict.get("world_pos", Vector3.ZERO)
		var mesh: ArrayMesh = obj_dict.get("mesh", null)
		if mesh != null:
			var surface_pages: PackedInt32Array = obj_dict.get("surface_pages", PackedInt32Array())
			for s_idx in range(surface_pages.size()):
				var page: int = surface_pages[s_idx]
				var mat: Material = fallback_material
				if page >= 0 and page < page_materials.size() and page_materials[page] != null:
					mat = page_materials[page]
				if mat != null:
					mesh.surface_set_material(s_idx, mat)

		var reg: Dictionary = _register_building_node(
			obj_idx,
			world_pos,
			mesh,
			obj_dict.get("collision_shape", null)
		)
		mesh_instances += int(reg["mesh"])
		static_bodies += int(reg["body"])

	return {
		"ok": true,
		"error": "",
		"object_count": objects.size(),
		"mesh_instances": mesh_instances,
		"static_bodies": static_bodies,
		"total_triangles": int(obj_res.get("total_triangles", 0)),
		"total_surfaces": int(obj_res.get("total_surfaces", 0)),
		"skipped_faces": int(obj_res.get("skipped_faces", 0)),
	}


func get_destructible_count() -> int:
	return _buildings.size()


func _spawn_rubble_mound(obj_node: Node3D, local_aabb: AABB) -> void:
	if DisplayServer.get_name() == "headless":
		return
	_ensure_rubble_mat()
	var rubble_root := Node3D.new()
	rubble_root.name = "BuildingRubble"
	var center: Vector3 = local_aabb.get_center()
	var base_y: float = local_aabb.position.y
	var sx: float = maxf(local_aabb.size.x, 2.5)
	var sz: float = maxf(local_aabb.size.z, 2.5)

	var offsets: Array[Vector3] = [
		Vector3(0.0, 0.22, 0.0),
		Vector3(-sx * 0.22, 0.16, sz * 0.18),
		Vector3(sx * 0.20, 0.18, -sz * 0.16),
		Vector3(sx * 0.06, 0.34, sz * 0.04),
	]
	var scales: Array[Vector3] = [
		Vector3(sx * 0.86, 0.44, sz * 0.86),
		Vector3(sx * 0.48, 0.32, sz * 0.44),
		Vector3(sx * 0.44, 0.36, sz * 0.50),
		Vector3(sx * 0.40, 0.28, sz * 0.38),
	]
	var yaws: Array[float] = [0.05, 0.32, -0.28, 0.58]

	for idx in range(offsets.size()):
		var piece := MeshInstance3D.new()
		piece.name = "RubblePiece_%d" % idx
		var box := BoxMesh.new()
		box.size = scales[idx]
		piece.mesh = box
		piece.material_override = _rubble_mat
		piece.position = Vector3(center.x, base_y, center.z) + offsets[idx]
		piece.rotation = Vector3(randf_range(-0.08, 0.08), yaws[idx], randf_range(-0.08, 0.08))
		rubble_root.add_child(piece)

	obj_node.add_child(rubble_root)


func apply_explosion_damage(world_pos: Vector3, radius_m: float, damage: float) -> Dictionary:
	var damaged: int = 0
	var destroyed: int = 0
	var max_affected_radius: float = radius_m
	var destroyed_centers: Array = []

	for b in _buildings:
		var b_dict: Dictionary = b
		if bool(b_dict.get("destroyed", false)):
			continue
		var w_aabb: AABB = b_dict["world_aabb"]
		var nearest := Vector3(
			clampf(world_pos.x, w_aabb.position.x, w_aabb.end.x),
			clampf(world_pos.y, w_aabb.position.y, w_aabb.end.y),
			clampf(world_pos.z, w_aabb.position.z, w_aabb.end.z)
		)
		var dist: float = world_pos.distance_to(nearest)
		if dist > radius_m:
			continue

		var scale: float = clampf(1.0 - (dist / maxf(radius_m, 0.1)) * 0.5, 0.5, 1.0)
		var new_hp: float = float(b_dict["hp"]) - damage * scale
		b_dict["hp"] = new_hp
		damaged += 1

		if new_hp <= 0.0:
			b_dict["destroyed"] = true
			destroyed += 1
			var b_node := b_dict["node"] as Node3D
			var mi := b_dict["mesh_instance"] as MeshInstance3D
			var body := b_dict["body"] as StaticBody3D
			if mi != null and is_instance_valid(mi):
				mi.visible = false
			if body != null and is_instance_valid(body):
				if b_node != null and body.get_parent() == b_node:
					b_node.remove_child(body)
				body.queue_free()
				b_dict["body"] = null
			if b_node != null and is_instance_valid(b_node):
				_spawn_rubble_mound(b_node, b_dict["local_aabb"])
			var b_center: Vector3 = w_aabb.get_center()
			destroyed_centers.append(b_center)
			var far_edge: float = world_pos.distance_to(b_center) + w_aabb.size.length() * 0.5
			max_affected_radius = maxf(max_affected_radius, far_edge)

	return {
		"damaged": damaged,
		"destroyed": destroyed,
		"max_affected_radius": max_affected_radius,
		"destroyed_centers": destroyed_centers,
	}
