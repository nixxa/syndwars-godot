extends Node3D

var _buildings: Array = []
var _rubble_mat: StandardMaterial3D = null


func _ensure_rubble_mat() -> void:
	if _rubble_mat == null:
		_rubble_mat = StandardMaterial3D.new()
		_rubble_mat.albedo_color = Color(0.14, 0.14, 0.16, 1.0)
		_rubble_mat.roughness = 0.94
		_rubble_mat.metallic = 0.0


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

		var obj_node := Node3D.new()
		obj_node.name = "Building_%d" % obj_idx
		obj_node.position = world_pos
		add_child(obj_node)

		var obj_mi: MeshInstance3D = null
		var obj_body: StaticBody3D = null
		var local_aabb := AABB(Vector3(-2.0, 0.0, -2.0), Vector3(4.0, 6.0, 4.0))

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

			var mi := MeshInstance3D.new()
			mi.name = "BuildingMesh"
			mi.mesh = mesh
			local_aabb = mesh.get_aabb()
			obj_node.add_child(mi)
			obj_mi = mi
			mesh_instances += 1

		var col_shape: Shape3D = obj_dict.get("collision_shape", null)
		if col_shape != null:
			var body := StaticBody3D.new()
			body.name = "BuildingBody"
			var col := CollisionShape3D.new()
			col.name = "BuildingCollider"
			col.shape = col_shape
			body.add_child(col)
			obj_node.add_child(body)
			obj_body = body
			static_bodies += 1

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
	_ensure_rubble_mat()
	var rubble := MeshInstance3D.new()
	rubble.name = "BuildingRubble"
	var box := BoxMesh.new()
	var sx: float = maxf(local_aabb.size.x * 0.85, 2.2)
	var sz: float = maxf(local_aabb.size.z * 0.85, 2.2)
	box.size = Vector3(sx, 0.45, sz)
	rubble.mesh = box
	rubble.material_override = _rubble_mat
	var center: Vector3 = local_aabb.get_center()
	rubble.position = Vector3(center.x, local_aabb.position.y + 0.18, center.z)
	obj_node.add_child(rubble)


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
