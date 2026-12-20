extends RefCounted

const SHADER_NEO_CHARACTER = preload("res://shaders/neo_character.gdshader")
const BuildingLib = preload("res://scripts/modular_building_library.gd")

enum BoneId {
	ROOT = 0,
	PELVIS = 1,
	SPINE = 2,
	HEAD = 3,
	ARM_L = 4,
	ARM_R = 5,
	RIGHT_HAND = 6,
	LEG_L = 7,
	LEG_R = 8,
	COAT_TAIL = 9,
	COUNT = 10,
}

const BONE_NAMES: Array[String] = [
	"Root",
	"Pelvis",
	"Spine",
	"Head",
	"ArmL",
	"ArmR",
	"RightHand",
	"LegL",
	"LegR",
	"CoatTail",
]

const BONE_PARENTS: Array[int] = [
	-1,
	BoneId.ROOT,
	BoneId.PELVIS,
	BoneId.SPINE,
	BoneId.SPINE,
	BoneId.SPINE,
	BoneId.ARM_R,
	BoneId.PELVIS,
	BoneId.PELVIS,
	BoneId.PELVIS,
]

const BONE_REST_POSITIONS: Array[Vector3] = [
	Vector3(0.0, 0.0, 0.0),
	Vector3(0.0, 0.90, 0.0),
	Vector3(0.0, 0.25, 0.0),
	Vector3(0.0, 0.38, 0.0),
	Vector3(-0.24, 0.24, 0.0),
	Vector3(0.24, 0.24, 0.0),
	Vector3(0.0, -0.44, 0.08),
	Vector3(-0.11, -0.05, 0.0),
	Vector3(0.11, -0.05, 0.0),
	Vector3(0.0, -0.05, -0.02),
]

static var _mesh_cache: Dictionary = {}
static var _weapon_mesh_cache: Dictionary = {}
static var _shared_material: ShaderMaterial = null
static var _shared_anim_lib: AnimationLibrary = null


static func get_shared_material() -> ShaderMaterial:
	if _shared_material == null:
		_shared_material = ShaderMaterial.new()
		_shared_material.shader = SHADER_NEO_CHARACTER
	return _shared_material


static func configure_skeleton(skel: Skeleton3D) -> void:
	skel.clear_bones()
	for i in range(BoneId.COUNT):
		skel.add_bone(BONE_NAMES[i])
	for i in range(BoneId.COUNT):
		if BONE_PARENTS[i] >= 0:
			skel.set_bone_parent(i, BONE_PARENTS[i])
		skel.set_bone_rest(i, Transform3D(Basis.IDENTITY, BONE_REST_POSITIONS[i]))
		skel.set_bone_pose_position(i, BONE_REST_POSITIONS[i])
		skel.set_bone_pose_rotation(i, Quaternion.IDENTITY)


class SkinnedAccum:
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var uvs := PackedVector2Array()
	var colors := PackedColorArray()
	var bones := PackedInt32Array()
	var weights := PackedFloat32Array()

	func _push_quad(
		a: Vector3,
		b: Vector3,
		c: Vector3,
		d: Vector3,
		normal: Vector3,
		col: Color,
		bone_idx: int
	) -> void:
		verts.append(a)
		verts.append(b)
		verts.append(c)
		verts.append(a)
		verts.append(c)
		verts.append(d)

		for _i in range(6):
			normals.append(normal)
			colors.append(col)
			bones.append(bone_idx)
			bones.append(0)
			bones.append(0)
			bones.append(0)
			weights.append(1.0)
			weights.append(0.0)
			weights.append(0.0)
			weights.append(0.0)

		uvs.append(Vector2(0.0, 0.0))
		uvs.append(Vector2(1.0, 0.0))
		uvs.append(Vector2(1.0, 1.0))
		uvs.append(Vector2(0.0, 0.0))
		uvs.append(Vector2(1.0, 1.0))
		uvs.append(Vector2(0.0, 1.0))

	func add_box(center: Vector3, size: Vector3, col: Color, bone_idx: int) -> void:
		var hx: float = size.x * 0.5
		var hy: float = size.y * 0.5
		var hz: float = size.z * 0.5
		var x0: float = center.x - hx
		var x1: float = center.x + hx
		var y0: float = center.y - hy
		var y1: float = center.y + hy
		var z0: float = center.z - hz
		var z1: float = center.z + hz

		_push_quad(Vector3(x0, y1, z0), Vector3(x1, y1, z0), Vector3(x1, y1, z1), Vector3(x0, y1, z1), Vector3.UP, col, bone_idx)
		_push_quad(Vector3(x0, y0, z1), Vector3(x1, y0, z1), Vector3(x1, y0, z0), Vector3(x0, y0, z0), Vector3.DOWN, col, bone_idx)
		_push_quad(Vector3(x0, y1, z1), Vector3(x1, y1, z1), Vector3(x1, y0, z1), Vector3(x0, y0, z1), Vector3.BACK, col, bone_idx)
		_push_quad(Vector3(x1, y1, z0), Vector3(x0, y1, z0), Vector3(x0, y0, z0), Vector3(x1, y0, z0), Vector3.FORWARD, col, bone_idx)
		_push_quad(Vector3(x1, y1, z1), Vector3(x1, y1, z0), Vector3(x1, y0, z0), Vector3(x1, y0, z1), Vector3.RIGHT, col, bone_idx)
		_push_quad(Vector3(x0, y1, z0), Vector3(x0, y1, z1), Vector3(x0, y0, z1), Vector3(x0, y0, z0), Vector3.LEFT, col, bone_idx)

	func to_array_mesh() -> ArrayMesh:
		var mesh := ArrayMesh.new()
		var arrays: Array = []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = verts
		arrays[Mesh.ARRAY_NORMAL] = normals
		arrays[Mesh.ARRAY_TEX_UV] = uvs
		arrays[Mesh.ARRAY_COLOR] = colors
		arrays[Mesh.ARRAY_BONES] = bones
		arrays[Mesh.ARRAY_WEIGHTS] = weights
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		return mesh


static func get_role_mesh(role: String) -> ArrayMesh:
	var norm_role: String = role if role in ["agent", "police", "enemy", "civilian"] else "civilian"
	if _mesh_cache.has(norm_role):
		return _mesh_cache[norm_role] as ArrayMesh

	var acc := SkinnedAccum.new()

	var col_boots := Color(0.08, 0.09, 0.11, 1.0)
	var col_skin := Color(0.42, 0.36, 0.33, 1.0)
	var col_cyan := Color(0.157, 0.878, 1.000, 0.1)  # alpha < 0.5 => emissive
	var col_amber := Color(1.000, 0.620, 0.239, 0.1)
	var col_red_beacon := Color(1.000, 0.220, 0.280, 0.1)
	var col_blue_beacon := Color(0.180, 0.620, 1.000, 0.1)

	# Common legs & boots
	var leg_col := Color(0.10, 0.12, 0.15, 1.0)
	if norm_role == "police":
		leg_col = Color(0.11, 0.17, 0.29, 1.0)
	elif norm_role == "enemy":
		leg_col = Color(0.20, 0.19, 0.17, 1.0)
	elif norm_role == "civilian":
		leg_col = Color(0.13, 0.14, 0.16, 1.0)

	acc.add_box(Vector3(-0.11, 0.52, 0.0), Vector3(0.15, 0.68, 0.16), leg_col, BoneId.LEG_L)
	acc.add_box(Vector3(0.11, 0.52, 0.0), Vector3(0.15, 0.68, 0.16), leg_col, BoneId.LEG_R)
	acc.add_box(Vector3(-0.11, 0.10, 0.03), Vector3(0.16, 0.20, 0.24), col_boots, BoneId.LEG_L)
	acc.add_box(Vector3(0.11, 0.10, 0.03), Vector3(0.16, 0.20, 0.24), col_boots, BoneId.LEG_R)

	if norm_role == "agent":
		var coat := Color(0.11, 0.14, 0.18, 1.0)
		var trim := Color(0.17, 0.21, 0.27, 1.0)
		# Pelvis + long flowing trenchcoat skirt
		acc.add_box(Vector3(0.0, 0.92, 0.0), Vector3(0.36, 0.22, 0.24), coat, BoneId.PELVIS)
		acc.add_box(Vector3(0.0, 0.56, -0.05), Vector3(0.42, 0.64, 0.20), coat, BoneId.COAT_TAIL)
		acc.add_box(Vector3(-0.19, 0.56, -0.03), Vector3(0.04, 0.62, 0.18), col_cyan, BoneId.COAT_TAIL)
		acc.add_box(Vector3(0.19, 0.56, -0.03), Vector3(0.04, 0.62, 0.18), col_cyan, BoneId.COAT_TAIL)
		# Torso + upturned collar
		acc.add_box(Vector3(0.0, 1.24, 0.0), Vector3(0.40, 0.44, 0.24), coat, BoneId.SPINE)
		acc.add_box(Vector3(0.0, 1.46, -0.06), Vector3(0.34, 0.14, 0.16), trim, BoneId.SPINE)
		# Arms
		acc.add_box(Vector3(-0.25, 1.18, 0.02), Vector3(0.12, 0.46, 0.13), coat, BoneId.ARM_L)
		acc.add_box(Vector3(0.25, 1.18, 0.04), Vector3(0.12, 0.46, 0.13), coat, BoneId.ARM_R)
		# Head + glowing cyan visor
		acc.add_box(Vector3(0.0, 1.62, 0.0), Vector3(0.24, 0.26, 0.24), trim, BoneId.HEAD)
		acc.add_box(Vector3(0.0, 1.64, 0.12), Vector3(0.20, 0.07, 0.04), col_cyan, BoneId.HEAD)

	elif norm_role == "police":
		var armor := Color(0.12, 0.20, 0.34, 1.0)
		var plate := Color(0.19, 0.30, 0.48, 1.0)
		acc.add_box(Vector3(0.0, 0.92, 0.0), Vector3(0.36, 0.22, 0.24), armor, BoneId.PELVIS)
		acc.add_box(Vector3(0.0, 1.24, 0.0), Vector3(0.42, 0.44, 0.26), armor, BoneId.SPINE)
		acc.add_box(Vector3(0.0, 1.26, 0.14), Vector3(0.30, 0.28, 0.04), plate, BoneId.SPINE)
		# Shoulder beacons
		acc.add_box(Vector3(-0.24, 1.47, 0.0), Vector3(0.08, 0.08, 0.08), col_red_beacon, BoneId.SPINE)
		acc.add_box(Vector3(0.24, 1.47, 0.0), Vector3(0.08, 0.08, 0.08), col_blue_beacon, BoneId.SPINE)
		acc.add_box(Vector3(-0.26, 1.18, 0.02), Vector3(0.13, 0.44, 0.14), armor, BoneId.ARM_L)
		acc.add_box(Vector3(0.26, 1.18, 0.04), Vector3(0.13, 0.44, 0.14), armor, BoneId.ARM_R)
		# Riot helmet + visor shield
		acc.add_box(Vector3(0.0, 1.63, 0.0), Vector3(0.27, 0.28, 0.27), plate, BoneId.HEAD)
		acc.add_box(Vector3(0.0, 1.63, 0.14), Vector3(0.22, 0.09, 0.04), Color(0.60, 0.85, 1.0, 0.1), BoneId.HEAD)

	elif norm_role == "enemy":
		var heavy := Color(0.25, 0.23, 0.21, 1.0)
		var pauldron := Color(0.34, 0.30, 0.26, 1.0)
		acc.add_box(Vector3(0.0, 0.92, 0.0), Vector3(0.40, 0.24, 0.26), heavy, BoneId.PELVIS)
		acc.add_box(Vector3(0.0, 1.25, 0.0), Vector3(0.48, 0.46, 0.30), heavy, BoneId.SPINE)
		# Heavy pauldrons
		acc.add_box(Vector3(-0.29, 1.42, 0.0), Vector3(0.18, 0.18, 0.24), pauldron, BoneId.SPINE)
		acc.add_box(Vector3(0.29, 1.42, 0.0), Vector3(0.18, 0.18, 0.24), pauldron, BoneId.SPINE)
		acc.add_box(Vector3(-0.29, 1.16, 0.02), Vector3(0.15, 0.46, 0.16), heavy, BoneId.ARM_L)
		acc.add_box(Vector3(0.29, 1.16, 0.04), Vector3(0.15, 0.46, 0.16), heavy, BoneId.ARM_R)
		# Heavy helmet + amber visor
		acc.add_box(Vector3(0.0, 1.64, 0.0), Vector3(0.28, 0.28, 0.28), pauldron, BoneId.HEAD)
		acc.add_box(Vector3(0.0, 1.64, 0.14), Vector3(0.22, 0.08, 0.04), col_amber, BoneId.HEAD)

	else:
		# Civilian: understated everyday jacket, zero emissive glow
		var jacket := Color(0.26, 0.29, 0.31, 1.0)
		acc.add_box(Vector3(0.0, 0.92, 0.0), Vector3(0.32, 0.20, 0.22), leg_col, BoneId.PELVIS)
		acc.add_box(Vector3(0.0, 1.22, 0.0), Vector3(0.36, 0.42, 0.22), jacket, BoneId.SPINE)
		acc.add_box(Vector3(-0.23, 1.16, 0.0), Vector3(0.11, 0.42, 0.12), jacket, BoneId.ARM_L)
		acc.add_box(Vector3(0.23, 1.16, 0.0), Vector3(0.11, 0.42, 0.12), jacket, BoneId.ARM_R)
		acc.add_box(Vector3(0.0, 1.59, 0.0), Vector3(0.22, 0.24, 0.22), col_skin, BoneId.HEAD)

	var mesh: ArrayMesh = acc.to_array_mesh()
	_mesh_cache[norm_role] = mesh
	return mesh


static func _add_rot_track(anim: Animation, bone_name: String, times: Array[float], eulers_deg: Array[Vector3]) -> void:
	var idx: int = anim.add_track(Animation.TYPE_ROTATION_3D)
	anim.track_set_path(idx, "Skeleton3D:" + bone_name)
	for i in range(times.size()):
		var e: Vector3 = eulers_deg[i]
		var q := Quaternion.from_euler(Vector3(deg_to_rad(e.x), deg_to_rad(e.y), deg_to_rad(e.z)))
		anim.rotation_track_insert_key(idx, times[i], q)


static func _add_pos_track(anim: Animation, bone_name: String, times: Array[float], positions: Array[Vector3]) -> void:
	var idx: int = anim.add_track(Animation.TYPE_POSITION_3D)
	anim.track_set_path(idx, "Skeleton3D:" + bone_name)
	for i in range(times.size()):
		anim.position_track_insert_key(idx, times[i], positions[i])


static func get_shared_animation_library() -> AnimationLibrary:
	if _shared_anim_lib != null:
		return _shared_anim_lib

	var lib := AnimationLibrary.new()
	var pelvis_rest: Vector3 = BONE_REST_POSITIONS[BoneId.PELVIS]

	# 1. Idle (gentle breathing & coat sway)
	var anim_idle := Animation.new()
	anim_idle.length = 1.6
	anim_idle.loop_mode = Animation.LOOP_LINEAR
	_add_pos_track(anim_idle, "Pelvis", [0.0, 0.8, 1.6], [pelvis_rest, pelvis_rest + Vector3(0.0, 0.02, 0.0), pelvis_rest])
	_add_rot_track(anim_idle, "Spine", [0.0, 0.8, 1.6], [Vector3(2, 0, 0), Vector3(5, 0, 0), Vector3(2, 0, 0)])
	_add_rot_track(anim_idle, "ArmL", [0.0, 0.8, 1.6], [Vector3(4, 0, 4), Vector3(7, 0, 5), Vector3(4, 0, 4)])
	_add_rot_track(anim_idle, "ArmR", [0.0, 0.8, 1.6], [Vector3(-6, 0, -4), Vector3(-9, 0, -5), Vector3(-6, 0, -4)])
	_add_rot_track(anim_idle, "LegL", [0.0, 1.6], [Vector3.ZERO, Vector3.ZERO])
	_add_rot_track(anim_idle, "LegR", [0.0, 1.6], [Vector3.ZERO, Vector3.ZERO])
	_add_rot_track(anim_idle, "CoatTail", [0.0, 0.8, 1.6], [Vector3(4, 0, 0), Vector3(8, 0, 0), Vector3(4, 0, 0)])
	lib.add_animation("Idle", anim_idle)

	# 2. Walk
	var anim_walk := Animation.new()
	anim_walk.length = 0.8
	anim_walk.loop_mode = Animation.LOOP_LINEAR
	_add_pos_track(anim_walk, "Pelvis", [0.0, 0.2, 0.4, 0.6, 0.8], [
		pelvis_rest, pelvis_rest + Vector3(0, 0.03, 0), pelvis_rest, pelvis_rest + Vector3(0, 0.03, 0), pelvis_rest
	])
	_add_rot_track(anim_walk, "Spine", [0.0, 0.4, 0.8], [Vector3(6, -4, 0), Vector3(6, 4, 0), Vector3(6, -4, 0)])
	_add_rot_track(anim_walk, "LegL", [0.0, 0.2, 0.4, 0.6, 0.8], [Vector3(0, 0, 0), Vector3(26, 0, 0), Vector3(0, 0, 0), Vector3(-26, 0, 0), Vector3(0, 0, 0)])
	_add_rot_track(anim_walk, "LegR", [0.0, 0.2, 0.4, 0.6, 0.8], [Vector3(0, 0, 0), Vector3(-26, 0, 0), Vector3(0, 0, 0), Vector3(26, 0, 0), Vector3(0, 0, 0)])
	_add_rot_track(anim_walk, "ArmL", [0.0, 0.2, 0.4, 0.6, 0.8], [Vector3(0, 0, 4), Vector3(-20, 0, 4), Vector3(0, 0, 4), Vector3(20, 0, 4), Vector3(0, 0, 4)])
	_add_rot_track(anim_walk, "ArmR", [0.0, 0.2, 0.4, 0.6, 0.8], [Vector3(0, 0, -4), Vector3(18, 0, -4), Vector3(0, 0, -4), Vector3(-18, 0, -4), Vector3(0, 0, -4)])
	_add_rot_track(anim_walk, "CoatTail", [0.0, 0.4, 0.8], [Vector3(12, 0, 0), Vector3(18, 0, 0), Vector3(12, 0, 0)])
	lib.add_animation("Walk", anim_walk)

	# 3. Run
	var anim_run := Animation.new()
	anim_run.length = 0.56
	anim_run.loop_mode = Animation.LOOP_LINEAR
	_add_pos_track(anim_run, "Pelvis", [0.0, 0.14, 0.28, 0.42, 0.56], [
		pelvis_rest - Vector3(0, 0.03, 0), pelvis_rest + Vector3(0, 0.05, 0), pelvis_rest - Vector3(0, 0.03, 0), pelvis_rest + Vector3(0, 0.05, 0), pelvis_rest - Vector3(0, 0.03, 0)
	])
	_add_rot_track(anim_run, "Spine", [0.0, 0.28, 0.56], [Vector3(14, -7, 0), Vector3(14, 7, 0), Vector3(14, -7, 0)])
	_add_rot_track(anim_run, "LegL", [0.0, 0.14, 0.28, 0.42, 0.56], [Vector3(0, 0, 0), Vector3(44, 0, 0), Vector3(0, 0, 0), Vector3(-42, 0, 0), Vector3(0, 0, 0)])
	_add_rot_track(anim_run, "LegR", [0.0, 0.14, 0.28, 0.42, 0.56], [Vector3(0, 0, 0), Vector3(-42, 0, 0), Vector3(0, 0, 0), Vector3(44, 0, 0), Vector3(0, 0, 0)])
	_add_rot_track(anim_run, "ArmL", [0.0, 0.14, 0.28, 0.42, 0.56], [Vector3(0, 0, 6), Vector3(-38, 0, 6), Vector3(0, 0, 6), Vector3(34, 0, 6), Vector3(0, 0, 6)])
	_add_rot_track(anim_run, "ArmR", [0.0, 0.14, 0.28, 0.42, 0.56], [Vector3(-18, 0, -6), Vector3(14, 0, -6), Vector3(-18, 0, -6), Vector3(-34, 0, -6), Vector3(-18, 0, -6)])
	_add_rot_track(anim_run, "CoatTail", [0.0, 0.28, 0.56], [Vector3(26, 0, 0), Vector3(34, 0, 0), Vector3(26, 0, 0)])
	lib.add_animation("Run", anim_run)

	# 4. Death (collapse backward onto pavement)
	var anim_death := Animation.new()
	anim_death.length = 0.45
	anim_death.loop_mode = Animation.LOOP_NONE
	_add_pos_track(anim_death, "Pelvis", [0.0, 0.22, 0.45], [
		pelvis_rest, Vector3(0.0, 0.52, -0.25), Vector3(0.0, 0.16, -0.55)
	])
	_add_rot_track(anim_death, "Pelvis", [0.0, 0.22, 0.45], [
		Vector3.ZERO, Vector3(-42, 0, 8), Vector3(-86, 0, 12)
	])
	_add_rot_track(anim_death, "Spine", [0.0, 0.45], [Vector3.ZERO, Vector3(-10, 0, 0)])
	_add_rot_track(anim_death, "ArmL", [0.0, 0.45], [Vector3.ZERO, Vector3(-20, 0, 38)])
	_add_rot_track(anim_death, "ArmR", [0.0, 0.45], [Vector3.ZERO, Vector3(-15, 0, -42)])
	_add_rot_track(anim_death, "LegL", [0.0, 0.45], [Vector3.ZERO, Vector3(10, 0, 6)])
	_add_rot_track(anim_death, "LegR", [0.0, 0.45], [Vector3.ZERO, Vector3(14, 0, -8)])
	lib.add_animation("Death", anim_death)

	# 5. Aim (tactical hip-fire ready stance)
	var anim_aim := Animation.new()
	anim_aim.length = 0.8
	anim_aim.loop_mode = Animation.LOOP_LINEAR
	_add_pos_track(anim_aim, "Pelvis", [0.0, 0.4, 0.8], [pelvis_rest, pelvis_rest + Vector3(0, 0.015, 0), pelvis_rest])
	_add_rot_track(anim_aim, "Spine", [0.0, 0.8], [Vector3(8, -10, 0), Vector3(8, -10, 0)])
	_add_rot_track(anim_aim, "ArmL", [0.0, 0.8], [Vector3(-18, 18, 8), Vector3(-18, 18, 8)])
	_add_rot_track(anim_aim, "ArmR", [0.0, 0.8], [Vector3(-22, -6, -4), Vector3(-22, -6, -4)])
	_add_rot_track(anim_aim, "LegL", [0.0, 0.8], [Vector3(-8, 0, 4), Vector3(-8, 0, 4)])
	_add_rot_track(anim_aim, "LegR", [0.0, 0.8], [Vector3(8, 0, -4), Vector3(8, 0, -4)])
	_add_rot_track(anim_aim, "CoatTail", [0.0, 0.4, 0.8], [Vector3(10, 0, 0), Vector3(14, 0, 0), Vector3(10, 0, 0)])
	lib.add_animation("Aim", anim_aim)

	# 6. Shoot (recoil kick)
	var anim_shoot := Animation.new()
	anim_shoot.length = 0.22
	anim_shoot.loop_mode = Animation.LOOP_NONE
	_add_pos_track(anim_shoot, "Pelvis", [0.0, 0.06, 0.22], [pelvis_rest, pelvis_rest - Vector3(0, 0.02, 0.03), pelvis_rest])
	_add_rot_track(anim_shoot, "Spine", [0.0, 0.06, 0.22], [Vector3(8, -10, 0), Vector3(2, -12, 0), Vector3(8, -10, 0)])
	_add_rot_track(anim_shoot, "ArmR", [0.0, 0.06, 0.22], [Vector3(-22, -6, -4), Vector3(-36, -6, -4), Vector3(-22, -6, -4)])
	_add_rot_track(anim_shoot, "ArmL", [0.0, 0.06, 0.22], [Vector3(-18, 18, 8), Vector3(-24, 18, 8), Vector3(-18, 18, 8)])
	_add_rot_track(anim_shoot, "CoatTail", [0.0, 0.08, 0.22], [Vector3(10, 0, 0), Vector3(20, 0, 0), Vector3(10, 0, 0)])
	lib.add_animation("Shoot", anim_shoot)

	# 7. Hit (stagger flinch)
	var anim_hit := Animation.new()
	anim_hit.length = 0.28
	anim_hit.loop_mode = Animation.LOOP_NONE
	_add_pos_track(anim_hit, "Pelvis", [0.0, 0.1, 0.28], [pelvis_rest, pelvis_rest - Vector3(0, 0.04, 0.04), pelvis_rest])
	_add_rot_track(anim_hit, "Spine", [0.0, 0.1, 0.28], [Vector3.ZERO, Vector3(-18, 8, -8), Vector3.ZERO])
	_add_rot_track(anim_hit, "Head", [0.0, 0.1, 0.28], [Vector3.ZERO, Vector3(-22, 12, 0), Vector3.ZERO])
	_add_rot_track(anim_hit, "ArmL", [0.0, 0.1, 0.28], [Vector3(4, 0, 4), Vector3(-12, 0, 26), Vector3(4, 0, 4)])
	_add_rot_track(anim_hit, "ArmR", [0.0, 0.1, 0.28], [Vector3(-6, 0, -4), Vector3(-10, 0, -24), Vector3(-6, 0, -4)])
	lib.add_animation("Hit", anim_hit)

	_shared_anim_lib = lib
	return _shared_anim_lib


static func get_weapon_muzzle_local_offset(weapon_id: String) -> Vector3:
	match weapon_id.to_lower():
		"minigun":
			return Vector3(0.0, -0.02, 0.72)
		"laser":
			return Vector3(0.0, 0.02, 0.68)
		"rocket":
			return Vector3(0.0, 0.08, 0.76)
		_:
			return Vector3(0.0, 0.02, 0.42)


static func get_weapon_mesh(weapon_id: String) -> ArrayMesh:
	var key: String = weapon_id.to_lower()
	if not key in ["uzi", "minigun", "laser", "rocket"]:
		key = "uzi"
	if _weapon_mesh_cache.has(key):
		return _weapon_mesh_cache[key] as ArrayMesh

	var acc := BuildingLib.SurfaceAccum.new()
	var gun_metal := Color(0.16, 0.19, 0.24, 1.0)
	var gun_dark := Color(0.09, 0.10, 0.13, 1.0)
	var gun_trim := Color(0.28, 0.32, 0.38, 1.0)
	var glow_cyan := Color(0.157, 0.878, 1.000, 0.1)
	var glow_amber := Color(1.000, 0.620, 0.239, 0.1)
	var glow_crimson := Color(1.000, 0.208, 0.208, 0.1)

	if key == "minigun":
		# Heavy rotary barrel cluster + ammo drum + top handle
		acc.add_box(Vector3(0.0, -0.04, 0.12), Vector3(0.22, 0.20, 0.32), gun_dark)
		acc.add_box(Vector3(0.0, 0.09, 0.10), Vector3(0.08, 0.08, 0.20), gun_trim)
		acc.add_box(Vector3(0.0, -0.14, 0.14), Vector3(0.26, 0.18, 0.24), gun_metal)
		# 4 rotary barrels
		for bx in [-0.045, 0.045]:
			for by in [-0.065, 0.015]:
				acc.add_box(Vector3(bx, by, 0.48), Vector3(0.045, 0.045, 0.46), gun_trim)
		acc.add_box(Vector3(0.0, -0.025, 0.60), Vector3(0.14, 0.14, 0.06), glow_amber)

	elif key == "laser":
		# Cyberpunk energy rifle with plasma core coils
		acc.add_box(Vector3(0.0, 0.02, 0.18), Vector3(0.10, 0.14, 0.42), gun_metal)
		acc.add_box(Vector3(0.0, -0.06, 0.02), Vector3(0.07, 0.14, 0.09), gun_dark)
		acc.add_box(Vector3(0.0, 0.03, 0.50), Vector3(0.07, 0.08, 0.36), gun_trim)
		acc.add_box(Vector3(0.0, 0.04, 0.34), Vector3(0.12, 0.09, 0.16), glow_crimson)
		acc.add_box(Vector3(0.0, 0.07, 0.18), Vector3(0.06, 0.04, 0.10), glow_cyan)

	elif key == "rocket":
		# Shoulder-style heavy launcher tube
		acc.add_box(Vector3(0.0, 0.08, 0.18), Vector3(0.18, 0.18, 0.88), gun_metal)
		acc.add_box(Vector3(0.0, 0.08, -0.26), Vector3(0.22, 0.22, 0.08), gun_dark)
		acc.add_box(Vector3(0.0, 0.08, 0.64), Vector3(0.21, 0.21, 0.10), gun_trim)
		acc.add_box(Vector3(0.0, -0.04, 0.06), Vector3(0.08, 0.14, 0.10), gun_dark)
		acc.add_box(Vector3(0.09, 0.14, 0.32), Vector3(0.06, 0.07, 0.12), glow_amber)

	else:
		# Compact Uzi SMG with vertical magazine & suppressor
		acc.add_box(Vector3(0.0, 0.02, 0.10), Vector3(0.08, 0.11, 0.28), gun_metal)
		acc.add_box(Vector3(0.0, -0.08, 0.06), Vector3(0.06, 0.16, 0.07), gun_dark)
		acc.add_box(Vector3(0.0, 0.03, 0.32), Vector3(0.05, 0.05, 0.20), gun_trim)
		acc.add_box(Vector3(0.0, 0.08, 0.12), Vector3(0.04, 0.03, 0.06), glow_cyan)

	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = acc.verts
	arrays[Mesh.ARRAY_NORMAL] = acc.normals
	arrays[Mesh.ARRAY_TEX_UV] = acc.uvs
	arrays[Mesh.ARRAY_COLOR] = acc.colors

	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	_weapon_mesh_cache[key] = mesh
	return mesh
