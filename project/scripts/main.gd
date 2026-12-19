extends Control

@onready var status_label: Label = $CenterContainer/VBoxContainer/StatusLabel


func _find_map_path() -> String:
	var candidates: Array[String] = []
	var exe_dir: String = OS.get_executable_path().get_base_dir()
	candidates.append(exe_dir.path_join("../assets/levels/MAPS/MAP001.MAD"))
	candidates.append(ProjectSettings.globalize_path("res://../assets/levels/MAPS/MAP001.MAD"))
	candidates.append("assets/levels/MAPS/MAP001.MAD")
	for candidate in candidates:
		var normalized := candidate.simplify_path()
		if FileAccess.file_exists(normalized):
			return normalized
	return candidates[0].simplify_path()


func _ready() -> void:
	var core := SWCore.new()
	var banner: String = core.get_banner()
	print("[SW] Banner: ", banner)

	var map_path := _find_map_path()
	var probe: Dictionary = core.inspect_mad_file(map_path)
	print("[SW] MAP001.MAD probe: ", probe)

	var summary := "%s\nMAP001.MAD ok=%s size=%s\npath=%s" % [
		banner,
		str(probe.get("ok", false)),
		str(probe.get("size", 0)),
		str(probe.get("path", "")),
	]
	if status_label != null:
		status_label.text = summary
