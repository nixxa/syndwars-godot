extends Node3D

const PhysicsLayers = preload("res://scripts/physics_layers.gd")

const MAX_ACTIVE_DEBRIS: int = 48
const MAX_CHAIN_DEPTH: int = 3

var _weapon_system: Node3D = null
var _terrain_root: Node3D = null
var _buildings_root: Node3D = null
var _navigation_root: Node3D = null

var _debris_concrete_mat: StandardMaterial3D = null
var _debris_metal_mat: StandardMaterial3D = null
var _debris_bodies: Array = []
var _exploded_vehicle_ids: Dictionary = {}
var _chain_depth: int = 0
var _vehicles_registered: int = 0
var _is_headless: bool = false


func _ready() -> void:
	_is_headless = DisplayServer.get_name() == "headless"
	_ensure_materials()


func _ensure_materials() -> void:
	if _debris_concrete_mat == null:
		_debris_concrete_mat = StandardMaterial3D.new()
		_debris_concrete_mat.albedo_color = Color(0.18, 0.19, 0.22, 1.0)
		_debris_concrete_mat.roughness = 0.92
	if _debris_metal_mat == null:
		_debris_metal_mat = StandardMaterial3D.new()
		_debris_metal_mat.albedo_color = Color(0.09, 0.095, 0.11, 1.0)
		_debris_metal_mat.roughness = 0.80
		_debris_metal_mat.metallic = 0.35


func setup(
	weapon_sys: Node3D,
	terrain_node: Node3D,
	buildings_node: Node3D,
	nav_node: Node3D,
	entities_node: Node3D = null
) -> void:
	_ensure_materials()
	_weapon_system = weapon_sys
	_terrain_root = terrain_node
	_buildings_root = buildings_node
	_navigation_root = nav_node

	if weapon_sys != null and not weapon_sys.explosion_triggered.is_connected(_on_explosion_triggered):
		weapon_sys.explosion_triggered.connect(_on_explosion_triggered)

	if entities_node != null and entities_node.has_method("get_vehicle_rigs"):
		register_vehicles(entities_node.get_vehicle_rigs())


func register_vehicle(vehicle: Node) -> bool:
	if vehicle == null or not vehicle.has_signal("destroyed"):
		return false
	if not vehicle.destroyed.is_connected(_on_vehicle_destroyed):
		vehicle.destroyed.connect(_on_vehicle_destroyed)
		_vehicles_registered += 1
		return true
	return false


func register_vehicles(vehicles: Array) -> int:
	var added: int = 0
	for v in vehicles:
		if register_vehicle(v as Node):
			added += 1
	return added


func get_active_debris_count() -> int:
	return _debris_bodies.size()


func get_registered_vehicle_count() -> int:
	return _vehicles_registered


func spawn_debris_burst(pos: Vector3, count: int, style: String = "concrete") -> int:
	_ensure_materials()
	var is_metal: bool = style == "metal"
	var mat: StandardMaterial3D = _debris_metal_mat if is_metal else _debris_concrete_mat
	var spawned: int = 0

	for _i in range(count):
		while _debris_bodies.size() >= MAX_ACTIVE_DEBRIS:
			var oldest: Dictionary = _debris_bodies.pop_front()
			var old_body := oldest.get("body", null) as Node
			if old_body != null and is_instance_valid(old_body):
				old_body.queue_free()

		var rb := RigidBody3D.new()
		rb.name = "Debris_%s_%d" % [style, spawned]
		rb.collision_layer = PhysicsLayers.LAYER_DEBRIS
		rb.collision_mask = PhysicsLayers.MASK_DEBRIS
		rb.mass = 2.2 if is_metal else 1.4

		var sx: float = randf_range(0.24, 0.56)
		var sy: float = randf_range(0.16, 0.38)
		var sz: float = randf_range(0.26, 0.62)
		var sz_vec := Vector3(sx, sy, sz)

		var col := CollisionShape3D.new()
		col.name = "DebrisCollider"
		var box_shape := BoxShape3D.new()
		box_shape.size = sz_vec
		col.shape = box_shape
		rb.add_child(col)

		if not _is_headless and DisplayServer.get_name() != "headless":
			var mi := MeshInstance3D.new()
			mi.name = "DebrisMesh"
			var box_mesh := BoxMesh.new()
			box_mesh.size = sz_vec
			mi.mesh = box_mesh
			mi.material_override = mat
			rb.add_child(mi)

		add_child(rb)
		var spawn_pos: Vector3 = pos + Vector3(randf_range(-0.9, 0.9), randf_range(0.35, 1.1), randf_range(-0.9, 0.9))
		if rb.is_inside_tree():
			rb.global_position = spawn_pos
		else:
			rb.position = spawn_pos
		rb.linear_velocity = Vector3(
			randf_range(-9.5, 9.5),
			randf_range(7.0, 15.5),
			randf_range(-9.5, 9.5)
		)
		rb.angular_velocity = Vector3(
			randf_range(-9.0, 9.0),
			randf_range(-9.0, 9.0),
			randf_range(-9.0, 9.0)
		)

		_debris_bodies.append({
			"body": rb,
			"age": 0.0,
			"lifetime": randf_range(2.2, 3.6),
		})
		spawned += 1

	return spawned


func _on_vehicle_destroyed(vehicle: Node) -> void:
	if vehicle == null or not is_instance_valid(vehicle):
		return
	var vid: int = vehicle.get_instance_id()
	if _exploded_vehicle_ids.has(vid):
		return
	_exploded_vehicle_ids[vid] = true

	var v_pos := Vector3.ZERO
	if vehicle is Node3D:
		var v3 := vehicle as Node3D
		v_pos = v3.global_position if v3.is_inside_tree() else v3.position
	spawn_debris_burst(v_pos + Vector3(0.0, 0.7, 0.0), 10, "metal")

	var radius: float = float(vehicle.get_explosion_radius()) if vehicle.has_method("get_explosion_radius") else 6.5
	var dmg: float = float(vehicle.get_explosion_damage()) if vehicle.has_method("get_explosion_damage") else 75.0

	if _chain_depth < MAX_CHAIN_DEPTH and _weapon_system != null and _weapon_system.has_method("trigger_secondary_explosion"):
		_chain_depth += 1
		_weapon_system.trigger_secondary_explosion(v_pos + Vector3(0.0, 0.6, 0.0), radius, dmg, vehicle)
		_chain_depth -= 1


func _on_explosion_triggered(world_pos: Vector3, radius_m: float, damage: float, _source: Node) -> void:
	var deformed_chunks: int = 0
	if _terrain_root != null:
		deformed_chunks = _terrain_root.deform_crater(world_pos, radius_m * 0.85, 1.05)

	spawn_debris_burst(world_pos, 8, "concrete")

	var destroyed_count: int = 0
	var rebake_radius: float = radius_m
	if _buildings_root != null:
		var dmg_res: Dictionary = _buildings_root.apply_explosion_damage(world_pos, radius_m, damage)
		destroyed_count = int(dmg_res.get("destroyed", 0))
		rebake_radius = maxf(rebake_radius, float(dmg_res.get("max_affected_radius", radius_m)))
		var centers: Array = dmg_res.get("destroyed_centers", [])
		for c in centers:
			if c is Vector3:
				spawn_debris_burst(c as Vector3, 8, "concrete")

	var nav_chunks: int = 0
	var nav_ms: float = 0.0
	var nav_async: bool = false
	if _navigation_root != null:
		var nav_res: Dictionary = _navigation_root.rebake_world_area(world_pos, rebake_radius, true)
		nav_chunks = int(nav_res.get("rebaked_chunks", 0))
		nav_ms = float(nav_res.get("total_ms", 0.0))
		nav_async = bool(nav_res.get("async", false))

	print(
		"[SW] Explosion @ (%.1f,%.1f): deformed_chunks=%d buildings_destroyed=%d nav_chunks=%d async=%s (collect=%.1f ms)"
		% [world_pos.x, world_pos.z, deformed_chunks, destroyed_count, nav_chunks, str(nav_async), nav_ms]
	)


func _process(delta: float) -> void:
	for i in range(_debris_bodies.size() - 1, -1, -1):
		var d: Dictionary = _debris_bodies[i]
		d["age"] = float(d["age"]) + delta
		var rb := d.get("body", null) as RigidBody3D
		if float(d["age"]) >= float(d["lifetime"]) or not is_instance_valid(rb):
			if is_instance_valid(rb):
				rb.queue_free()
			_debris_bodies.remove_at(i)
