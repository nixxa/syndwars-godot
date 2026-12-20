extends CharacterBody3D

signal destroyed(vehicle: Node)

const VehicleFactory = preload("res://scripts/vehicle_mesh_factory.gd")
const CharFactory = preload("res://scripts/character_mesh_factory.gd")
const PhysicsLayers = preload("res://scripts/physics_layers.gd")

var _archetype: String = "sedan"
var _sub_type: int = 0
var _start_frame: int = 0
var _destroyed: bool = false
var _mesh_instance: MeshInstance3D = null
var _light_glow_mesh: MeshInstance3D = null
var _collider: CollisionShape3D = null
var _nav_obstacle: NavigationObstacle3D = null

var max_hp: float = 180.0
var hp: float = 180.0
var drive_velocity: Vector3 = Vector3.ZERO

static var _wreck_mat: StandardMaterial3D = null
static var _light_glow_mat: StandardMaterial3D = null
static var _light_glow_meshes: Dictionary = {}


static func _get_wreck_material() -> StandardMaterial3D:
	if _wreck_mat == null:
		_wreck_mat = StandardMaterial3D.new()
		_wreck_mat.albedo_color = Color(0.08, 0.085, 0.095, 1.0)
		_wreck_mat.roughness = 0.88
		_wreck_mat.metallic = 0.25
	return _wreck_mat


static func _get_light_glow_material() -> StandardMaterial3D:
	if _light_glow_mat == null:
		_light_glow_mat = StandardMaterial3D.new()
		_light_glow_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_light_glow_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		_light_glow_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_light_glow_mat.vertex_color_use_as_albedo = true
		_light_glow_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		_light_glow_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	return _light_glow_mat


static func _append_ground_fan(
	verts: PackedVector3Array,
	colors: PackedColorArray,
	origin: Vector3,
	dir_fwd: Vector3,
	length_m: float,
	half_spread_m: float,
	col_inner: Color
) -> void:
	var dir_n := Vector3(dir_fwd.x, 0.0, dir_fwd.z).normalized()
	var right_n := Vector3(-dir_n.z, 0.0, dir_n.x)
	var col_outer := Color(col_inner.r, col_inner.g, col_inner.b, 0.0)
	var y_lift: float = 0.06
	var p0 := Vector3(origin.x, y_lift, origin.z)
	var steps: int = 4
	for i in range(steps):
		var t0: float = -1.0 + 2.0 * float(i) / float(steps)
		var t1: float = -1.0 + 2.0 * float(i + 1) / float(steps)
		var p1 := Vector3(
			origin.x + dir_n.x * length_m + right_n.x * (half_spread_m * t0),
			y_lift,
			origin.z + dir_n.z * length_m + right_n.z * (half_spread_m * t0)
		)
		var p2 := Vector3(
			origin.x + dir_n.x * length_m + right_n.x * (half_spread_m * t1),
			y_lift,
			origin.z + dir_n.z * length_m + right_n.z * (half_spread_m * t1)
		)
		verts.append(p0)
		verts.append(p1)
		verts.append(p2)
		colors.append(col_inner)
		colors.append(col_outer)
		colors.append(col_outer)


static func get_light_glow_mesh(archetype: String) -> ArrayMesh:
	var key: String = archetype if archetype in ["sedan", "police", "armored_van"] else "sedan"
	if _light_glow_meshes.has(key):
		return _light_glow_meshes[key] as ArrayMesh

	var ext: Vector3 = VehicleFactory.get_vehicle_collision_extents(key)
	var half_z: float = ext.z * 0.5
	var head_x: float = ext.x * 0.34
	var verts := PackedVector3Array()
	var colors := PackedColorArray()

	var col_head := Color(1.0, 0.88, 0.62, 0.36)
	var col_tail := Color(1.0, 0.16, 0.18, 0.34)
	_append_ground_fan(verts, colors, Vector3(-head_x, 0.0, half_z), Vector3(0.0, 0.0, 1.0), 5.2, 1.55, col_head)
	_append_ground_fan(verts, colors, Vector3(head_x, 0.0, half_z), Vector3(0.0, 0.0, 1.0), 5.2, 1.55, col_head)
	_append_ground_fan(verts, colors, Vector3(0.0, 0.0, -half_z), Vector3(0.0, 0.0, -1.0), 2.4, 1.45, col_tail)

	if key == "police":
		_append_ground_fan(verts, colors, Vector3(-ext.x * 0.45, 0.0, 0.0), Vector3(-1.0, 0.0, 0.0), 2.8, 1.8, Color(1.0, 0.22, 0.26, 0.18))
		_append_ground_fan(verts, colors, Vector3(ext.x * 0.45, 0.0, 0.0), Vector3(1.0, 0.0, 0.0), 2.8, 1.8, Color(0.18, 0.72, 1.0, 0.18))

	var normals := PackedVector3Array()
	normals.resize(verts.size())
	normals.fill(Vector3.UP)

	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colors

	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	_light_glow_meshes[key] = mesh
	return mesh


func setup(archetype: String, initial_yaw: float = 0.0, sub_type: int = 0, start_frame: int = 0) -> void:
	_archetype = archetype if archetype in ["sedan", "police", "armored_van"] else "sedan"
	_sub_type = sub_type
	_start_frame = start_frame
	_destroyed = false
	drive_velocity = Vector3.ZERO
	rotation.y = initial_yaw

	match _archetype:
		"armored_van":
			max_hp = 340.0
		"police":
			max_hp = 220.0
		_:
			max_hp = 180.0
	hp = max_hp

	collision_layer = PhysicsLayers.LAYER_VEHICLES
	collision_mask = PhysicsLayers.MASK_VEHICLE_COLLIDE
	floor_max_angle = deg_to_rad(45.0)
	floor_snap_length = 0.5
	add_to_group("damageable")

	for child in get_children():
		child.queue_free()
	_mesh_instance = null
	_light_glow_mesh = null
	_collider = null
	_nav_obstacle = null

	var ext: Vector3 = VehicleFactory.get_vehicle_collision_extents(_archetype)

	_collider = CollisionShape3D.new()
	_collider.name = "VehicleCollider"
	var box := BoxShape3D.new()
	box.size = ext
	_collider.shape = box
	_collider.position = Vector3(0.0, ext.y * 0.5, 0.0)
	add_child(_collider)

	_nav_obstacle = NavigationObstacle3D.new()
	_nav_obstacle.name = "VehicleNavObstacle"
	_nav_obstacle.radius = maxf(ext.x, ext.z) * 0.55
	_nav_obstacle.height = ext.y
	_nav_obstacle.avoidance_enabled = true
	_nav_obstacle.avoidance_layers = 1
	add_child(_nav_obstacle)

	if DisplayServer.get_name() != "headless":
		_mesh_instance = MeshInstance3D.new()
		_mesh_instance.name = "VehicleMesh"
		_mesh_instance.mesh = VehicleFactory.get_vehicle_mesh(_archetype)
		_mesh_instance.material_override = CharFactory.get_shared_material()
		_mesh_instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		add_child(_mesh_instance)

		_light_glow_mesh = MeshInstance3D.new()
		_light_glow_mesh.name = "VehicleLightGlow"
		_light_glow_mesh.mesh = get_light_glow_mesh(_archetype)
		_light_glow_mesh.material_override = _get_light_glow_material()
		_light_glow_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(_light_glow_mesh)


func get_archetype() -> String:
	return _archetype


func get_collision_extents() -> Vector3:
	return VehicleFactory.get_vehicle_collision_extents(_archetype)


func is_destroyed() -> bool:
	return _destroyed


func get_explosion_radius() -> float:
	match _archetype:
		"armored_van":
			return 8.5
		"police":
			return 7.0
		_:
			return 6.5


func get_explosion_damage() -> float:
	match _archetype:
		"armored_van":
			return 110.0
		"police":
			return 85.0
		_:
			return 75.0


func set_destroyed(val: bool) -> void:
	_destroyed = val
	if val:
		hp = 0.0
		drive_velocity = Vector3.ZERO
	if _mesh_instance != null:
		if val:
			_mesh_instance.material_override = _get_wreck_material()
			_mesh_instance.scale = Vector3(1.0, 0.65, 1.0)
			_mesh_instance.rotation.z = 0.08
		else:
			_mesh_instance.material_override = CharFactory.get_shared_material()
			_mesh_instance.scale = Vector3.ONE
			_mesh_instance.rotation.z = 0.0
	if _light_glow_mesh != null:
		_light_glow_mesh.visible = not val


func apply_damage(amount: float) -> Dictionary:
	if _destroyed or amount <= 0.0:
		return {"absorbed": 0.0, "hp_lost": 0.0, "killed": false}
	var lost: float = minf(hp, amount)
	hp -= lost
	var killed: bool = false
	if hp <= 0.0:
		set_destroyed(true)
		killed = true
		destroyed.emit(self)
	return {"absorbed": 0.0, "hp_lost": lost, "killed": killed}


func _physics_process(delta: float) -> void:
	if DisplayServer.get_name() == "headless":
		return
	if _destroyed:
		return
	# Parked vehicles stay sleep-cheap unless actively driven
	if drive_velocity.length_squared() < 0.01 and is_on_floor():
		return

	var horiz := Vector3(drive_velocity.x, 0.0, drive_velocity.z)
	var speed: float = horiz.length()
	velocity.x = horiz.x
	velocity.z = horiz.z
	if is_on_floor():
		velocity.y = -0.5
	else:
		velocity.y = maxf(velocity.y - 24.0 * delta, -30.0)

	if move_and_slide():
		for i in range(get_slide_collision_count()):
			var col := get_slide_collision(i)
			var other := col.get_collider()
			if other == null:
				continue
			if other is CollisionObject3D:
				var other_layer: int = (other as CollisionObject3D).collision_layer
				if (other_layer & (PhysicsLayers.LAYER_AGENTS | PhysicsLayers.LAYER_NPC)) != 0:
					if speed > 3.5:
						var dmg_target := other as Node
						if not dmg_target.has_method("apply_damage") and dmg_target.get_parent() != null:
							dmg_target = dmg_target.get_parent()
						if dmg_target != null and dmg_target.has_method("apply_damage"):
							dmg_target.apply_damage(speed * 4.5)
				elif (other_layer & (PhysicsLayers.LAYER_BUILDINGS | PhysicsLayers.LAYER_VEHICLES)) != 0:
					drive_velocity *= 0.35
