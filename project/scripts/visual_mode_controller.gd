extends Node

var _shadows_enabled: bool = true
var _ink_user_enabled: bool = true

var _atmosphere: Node3D = null
var _sun_light: DirectionalLight3D = null
var _navigation_root: Node3D = null
var _render_pipeline: Node = null


func setup(
	atmosphere_node: Node3D,
	sun_node: DirectionalLight3D,
	nav_node: Node3D = null,
	render_pipeline_node: Node = null
) -> void:
	_atmosphere = atmosphere_node
	_sun_light = sun_node
	_navigation_root = nav_node
	_render_pipeline = render_pipeline_node

	if _sun_light != null:
		_sun_light.shadow_enabled = _shadows_enabled
	if _render_pipeline != null:
		_render_pipeline.set_ink_outline_enabled(_ink_user_enabled)


func get_hud_line() -> String:
	var ink_str := "ON" if (_render_pipeline != null and bool(_render_pipeline.is_ink_outline_enabled())) else "OFF"
	var r_str := "ON" if (_atmosphere == null or bool(_atmosphere.is_rain_enabled())) else "OFF"
	var l_str := "ON" if (_atmosphere == null or bool(_atmosphere.is_lights_enabled())) else "OFF"
	var s_str := "ON" if _shadows_enabled else "OFF"
	var g_str := "ON" if (_atmosphere == null or bool(_atmosphere.is_glow_enabled())) else "OFF"
	var n_str := "ON" if (_navigation_root != null and bool(_navigation_root.is_debug_visible())) else "OFF"
	return "Neo Cyberpunk | [5]Ink:%s [6]Rain:%s [7]Lights:%s [8]Shadows:%s [9]Glow:%s [0]Nav:%s [F5]Prof" % [
		ink_str, r_str, l_str, s_str, g_str, n_str
	]


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey:
		var ke := event as InputEventKey
		if ke.pressed and not ke.echo:
			if ke.keycode == KEY_5:
				_ink_user_enabled = not _ink_user_enabled
				if _render_pipeline != null:
					_render_pipeline.set_ink_outline_enabled(_ink_user_enabled)
			elif ke.keycode == KEY_6 and _atmosphere != null:
				_atmosphere.set_rain_enabled(not bool(_atmosphere.is_rain_enabled()))
			elif ke.keycode == KEY_7 and _atmosphere != null:
				_atmosphere.set_lights_enabled(not bool(_atmosphere.is_lights_enabled()))
			elif ke.keycode == KEY_8:
				_shadows_enabled = not _shadows_enabled
				if _sun_light != null:
					_sun_light.shadow_enabled = _shadows_enabled
			elif ke.keycode == KEY_9 and _atmosphere != null:
				_atmosphere.set_glow_enabled(not bool(_atmosphere.is_glow_enabled()))
			elif ke.keycode == KEY_0 and _navigation_root != null:
				_navigation_root.set_debug_visible(not bool(_navigation_root.is_debug_visible()))
