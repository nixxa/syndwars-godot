extends Node3D

const PhysicsLayers = preload("res://scripts/physics_layers.gd")

@export var world_size_m: float = 512.0
@export var min_zoom: float = 12.0
@export var max_zoom: float = 220.0
@export var zoom_step: float = 1.15
@export var min_pitch_deg: float = 22.0
@export var max_pitch_deg: float = 78.0
@export var pan_speed_factor: float = 0.85
@export var yaw_key_speed_deg: float = 90.0
@export var pitch_key_speed_deg: float = 60.0
@export var mouse_orbit_sensitivity: float = 0.28
@export var smooth_speed: float = 14.0

@onready var pitch_pivot: Node3D = $PitchPivot
@onready var camera: Camera3D = $PitchPivot/WorldCamera

var target_pos: Vector3 = Vector3(256.0, 0.0, 256.0)
var target_yaw_deg: float = 45.0
var target_pitch_deg: float = 48.0
var target_zoom: float = 72.0

var _current_yaw_deg: float = 45.0
var _current_pitch_deg: float = 48.0
var _current_zoom: float = 72.0

var _dragging_orbit: bool = false
var _dragging_pan: bool = false
var _cursor_marker: MeshInstance3D = null

var last_cursor_hit: Dictionary = {
	"hit": false,
	"position": Vector3.ZERO,
	"normal": Vector3.UP,
	"collider_name": "",
	"tile": Vector2i(-1, -1),
}


func _ready() -> void:
	_setup_cursor_marker()
	_apply_transform_immediate()


func _setup_cursor_marker() -> void:
	if DisplayServer.get_name() == "headless":
		return
	_cursor_marker = MeshInstance3D.new()
	_cursor_marker.name = "CursorMarker"
	var ring := CylinderMesh.new()
	ring.top_radius = 1.1
	ring.bottom_radius = 1.1
	ring.height = 0.12
	ring.radial_segments = 20
	_cursor_marker.mesh = ring

	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(0.15, 0.95, 1.0, 0.85)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_cursor_marker.material_override = mat
	_cursor_marker.top_level = true
	_cursor_marker.visible = false
	add_child(_cursor_marker)


func focus_on(world_pos: Vector3, yaw_deg: float = 45.0, pitch_deg: float = 48.0, zoom: float = 72.0) -> void:
	target_pos = _clamp_world_pos(world_pos)
	target_yaw_deg = yaw_deg
	target_pitch_deg = clampf(pitch_deg, min_pitch_deg, max_pitch_deg)
	target_zoom = clampf(zoom, min_zoom, max_zoom)
	_current_yaw_deg = target_yaw_deg
	_current_pitch_deg = target_pitch_deg
	_current_zoom = target_zoom
	position = target_pos
	_apply_transform_immediate()


func _clamp_world_pos(pos: Vector3) -> Vector3:
	return Vector3(
		clampf(pos.x, 0.0, world_size_m),
		clampf(pos.y, -32.0, 64.0),
		clampf(pos.z, 0.0, world_size_m)
	)


func _apply_transform_immediate() -> void:
	rotation.y = deg_to_rad(_current_yaw_deg)
	if pitch_pivot != null:
		pitch_pivot.rotation.x = deg_to_rad(-_current_pitch_deg)
	if camera != null:
		camera.position = Vector3(0.0, 0.0, _current_zoom)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_RIGHT:
			if mb.shift_pressed:
				_dragging_pan = mb.pressed
				if not mb.pressed:
					_dragging_orbit = false
			else:
				_dragging_orbit = mb.pressed
				if not mb.pressed:
					_dragging_pan = false
		elif mb.button_index == MOUSE_BUTTON_MIDDLE:
			_dragging_pan = mb.pressed
		elif mb.pressed and mb.button_index == MOUSE_BUTTON_WHEEL_UP:
			target_zoom = clampf(target_zoom / zoom_step, min_zoom, max_zoom)
		elif mb.pressed and mb.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			target_zoom = clampf(target_zoom * zoom_step, min_zoom, max_zoom)
	elif event is InputEventMouseMotion:
		var mm := event as InputEventMouseMotion
		if _dragging_orbit:
			target_yaw_deg -= mm.relative.x * mouse_orbit_sensitivity
			target_pitch_deg = clampf(
				target_pitch_deg + mm.relative.y * mouse_orbit_sensitivity,
				min_pitch_deg,
				max_pitch_deg
			)
		elif _dragging_pan:
			var yaw_rad := deg_to_rad(_current_yaw_deg)
			var right_dir := Vector3(cos(yaw_rad), 0.0, -sin(yaw_rad))
			var forward_dir := Vector3(-sin(yaw_rad), 0.0, -cos(yaw_rad))
			var pan_scale := _current_zoom * 0.0022
			target_pos -= right_dir * mm.relative.x * pan_scale
			target_pos += forward_dir * mm.relative.y * pan_scale
			target_pos = _clamp_world_pos(target_pos)
	elif event is InputEventKey:
		var ke := event as InputEventKey
		if ke.pressed and not ke.echo:
			if ke.keycode == KEY_EQUAL or ke.keycode == KEY_KP_ADD:
				target_zoom = clampf(target_zoom / zoom_step, min_zoom, max_zoom)
			elif ke.keycode == KEY_MINUS or ke.keycode == KEY_KP_SUBTRACT:
				target_zoom = clampf(target_zoom * zoom_step, min_zoom, max_zoom)


func _process(delta: float) -> void:
	var pan_input := Vector2.ZERO
	if Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT):
		pan_input.x -= 1.0
	if Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT):
		pan_input.x += 1.0
	if Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP):
		pan_input.y += 1.0
	if Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN):
		pan_input.y -= 1.0

	if pan_input.length_squared() > 0.0:
		pan_input = pan_input.normalized()
		var yaw_rad := deg_to_rad(_current_yaw_deg)
		var right_dir := Vector3(cos(yaw_rad), 0.0, -sin(yaw_rad))
		var forward_dir := Vector3(-sin(yaw_rad), 0.0, -cos(yaw_rad))
		var pan_speed := _current_zoom * pan_speed_factor
		target_pos += (right_dir * pan_input.x + forward_dir * pan_input.y) * pan_speed * delta
		target_pos = _clamp_world_pos(target_pos)

	if Input.is_key_pressed(KEY_Q):
		target_yaw_deg += yaw_key_speed_deg * delta
	if Input.is_key_pressed(KEY_E):
		target_yaw_deg -= yaw_key_speed_deg * delta
	if Input.is_key_pressed(KEY_R):
		target_pitch_deg = clampf(target_pitch_deg + pitch_key_speed_deg * delta, min_pitch_deg, max_pitch_deg)
	if Input.is_key_pressed(KEY_F):
		target_pitch_deg = clampf(target_pitch_deg - pitch_key_speed_deg * delta, min_pitch_deg, max_pitch_deg)

	var t := 1.0 - exp(-smooth_speed * delta)
	position = position.lerp(target_pos, t)
	_current_yaw_deg = lerpf(_current_yaw_deg, target_yaw_deg, t)
	_current_pitch_deg = lerpf(_current_pitch_deg, target_pitch_deg, t)
	_current_zoom = lerpf(_current_zoom, target_zoom, t)
	_apply_transform_immediate()


func _physics_process(_delta: float) -> void:
	if DisplayServer.get_name() == "headless":
		return
	last_cursor_hit = raycast_under_cursor()
	if _cursor_marker != null:
		if bool(last_cursor_hit.get("hit", false)):
			_cursor_marker.visible = true
			_cursor_marker.global_position = (last_cursor_hit["position"] as Vector3) + Vector3(0.0, 0.08, 0.0)
		else:
			_cursor_marker.visible = false


func raycast_screen_point(screen_pos: Vector2, max_distance: float = 1500.0) -> Dictionary:
	var miss := {
		"hit": false,
		"position": Vector3.ZERO,
		"normal": Vector3.UP,
		"collider_name": "",
		"tile": Vector2i(-1, -1),
	}
	if camera == null or not is_inside_tree():
		return miss
	var world := get_world_3d()
	if world == null:
		return miss
	var space_state := world.direct_space_state
	if space_state == null:
		return miss

	var ray_origin := camera.project_ray_origin(screen_pos)
	var ray_dir := camera.project_ray_normal(screen_pos)
	var query := PhysicsRayQueryParameters3D.create(ray_origin, ray_origin + ray_dir * max_distance)
	query.collision_mask = PhysicsLayers.MASK_CURSOR_RAY
	var hit := space_state.intersect_ray(query)
	if hit.is_empty():
		return miss

	var hit_pos: Vector3 = hit.get("position", Vector3.ZERO)
	var collider: Object = hit.get("collider", null)
	var collider_name := ""
	if collider is Node:
		collider_name = (collider as Node).name

	return {
		"hit": true,
		"position": hit_pos,
		"normal": hit.get("normal", Vector3.UP),
		"collider_name": collider_name,
		"tile": Vector2i(int(floor(hit_pos.x / 4.0)), int(floor(hit_pos.z / 4.0))),
	}


func raycast_under_cursor() -> Dictionary:
	var vp := get_viewport()
	if vp == null:
		return {"hit": false, "position": Vector3.ZERO, "normal": Vector3.UP, "collider_name": "", "tile": Vector2i(-1, -1)}
	return raycast_screen_point(vp.get_mouse_position())


func get_camera_status() -> String:
	var hit_str := "none"
	if bool(last_cursor_hit.get("hit", false)):
		var tile: Vector2i = last_cursor_hit.get("tile", Vector2i(-1, -1))
		var pos: Vector3 = last_cursor_hit.get("position", Vector3.ZERO)
		hit_str = "tile=(%d,%d) @ (%.1f,%.1f,%.1f)" % [tile.x, tile.y, pos.x, pos.y, pos.z]
	return "Cam focus=(%.1f,%.1f) yaw=%.1f pitch=%.1f zoom=%.1f | Cursor: %s" % [
		target_pos.x,
		target_pos.z,
		_current_yaw_deg,
		_current_pitch_deg,
		_current_zoom,
		hit_str,
	]
