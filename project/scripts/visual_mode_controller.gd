extends Node

enum VisualMode {
	PURE_RETRO = 0,
	RETRO_MODERN_LIGHT = 1,
	HYBRID_3D_PROXY = 2,
}

var current_mode: int = VisualMode.RETRO_MODERN_LIGHT
var _shadows_enabled: bool = true

var _atmosphere: Node3D = null
var _sun_light: DirectionalLight3D = null
var _entities_root: Node3D = null
var _terrain_materials: Array = []
var _building_materials: Array = []
var _vehicle_materials: Array = []
var _navigation_root: Node3D = null
var _squad_controller: Node3D = null


func setup(
	atmosphere_node: Node3D,
	sun_node: DirectionalLight3D,
	entities_node: Node3D,
	terrain_mats: Array,
	building_mats: Array,
	vehicle_mats: Array = [],
	nav_node: Node3D = null,
	squad_node: Node3D = null
) -> void:
	_atmosphere = atmosphere_node
	_sun_light = sun_node
	_entities_root = entities_node
	_terrain_materials = terrain_mats
	_building_materials = building_mats
	_vehicle_materials = vehicle_mats
	_navigation_root = nav_node
	_squad_controller = squad_node
	set_mode(VisualMode.RETRO_MODERN_LIGHT, false)


func _apply_material_group(
	mats: Array,
	unshaded_retro: bool,
	use_linear_filter: bool,
	shading_mode: BaseMaterial3D.ShadingMode,
	tex_filter: BaseMaterial3D.TextureFilter,
	roughness: float,
	emission_enabled: bool,
	emission_energy: float
) -> void:
	for item in mats:
		if item is ShaderMaterial:
			var smat := item as ShaderMaterial
			smat.set_shader_parameter("unshaded_retro", unshaded_retro)
			smat.set_shader_parameter("use_linear_filter", use_linear_filter)
			smat.set_shader_parameter("emission_enabled", emission_enabled)
		elif item is StandardMaterial3D:
			var mat := item as StandardMaterial3D
			mat.shading_mode = shading_mode
			mat.texture_filter = tex_filter
			mat.roughness = roughness
			if mat.emission_texture != null:
				mat.emission_enabled = emission_enabled
				mat.emission_energy_multiplier = emission_energy
			else:
				mat.emission_enabled = false


func set_mode(mode: int, log_switch: bool = true) -> void:
	current_mode = clampi(mode, VisualMode.PURE_RETRO, VisualMode.HYBRID_3D_PROXY)

	var modern_atmo: bool = (current_mode != VisualMode.PURE_RETRO)
	var use_proxy: bool = (current_mode == VisualMode.HYBRID_3D_PROXY)
	var sprites_shaded: bool = (current_mode != VisualMode.PURE_RETRO)

	var unshaded_retro: bool = (current_mode == VisualMode.PURE_RETRO)
	var use_linear_filter: bool = (current_mode == VisualMode.HYBRID_3D_PROXY)

	var shading: BaseMaterial3D.ShadingMode = (
		BaseMaterial3D.SHADING_MODE_UNSHADED
		if unshaded_retro
		else BaseMaterial3D.SHADING_MODE_PER_PIXEL
	)
	var tex_filter: BaseMaterial3D.TextureFilter = (
		BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
		if use_linear_filter
		else BaseMaterial3D.TEXTURE_FILTER_NEAREST
	)

	var terrain_rough: float = 0.84 if current_mode == VisualMode.RETRO_MODERN_LIGHT else 0.78
	var building_rough: float = 0.82 if current_mode == VisualMode.RETRO_MODERN_LIGHT else 0.76

	if _atmosphere != null:
		_atmosphere.set_modern_atmosphere(modern_atmo)
	if _sun_light != null:
		_sun_light.shadow_enabled = modern_atmo and _shadows_enabled
		_sun_light.light_energy = 0.42 if modern_atmo else 0.0

	_apply_material_group(_terrain_materials, unshaded_retro, use_linear_filter, shading, tex_filter, terrain_rough, modern_atmo, 1.6)
	_apply_material_group(_building_materials, unshaded_retro, use_linear_filter, shading, tex_filter, building_rough, modern_atmo, 1.6)
	_apply_material_group(_vehicle_materials, unshaded_retro, use_linear_filter, shading, tex_filter, 0.36, modern_atmo, 1.4)

	if _entities_root != null:
		_entities_root.set_proxy_3d_mode(use_proxy)
		_entities_root.set_sprites_shaded(sprites_shaded)
	if _squad_controller != null:
		_squad_controller.set_proxy_3d_mode(use_proxy)
		_squad_controller.set_sprites_shaded(sprites_shaded)

	if log_switch:
		print("[SW] VisualMode switched -> ", get_mode_name())


func cycle_mode() -> void:
	set_mode((current_mode + 1) % 3)


func get_mode_name() -> String:
	match current_mode:
		VisualMode.PURE_RETRO:
			return "Pure Retro"
		VisualMode.RETRO_MODERN_LIGHT:
			return "Retro + Modern Lighting"
		VisualMode.HYBRID_3D_PROXY:
			return "Hybrid 3D Proxy + Filtered Textures"
		_:
			return "Unknown"


func get_hud_line() -> String:
	var r_str := "ON" if (_atmosphere == null or bool(_atmosphere.is_rain_enabled())) else "OFF"
	var l_str := "ON" if (_atmosphere == null or bool(_atmosphere.is_lights_enabled())) else "OFF"
	var s_str := "ON" if _shadows_enabled else "OFF"
	var g_str := "ON" if (_atmosphere == null or bool(_atmosphere.is_glow_enabled())) else "OFF"
	var n_str := "ON" if (_navigation_root != null and bool(_navigation_root.is_debug_visible())) else "OFF"
	return "VisualMode [F1/F2/F3/V]: %s | [6]Rain:%s [7]Lights:%s [8]Shadows:%s [9]Glow:%s [0]Nav:%s" % [
		get_mode_name(), r_str, l_str, s_str, g_str, n_str
	]


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey:
		var ke := event as InputEventKey
		if ke.pressed and not ke.echo:
			if ke.keycode == KEY_F1:
				set_mode(VisualMode.PURE_RETRO)
			elif ke.keycode == KEY_F2:
				set_mode(VisualMode.RETRO_MODERN_LIGHT)
			elif ke.keycode == KEY_F3:
				set_mode(VisualMode.HYBRID_3D_PROXY)
			elif ke.keycode == KEY_V:
				cycle_mode()
			elif ke.keycode == KEY_6 and _atmosphere != null:
				_atmosphere.set_rain_enabled(not bool(_atmosphere.is_rain_enabled()))
			elif ke.keycode == KEY_7 and _atmosphere != null:
				_atmosphere.set_lights_enabled(not bool(_atmosphere.is_lights_enabled()))
			elif ke.keycode == KEY_8:
				_shadows_enabled = not _shadows_enabled
				if _sun_light != null:
					_sun_light.shadow_enabled = (current_mode != VisualMode.PURE_RETRO) and _shadows_enabled
			elif ke.keycode == KEY_9 and _atmosphere != null:
				_atmosphere.set_glow_enabled(not bool(_atmosphere.is_glow_enabled()))
			elif ke.keycode == KEY_0 and _navigation_root != null:
				_navigation_root.set_debug_visible(not bool(_navigation_root.is_debug_visible()))
