extends RefCounted

const BuildingLib = preload("res://scripts/modular_building_library.gd")

static var _mesh_cache: Dictionary = {}


static func classify_vehicle_archetype(_sub_type: int, start_frame: int) -> String:
	# Maps VehicleObjectModel (start_frame in CxxxLxxx.DAT) to 3D Neo Cyberpunk archetypes
	if start_frame == 8 or start_frame == 9:
		return "police"
	if start_frame in [4, 6, 7, 10, 11, 12, 13, 18, 23, 29, 31]:
		return "armored_van"
	return "sedan"


static func get_vehicle_collision_extents(archetype: String) -> Vector3:
	match archetype:
		"police":
			return Vector3(2.05, 1.55, 4.6)
		"armored_van":
			return Vector3(2.25, 2.15, 5.4)
		_:
			return Vector3(2.0, 1.45, 4.4)


static func _add_wheels(
	acc: BuildingLib.SurfaceAccum,
	half_track_x: float,
	wheel_z: float,
	radius: float,
	width: float
) -> void:
	var tire_col := Color(0.06, 0.07, 0.09, 1.0)
	var hub_col := Color(0.32, 0.36, 0.42, 1.0)
	var d: float = radius * 2.0
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			var wx: float = sx * half_track_x
			var wz: float = sz * wheel_z
			acc.add_box(Vector3(wx, radius, wz), Vector3(width, d, d), tire_col, true)
			acc.add_box(Vector3(wx + sx * (width * 0.46), radius, wz), Vector3(0.04, d * 0.55, d * 0.55), hub_col)


static func get_vehicle_mesh(archetype: String) -> ArrayMesh:
	var key: String = archetype if archetype in ["sedan", "police", "armored_van"] else "sedan"
	if _mesh_cache.has(key):
		return _mesh_cache[key] as ArrayMesh

	var acc := BuildingLib.SurfaceAccum.new()

	var col_glass := Color(0.06, 0.10, 0.16, 1.0)
	var col_bumper := Color(0.10, 0.12, 0.15, 1.0)
	var col_headlight := Color(1.00, 0.92, 0.72, 0.1) # alpha < 0.5 => emissive
	var col_taillight := Color(1.00, 0.18, 0.22, 0.1)
	var col_amber := Color(1.00, 0.62, 0.24, 0.1)
	var col_red := Color(1.00, 0.20, 0.25, 0.1)
	var col_blue := Color(0.18, 0.72, 1.00, 0.1)

	if key == "police":
		var navy := Color(0.11, 0.18, 0.32, 1.0)
		var white_door := Color(0.72, 0.78, 0.86, 1.0)
		_add_wheels(acc, 0.94, 1.38, 0.36, 0.28)
		# Cruiser chassis + white side door band
		acc.add_box(Vector3(0.0, 0.58, 0.0), Vector3(1.94, 0.54, 4.45), navy, true)
		acc.add_box(Vector3(0.0, 0.62, 0.0), Vector3(1.98, 0.38, 1.75), white_door)
		# Cabin
		acc.add_box(Vector3(0.0, 1.08, -0.15), Vector3(1.62, 0.50, 2.15), navy)
		acc.add_box(Vector3(0.0, 1.08, 0.94), Vector3(1.48, 0.38, 0.06), col_glass)
		acc.add_box(Vector3(0.0, 1.08, -1.24), Vector3(1.44, 0.34, 0.06), col_glass)
		# Front bullbar
		acc.add_box(Vector3(0.0, 0.52, 2.30), Vector3(1.65, 0.36, 0.14), col_bumper)
		# Red/blue rooftop lightbar
		acc.add_box(Vector3(0.0, 1.36, -0.05), Vector3(1.18, 0.07, 0.24), col_bumper)
		acc.add_box(Vector3(-0.34, 1.41, -0.05), Vector3(0.46, 0.09, 0.20), col_red)
		acc.add_box(Vector3(0.34, 1.41, -0.05), Vector3(0.46, 0.09, 0.20), col_blue)
		# Headlights (+Z) & Taillights (-Z)
		acc.add_box(Vector3(-0.68, 0.64, 2.24), Vector3(0.34, 0.12, 0.05), col_headlight)
		acc.add_box(Vector3(0.68, 0.64, 2.24), Vector3(0.34, 0.12, 0.05), col_headlight)
		acc.add_box(Vector3(0.0, 0.68, -2.24), Vector3(1.66, 0.12, 0.05), col_taillight)

	elif key == "armored_van":
		var hull := Color(0.20, 0.23, 0.28, 1.0)
		var plate := Color(0.28, 0.32, 0.38, 1.0)
		_add_wheels(acc, 1.04, 1.68, 0.44, 0.34)
		# Heavy armored van hull + side ribs
		acc.add_box(Vector3(0.0, 1.08, -0.05), Vector3(2.14, 1.38, 5.20), hull, true)
		acc.add_box(Vector3(0.0, 0.68, 0.0), Vector3(2.22, 0.42, 5.32), col_bumper)
		acc.add_box(Vector3(0.0, 1.15, -0.35), Vector3(2.20, 0.85, 3.30), plate)
		# Recessed slit windshield + roof comms/AC unit
		acc.add_box(Vector3(0.0, 1.42, 2.56), Vector3(1.74, 0.34, 0.06), col_glass)
		acc.add_box(Vector3(0.0, 1.88, -0.55), Vector3(1.30, 0.24, 1.80), plate)
		# Amber roof clearance lights + headlights + taillights
		acc.add_box(Vector3(-0.78, 1.82, 2.52), Vector3(0.22, 0.08, 0.08), col_amber)
		acc.add_box(Vector3(0.78, 1.82, 2.52), Vector3(0.22, 0.08, 0.08), col_amber)
		acc.add_box(Vector3(-0.74, 0.72, 2.66), Vector3(0.36, 0.14, 0.05), col_headlight)
		acc.add_box(Vector3(0.74, 0.72, 2.66), Vector3(0.36, 0.14, 0.05), col_headlight)
		acc.add_box(Vector3(-0.74, 0.82, -2.66), Vector3(0.32, 0.18, 0.05), col_taillight)
		acc.add_box(Vector3(0.74, 0.82, -2.66), Vector3(0.32, 0.18, 0.05), col_taillight)

	else:
		# Cyberpunk wedge sedan
		var body := Color(0.16, 0.19, 0.24, 1.0)
		var trim := Color(0.24, 0.28, 0.35, 1.0)
		_add_wheels(acc, 0.90, 1.32, 0.35, 0.26)
		# Lower wedge body + bumpers
		acc.add_box(Vector3(0.0, 0.56, 0.0), Vector3(1.88, 0.48, 4.30), body, true)
		acc.add_box(Vector3(0.0, 0.42, 0.0), Vector3(1.94, 0.20, 4.40), col_bumper)
		# Angular cabin + windshields + rear spoiler
		acc.add_box(Vector3(0.0, 1.02, -0.18), Vector3(1.54, 0.46, 2.05), trim)
		acc.add_box(Vector3(0.0, 1.02, 0.86), Vector3(1.40, 0.34, 0.06), col_glass)
		acc.add_box(Vector3(0.0, 1.02, -1.22), Vector3(1.36, 0.30, 0.06), col_glass)
		acc.add_box(Vector3(0.0, 0.92, -2.02), Vector3(1.74, 0.08, 0.24), trim)
		# Headlights (+Z) & full-width crimson taillight strip (-Z)
		acc.add_box(Vector3(-0.66, 0.62, 2.16), Vector3(0.36, 0.10, 0.05), col_headlight)
		acc.add_box(Vector3(0.66, 0.62, 2.16), Vector3(0.36, 0.10, 0.05), col_headlight)
		acc.add_box(Vector3(0.0, 0.64, -2.16), Vector3(1.68, 0.10, 0.05), col_taillight)

	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = acc.verts
	arrays[Mesh.ARRAY_NORMAL] = acc.normals
	arrays[Mesh.ARRAY_TEX_UV] = acc.uvs
	arrays[Mesh.ARRAY_COLOR] = acc.colors

	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	_mesh_cache[key] = mesh
	return mesh
