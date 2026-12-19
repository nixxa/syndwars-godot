extends Node3D

const ANIM_FPS: float = 8.0

var _role: String = "civilian"
var _animations: Dictionary = {}
var _current_anim: String = ""
var _directions: Dictionary = {}
var _camera_ref: Camera3D = null
var _facing_yaw: float = 0.0
var _anim_time: float = 0.0
var _current_dir: int = -1
var _current_frame_idx: int = -1
var _use_3d_proxy: bool = false
var _is_moving: bool = true
var _is_dead: bool = false

var _sprite: Sprite3D = null
var _proxy_mesh: MeshInstance3D = null


func _select_animation(preferred_list: Array) -> void:
	var chosen_name: String = ""
	var chosen_anim: Dictionary = {}
	for preferred in preferred_list:
		var key: String = str(preferred)
		if _animations.has(key):
			var candidate: Dictionary = _animations[key]
			if bool(candidate.get("has_full_8_dirs", false)):
				chosen_name = key
				chosen_anim = candidate
				break
	if chosen_anim.is_empty():
		for preferred in preferred_list:
			var key: String = str(preferred)
			if _animations.has(key):
				chosen_name = key
				chosen_anim = _animations[key]
				break
	if chosen_anim.is_empty() and not _animations.is_empty():
		chosen_name = str(_animations.keys()[0])
		chosen_anim = _animations[chosen_name]
	if chosen_name == _current_anim and not _directions.is_empty():
		return
	_current_anim = chosen_name
	_directions = chosen_anim.get("directions", {})
	_current_dir = -1
	_current_frame_idx = -1


func setup(role: String, sprite_pack: Dictionary, camera_ref: Camera3D, initial_yaw: float = 0.0) -> void:
	_role = role
	_camera_ref = camera_ref
	_facing_yaw = initial_yaw
	_anim_time = randf() * 1.2

	_animations = sprite_pack.get("animations", {})
	_select_animation(["walk_legs", "running", "running_legs", "fall"])

	_sprite = Sprite3D.new()
	_sprite.name = "BillboardSprite"
	_sprite.billboard = BaseMaterial3D.BILLBOARD_FIXED_Y
	_sprite.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	_sprite.pixel_size = 0.085
	_sprite.alpha_cut = SpriteBase3D.ALPHA_CUT_DISCARD
	_sprite.shaded = true
	_sprite.centered = true
	add_child(_sprite)

	_proxy_mesh = MeshInstance3D.new()
	_proxy_mesh.name = "ProxyMesh"
	var cap := CapsuleMesh.new()
	cap.radius = 0.34
	cap.height = 1.65
	_proxy_mesh.mesh = cap
	_proxy_mesh.position = Vector3(0.0, 0.85, 0.0)
	var pmat := StandardMaterial3D.new()
	pmat.albedo_color = _proxy_color_for_role(role)
	pmat.roughness = 0.45
	_proxy_mesh.material_override = pmat
	_proxy_mesh.visible = false
	add_child(_proxy_mesh)

	_update_billboard_frame()


func _proxy_color_for_role(role: String) -> Color:
	match role:
		"agent":
			return Color(0.95, 0.25, 0.22, 1.0)
		"police":
			return Color(0.22, 0.50, 0.96, 1.0)
		"enemy":
			return Color(0.88, 0.68, 0.18, 1.0)
		_:
			return Color(0.68, 0.72, 0.76, 1.0)


func set_use_3d_proxy(enabled: bool) -> void:
	_use_3d_proxy = enabled
	if _sprite != null:
		_sprite.visible = not enabled
	if _proxy_mesh != null:
		_proxy_mesh.visible = enabled


func set_shaded(enabled: bool) -> void:
	if _sprite != null:
		_sprite.shaded = enabled


func set_facing_yaw(yaw_rad: float) -> void:
	_facing_yaw = yaw_rad


func set_moving(moving: bool) -> void:
	if _is_dead:
		return
	if _is_moving == moving and not _directions.is_empty():
		return
	_is_moving = moving
	if moving:
		_select_animation(["running", "walk_legs", "running_legs"])
	else:
		_select_animation(["walk_legs", "running", "running_legs"])
		_anim_time = 0.0
		_current_frame_idx = -1
	_update_billboard_frame()


func set_dead(dead: bool) -> void:
	_is_dead = dead
	if dead:
		_is_moving = false
		_anim_time = 0.0
		_select_animation(["fall"])
		if _sprite != null:
			_sprite.modulate = Color(0.55, 0.55, 0.60, 1.0)
		if _proxy_mesh != null:
			_proxy_mesh.scale = Vector3(1.0, 0.2, 1.0)
			_proxy_mesh.position = Vector3(0.0, 0.18, 0.0)
	else:
		if _sprite != null:
			_sprite.modulate = Color(1.0, 1.0, 1.0, 1.0)
		if _proxy_mesh != null:
			_proxy_mesh.scale = Vector3.ONE
			_proxy_mesh.position = Vector3(0.0, 0.85, 0.0)
		_select_animation(["walk_legs", "running", "running_legs"])
	_update_billboard_frame()


func _process(delta: float) -> void:
	if _use_3d_proxy or _directions.is_empty():
		return
	if _is_moving or _is_dead:
		_anim_time += delta
	_update_billboard_frame()


func _update_billboard_frame() -> void:
	if _sprite == null or _directions.is_empty():
		return

	var dir_idx: int = 0
	if _camera_ref != null and is_inside_tree():
		var to_cam: Vector3 = _camera_ref.global_position - global_position
		var cam_angle: float = atan2(to_cam.x, to_cam.z)
		var rel: float = fposmod(cam_angle - _facing_yaw, TAU)
		dir_idx = int(round(rel / (TAU / 8.0))) % 8

	if not _directions.has(dir_idx):
		dir_idx = int(_directions.keys()[0])

	var frames: Array = _directions.get(dir_idx, [])
	if frames.is_empty():
		return

	var frame_idx: int = 0
	if _is_dead:
		frame_idx = mini(int(floor(_anim_time * ANIM_FPS)), frames.size() - 1)
	elif _is_moving:
		frame_idx = int(floor(_anim_time * ANIM_FPS)) % frames.size()
	if dir_idx == _current_dir and frame_idx == _current_frame_idx:
		return

	_current_dir = dir_idx
	_current_frame_idx = frame_idx

	var frame_dict: Dictionary = frames[frame_idx]
	var tex: Variant = frame_dict.get("texture", null)
	if tex is Texture2D:
		var t2d := tex as Texture2D
		_sprite.texture = t2d
		_sprite.offset = Vector2(0.0, float(t2d.get_height()) * 0.5)
