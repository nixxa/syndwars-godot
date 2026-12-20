extends Control

const BUFFER_SIZE: int = 120
const REFRESH_INTERVAL_SEC: float = 0.25

var _frame_times_ms: PackedFloat32Array = PackedFloat32Array()
var _buf_pos: int = 0
var _buf_count: int = 0
var _refresh_timer: float = 0.0

var _panel: PanelContainer = null
var _label: Label = null
var _profiler_visible: bool = true


func _ready() -> void:
	_frame_times_ms.resize(BUFFER_SIZE)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_TOP_RIGHT)
	offset_left = -336.0
	offset_top = 16.0
	offset_right = -16.0
	offset_bottom = 190.0

	_build_ui()
	_update_display()


func _build_ui() -> void:
	_panel = PanelContainer.new()
	_panel.name = "ProfilerPanel"
	_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel.set_anchors_preset(Control.PRESET_FULL_RECT)

	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.03, 0.05, 0.09, 0.82)
	style.border_color = Color(0.16, 0.88, 1.0, 0.85)
	style.set_border_width_all(1)
	style.set_corner_radius_all(2)
	style.content_margin_left = 10.0
	style.content_margin_right = 10.0
	style.content_margin_top = 8.0
	style.content_margin_bottom = 8.0
	_panel.add_theme_stylebox_override("panel", style)

	_label = Label.new()
	_label.name = "ProfilerLabel"
	_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_label.add_theme_color_override("font_color", Color(0.76, 0.96, 1.0, 1.0))
	_label.add_theme_font_size_override("font_size", 13)
	_label.text = "PROFILER [F5]"

	_panel.add_child(_label)
	add_child(_panel)
	_panel.visible = _profiler_visible


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey:
		var ke := event as InputEventKey
		if ke.pressed and not ke.echo and ke.keycode == KEY_F5:
			set_profiler_visible(not _profiler_visible)


func set_profiler_visible(vis: bool) -> void:
	_profiler_visible = vis
	if _panel != null:
		_panel.visible = _profiler_visible


func is_profiler_visible() -> bool:
	return _profiler_visible


func _process(delta: float) -> void:
	if DisplayServer.get_name() == "headless":
		return
	var dt_ms: float = maxf(delta * 1000.0, 0.01)
	if _frame_times_ms.size() == BUFFER_SIZE:
		_frame_times_ms[_buf_pos] = dt_ms
		_buf_pos = (_buf_pos + 1) % BUFFER_SIZE
		if _buf_count < BUFFER_SIZE:
			_buf_count += 1

	_refresh_timer += delta
	if _refresh_timer >= REFRESH_INTERVAL_SEC:
		_refresh_timer = 0.0
		if _profiler_visible:
			_update_display()


func get_metrics() -> Dictionary:
	var sum_ms: float = 0.0
	var max_ms: float = 0.0
	var sorted_samples: Array[float] = []
	for i in range(_buf_count):
		var v: float = _frame_times_ms[i]
		sum_ms += v
		if v > max_ms:
			max_ms = v
		sorted_samples.append(v)

	var avg_ms: float = (sum_ms / float(_buf_count)) if _buf_count > 0 else 0.0
	var p99_ms: float = 0.0
	if not sorted_samples.is_empty():
		sorted_samples.sort()
		var idx: int = mini(int(floor(float(sorted_samples.size() - 1) * 0.99)), sorted_samples.size() - 1)
		p99_ms = sorted_samples[idx]

	var fps_inst: float = Performance.get_monitor(Performance.TIME_FPS)
	var avg_fps: float = (1000.0 / avg_ms) if avg_ms > 0.001 else fps_inst
	var min_fps: float = (1000.0 / max_ms) if max_ms > 0.001 else fps_inst

	return {
		"fps": fps_inst,
		"avg_fps": avg_fps,
		"min_fps": min_fps,
		"frame_ms": avg_ms,
		"p99_ms": p99_ms,
		"process_ms": Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0,
		"physics_ms": Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0,
		"draw_calls": int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)),
		"primitives": int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)),
		"objects": int(Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME)),
		"vram_mb": Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / (1024.0 * 1024.0),
		"ram_mb": Performance.get_monitor(Performance.MEMORY_STATIC) / (1024.0 * 1024.0),
	}


func get_compact_line() -> String:
	var m: Dictionary = get_metrics()
	return "FPS: %.0f (avg %.1f | min %.0f) | %.2f ms (p99 %.2f) | DC:%d Tris:%d" % [
		float(m.get("fps", 0.0)),
		float(m.get("avg_fps", 0.0)),
		float(m.get("min_fps", 0.0)),
		float(m.get("frame_ms", 0.0)),
		float(m.get("p99_ms", 0.0)),
		int(m.get("draw_calls", 0)),
		int(m.get("primitives", 0)),
	]


func _update_display() -> void:
	if _label == null:
		return
	var m: Dictionary = get_metrics()
	_label.text = (
		"PERF PROFILER [F5]\n"
		+ "FPS: %.0f (avg %.1f / min %.0f)\n"
		+ "Frame: %.2f ms (p99: %.2f ms)\n"
		+ "CPU: %.2f ms | Phys: %.2f ms\n"
		+ "DrawCalls: %d | Obj: %d\n"
		+ "Primitives: %d\n"
		+ "VRAM: %.1f MB | RAM: %.1f MB"
	) % [
		float(m["fps"]),
		float(m["avg_fps"]),
		float(m["min_fps"]),
		float(m["frame_ms"]),
		float(m["p99_ms"]),
		float(m["process_ms"]),
		float(m["physics_ms"]),
		int(m["draw_calls"]),
		int(m["objects"]),
		int(m["primitives"]),
		float(m["vram_mb"]),
		float(m["ram_mb"]),
	]
