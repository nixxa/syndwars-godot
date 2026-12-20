extends Node3D

const Character3DRigScript = preload("res://scripts/character_3d_rig.gd")
const Vehicle3DRigScript = preload("res://scripts/vehicle_3d_rig.gd")
const VehicleFactory = preload("res://scripts/vehicle_mesh_factory.gd")
const PhysicsLayers = preload("res://scripts/physics_layers.gd")

var _character_rigs: Array = []
var _vehicle_rigs: Array = []


func _sample_ground_y(heightmap: PackedInt32Array, world_x: float, world_z: float, tile_size_m: float = 4.0) -> float:
	if heightmap.size() < 16384:
		return 0.0
	var tx: int = clampi(int(floor(world_x / tile_size_m)), 0, 127)
	var tz: int = clampi(int(floor(world_z / tile_size_m)), 0, 127)
	var alt: int = heightmap[tz * 128 + tx]
	return float(alt) * (tile_size_m / 32.0)


func _role_for_person_subtype(sub_type: int) -> String:
	match sub_type:
		1, 2:
			return "agent"
		8:
			return "police"
		3, 6, 7, 9, 10, 11, 12:
			return "enemy"
		_:
			return "civilian"


func spawn_from_level(
	level_things: Array,
	heightmap: PackedInt32Array,
	tile_size_m: float = 4.0
) -> Dictionary:
	for child in get_children():
		child.queue_free()
	_character_rigs.clear()
	_vehicle_rigs.clear()

	var unit_scale: float = tile_size_m / 256.0
	var persons_spawned: int = 0
	var vehicles_spawned: int = 0
	var vehicle_counts: Dictionary = {"sedan": 0, "police": 0, "armored_van": 0}

	var skipped_player_agents: int = 0

	for item in level_things:
		var t: Dictionary = item
		var t_type: int = int(t.get("type", 0))
		var t_sub: int = int(t.get("sub_type", 0))
		var mp: Vector3i = t.get("map_pos", Vector3i.ZERO)
		var world_x: float = float(mp.x) * unit_scale
		var world_z: float = float(mp.z) * unit_scale
		var ground_y: float = _sample_ground_y(heightmap, world_x, world_z, tile_size_m)

		if t_type == 3:
			if (t_sub == 1 or t_sub == 2) and skipped_player_agents < 4:
				skipped_player_agents += 1
				continue
			var role: String = _role_for_person_subtype(t_sub)
			var rig := Node3D.new()
			rig.set_script(Character3DRigScript)
			rig.name = "Person_%d_%s" % [persons_spawned, role]
			rig.position = Vector3(world_x, ground_y, world_z)
			add_child(rig)
			rig.setup(role, float(persons_spawned % 8) * (TAU / 8.0))
			if role == "police":
				rig.equip_weapon("uzi")
			elif role == "enemy":
				var enemy_weapons: Array[String] = ["uzi", "laser", "minigun"]
				rig.equip_weapon(enemy_weapons[persons_spawned % enemy_weapons.size()])
			elif role == "agent":
				rig.equip_weapon("uzi")

			var npc_body := StaticBody3D.new()
			npc_body.name = "NpcBody"
			npc_body.collision_layer = PhysicsLayers.LAYER_NPC
			npc_body.collision_mask = 0
			var npc_col := CollisionShape3D.new()
			npc_col.name = "NpcCollider"
			var cap := CapsuleShape3D.new()
			cap.radius = 0.36
			cap.height = 1.65
			npc_col.shape = cap
			npc_col.position = Vector3(0.0, 0.85, 0.0)
			npc_body.add_child(npc_col)
			rig.add_child(npc_body)

			_character_rigs.append(rig)
			persons_spawned += 1
		elif t_type == 2:
			var start_frame: int = int(t.get("start_frame", 0))
			var arch: String = VehicleFactory.classify_vehicle_archetype(t_sub, start_frame)
			var v_rig := CharacterBody3D.new()
			v_rig.set_script(Vehicle3DRigScript)
			v_rig.name = "Vehicle_%d_%s" % [vehicles_spawned, arch]
			v_rig.position = Vector3(world_x, ground_y, world_z)
			add_child(v_rig)
			v_rig.setup(arch, float(t.get("yaw_rad", 0.0)), t_sub, start_frame)
			_vehicle_rigs.append(v_rig)
			vehicle_counts[arch] = int(vehicle_counts.get(arch, 0)) + 1
			vehicles_spawned += 1

	return {
		"ok": true,
		"persons_spawned": persons_spawned,
		"vehicles_spawned": vehicles_spawned,
		"vehicle_counts": vehicle_counts,
	}


func get_character_rigs() -> Array:
	return _character_rigs


func get_vehicle_rigs() -> Array:
	return _vehicle_rigs
