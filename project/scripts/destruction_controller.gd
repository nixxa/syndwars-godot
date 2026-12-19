extends Node3D

var _terrain_root: Node3D = null
var _buildings_root: Node3D = null
var _navigation_root: Node3D = null

var _crater_mat: StandardMaterial3D = null
var _debris_mat: StandardMaterial3D = null
var _debris: Array = []


func _ready() -> void:
	_crater_mat = StandardMaterial3D.new()
	_crater_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_crater_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_crater_mat.albedo_color = Color(0.04, 0.04, 0.05, 0.72)

	_debris_mat = StandardMaterial3D.new()
	_debris_mat.albedo_color = Color(0.18, 0.19, 0.21, 1.0)
	_debris_mat.roughness = 0.90


func setup(
	weapon_sys: Node3D,
	terrain_node: Node3D,
	buildings_node: Node3D,
	nav_node: Node3D
) -> void:
	_terrain_root = terrain_node
	_buildings_root = buildings_node
	_navigation_root = nav_node

	if weapon_sys != null and not weapon_sys.explosion_triggered.is_connected(_on_explosion_triggered):
		weapon_sys.explosion_triggered.connect(_on_explosion_triggered)


func _spawn_scorch_decal(pos: Vector3, radius_m: float) -> void:
	var scorch := MeshInstance3D.new()
	scorch.name = "CraterScorch"
	var cyl := CylinderMesh.new()
	cyl.top_radius = radius_m * 0.78
	cyl.bottom_radius = radius_m * 0.90
	cyl.height = 0.05
	cyl.radial_segments = 16
	scorch.mesh = cyl
	scorch.material_override = _crater_mat
	scorch.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(scorch)
	scorch.global_position = pos + Vector3(0.0, -0.35, 0.0)


func _spawn_debris(pos: Vector3, count: int) -> void:
	for _i in range(count):
		var mi := MeshInstance3D.new()
		var box := BoxMesh.new()
		var sz: float = randf_range(0.22, 0.48)
		box.size = Vector3(sz, sz * 0.75, sz * 1.1)
		mi.mesh = box
		mi.material_override = _debris_mat
		add_child(mi)
		mi.global_position = pos + Vector3(randf_range(-0.8, 0.8), 0.35, randf_range(-0.8, 0.8))
		_debris.append({
			"node": mi,
			"vel": Vector3(randf_range(-8.0, 8.0), randf_range(7.0, 15.0), randf_range(-8.0, 8.0)),
			"rot_vel": Vector3(randf_range(-6.0, 6.0), randf_range(-6.0, 6.0), randf_range(-6.0, 6.0)),
			"age": 0.0,
			"lifetime": randf_range(0.9, 1.5),
		})


func _on_explosion_triggered(world_pos: Vector3, radius_m: float, damage: float, _source: Node) -> void:
	var deformed_chunks: int = 0
	if _terrain_root != null:
		deformed_chunks = _terrain_root.deform_crater(world_pos, radius_m * 0.85, 1.0)

	_spawn_scorch_decal(world_pos, radius_m)
	_spawn_debris(world_pos, 10)

	var destroyed_count: int = 0
	var rebake_radius: float = radius_m
	if _buildings_root != null:
		var dmg_res: Dictionary = _buildings_root.apply_explosion_damage(world_pos, radius_m, damage)
		destroyed_count = int(dmg_res.get("destroyed", 0))
		rebake_radius = maxf(rebake_radius, float(dmg_res.get("max_affected_radius", radius_m)))

	var nav_chunks: int = 0
	var nav_ms: float = 0.0
	if _navigation_root != null:
		var nav_res: Dictionary = _navigation_root.rebake_world_area(world_pos, rebake_radius)
		nav_chunks = int(nav_res.get("rebaked_chunks", 0))
		nav_ms = float(nav_res.get("total_ms", 0.0))

	print(
		"[SW] Explosion @ (%.1f,%.1f): deformed_chunks=%d buildings_destroyed=%d nav_chunks=%d (%.1f ms)"
		% [world_pos.x, world_pos.z, deformed_chunks, destroyed_count, nav_chunks, nav_ms]
	)


func _process(delta: float) -> void:
	for i in range(_debris.size() - 1, -1, -1):
		var d: Dictionary = _debris[i]
		d["age"] = float(d["age"]) + delta
		var mi := d["node"] as MeshInstance3D
		if float(d["age"]) >= float(d["lifetime"]) or not is_instance_valid(mi):
			if is_instance_valid(mi):
				mi.queue_free()
			_debris.remove_at(i)
		else:
			var vel: Vector3 = d["vel"]
			vel.y -= 24.0 * delta
			d["vel"] = vel
			mi.global_position += vel * delta
			mi.rotation += (d["rot_vel"] as Vector3) * delta
			var t: float = clampf(1.0 - float(d["age"]) / float(d["lifetime"]), 0.0, 1.0)
			if t < 0.35:
				mi.scale = Vector3.ONE * (t / 0.35)
