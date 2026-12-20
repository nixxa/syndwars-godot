extends Node

const INK_OUTLINE_SHADER = preload("res://shaders/ink_outline.gdshader")

var _camera: Camera3D = null
var _outline_quad: MeshInstance3D = null
var _outline_material: ShaderMaterial = null
var _ink_enabled: bool = true


func setup(camera: Camera3D) -> void:
	_camera = camera

	if _outline_material == null:
		_outline_material = ShaderMaterial.new()
		_outline_material.shader = INK_OUTLINE_SHADER

	if _outline_quad != null and is_instance_valid(_outline_quad):
		_outline_quad.queue_free()
		_outline_quad = null

	if DisplayServer.get_name() == "headless":
		return

	var quad := QuadMesh.new()
	quad.size = Vector2(2.0, 2.0)
	quad.flip_faces = true

	_outline_quad = MeshInstance3D.new()
	_outline_quad.name = "InkOutlineQuad"
	_outline_quad.mesh = quad
	_outline_quad.material_override = _outline_material
	_outline_quad.extra_cull_margin = 16384.0
	_outline_quad.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	if _camera != null:
		_camera.add_child(_outline_quad)
	else:
		add_child(_outline_quad)

	_update_quad_visibility()


func _update_quad_visibility() -> void:
	if _outline_quad == null:
		return
	var is_headless := (DisplayServer.get_name() == "headless")
	_outline_quad.visible = _ink_enabled and not is_headless


func set_ink_outline_enabled(enabled: bool) -> void:
	_ink_enabled = enabled
	_update_quad_visibility()


func is_ink_outline_enabled() -> bool:
	return _ink_enabled


func set_ink_strength(val: float) -> void:
	if _outline_material != null:
		_outline_material.set_shader_parameter("ink_strength", clampf(val, 0.0, 1.0))


func get_status_dict() -> Dictionary:
	return {
		"ink_outline_enabled": _ink_enabled,
		"shader_ready": _outline_material != null,
		"quad_ready": _outline_quad != null,
		"headless": DisplayServer.get_name() == "headless",
		"aa": "FXAA",
	}
