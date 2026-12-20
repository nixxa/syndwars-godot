#include "map_blueprint_godot.h"

#include <cstring>
#include <map>

#include <godot_cpp/classes/image.hpp>
#include <godot_cpp/variant/array.hpp>
#include <godot_cpp/variant/packed_byte_array.hpp>
#include <godot_cpp/variant/packed_float32_array.hpp>
#include <godot_cpp/variant/packed_int32_array.hpp>
#include <godot_cpp/variant/vector3.hpp>
#include <godot_cpp/variant/vector3i.hpp>

#include "palette_texture.h"

namespace syndwars {

namespace {

template <typename PackedT, typename VecT>
PackedT copy_to_packed(const std::vector<VecT> &src) {
    PackedT out;
    out.resize(static_cast<int64_t>(src.size()));
    if (!src.empty()) {
        std::memcpy(out.ptrw(), src.data(), src.size() * sizeof(VecT));
    }
    return out;
}

} // namespace

godot::Dictionary build_map_blueprint_dict(const MapBlueprintData &bp, bool create_textures) {
    godot::Dictionary result;

    godot::PackedFloat32Array raw_heights = copy_to_packed<godot::PackedFloat32Array>(bp.raw_heights_m);
    godot::PackedFloat32Array smooth_heights = copy_to_packed<godot::PackedFloat32Array>(bp.smooth_heights_m);
    godot::PackedByteArray surface_categories = copy_to_packed<godot::PackedByteArray>(bp.surface_categories);
    godot::PackedByteArray perimeter_fence_mask = copy_to_packed<godot::PackedByteArray>(bp.perimeter_fence_mask);
    godot::PackedByteArray splat_rgba = copy_to_packed<godot::PackedByteArray>(bp.splat_rgba);

    godot::Ref<godot::Image> splat_image = make_rgba8_image(bp.grid_width, bp.grid_height, bp.splat_rgba);

    godot::PackedByteArray height_bytes;
    height_bytes.resize(static_cast<int64_t>(bp.smooth_heights_m.size() * sizeof(float)));
    if (!bp.smooth_heights_m.empty()) {
        std::memcpy(height_bytes.ptrw(), bp.smooth_heights_m.data(), bp.smooth_heights_m.size() * sizeof(float));
    }
    godot::Ref<godot::Image> height_image = godot::Image::create_from_data(
        bp.grid_width,
        bp.grid_height,
        false,
        godot::Image::FORMAT_RF,
        height_bytes
    );

    godot::Dictionary category_counts;
    category_counts["water"] = bp.category_counts[kSurfaceWater];
    category_counts["asphalt"] = bp.category_counts[kSurfaceAsphalt];
    category_counts["concrete"] = bp.category_counts[kSurfaceConcrete];
    category_counts["foliage"] = bp.category_counts[kSurfaceFoliage];

    godot::Array buildings_arr;
    std::map<std::string, int> archetype_counts;
    for (const BuildingFootprint &b : bp.buildings) {
        ++archetype_counts[b.archetype];
        godot::Dictionary item;
        item["object_index"] = b.object_index;
        item["object_no"] = b.object_no;
        item["thing_no"] = b.thing_no;
        item["world_pos"] = godot::Vector3(b.world_x, b.world_y, b.world_z);
        item["bounds_min"] = godot::Vector3(b.min_x, b.min_y, b.min_z);
        item["bounds_max"] = godot::Vector3(b.max_x, b.max_y, b.max_z);
        item["center"] = godot::Vector3(b.center_x, b.center_y, b.center_z);
        item["size"] = godot::Vector3(b.size_x, b.size_y, b.size_z);
        item["ground_y"] = b.ground_y;
        item["yaw_rad"] = b.yaw_rad;
        item["floor_count"] = b.floor_count;
        item["face_count"] = b.face_count;
        item["vertex_count"] = b.vertex_count;
        item["dominant_tex_page"] = b.dominant_tex_page;
        item["archetype"] = godot::String(b.archetype.c_str());
        buildings_arr.append(item);
    }

    godot::Dictionary archetype_counts_dict;
    for (const auto &kv : archetype_counts) {
        archetype_counts_dict[godot::String(kv.first.c_str())] = kv.second;
    }

    godot::Array lights_arr;
    for (const BlueprintLight &l : bp.lights) {
        godot::Dictionary item;
        item["index"] = l.index;
        item["raw_pos"] = godot::Vector3i(l.raw_x, l.raw_y, l.raw_z);
        item["world_pos"] = godot::Vector3(l.world_x, l.world_y, l.world_z);
        item["intensity"] = l.intensity;
        item["true_intensity"] = l.true_intensity;
        item["command"] = l.command;
        item["flags"] = static_cast<int64_t>(l.flags);
        item["radius_m"] = l.radius_m;
        item["light_kind"] = godot::String(l.light_kind.c_str());
        lights_arr.append(item);
    }

    godot::Array traffic_arr;
    for (const BlueprintTrafficNode &tn : bp.traffic_nodes) {
        godot::PackedInt32Array raw_links;
        raw_links.resize(4);
        godot::PackedByteArray link_flags;
        link_flags.resize(4);
        for (int k = 0; k < 4; ++k) {
            raw_links.set(k, static_cast<int32_t>(tn.raw_links[static_cast<size_t>(k)]));
            link_flags.set(k, tn.link_flags[static_cast<size_t>(k)]);
        }

        godot::PackedInt32Array neighbors = copy_to_packed<godot::PackedInt32Array>(tn.neighbor_nodes);

        godot::Dictionary item;
        item["index"] = tn.index;
        item["world_pos"] = godot::Vector3(tn.world_x, tn.world_y, tn.world_z);
        item["raw_links"] = raw_links;
        item["link_flags"] = link_flags;
        item["neighbor_nodes"] = neighbors;
        item["flags"] = static_cast<int64_t>(tn.flags);
        item["gate_link"] = static_cast<int64_t>(tn.gate_link);
        traffic_arr.append(item);
    }

    godot::PackedByteArray playable_groups;
    playable_groups.resize(8);
    for (size_t i = 0; i < 8; ++i) {
        playable_groups.set(static_cast<int64_t>(i), bp.playable_groups[i]);
    }

    godot::Array spawns_arr;
    for (const BlueprintSpawn &sp : bp.spawns) {
        godot::Dictionary item;
        item["index"] = sp.index;
        item["type"] = static_cast<int64_t>(sp.type);
        item["sub_type"] = static_cast<int64_t>(sp.sub_type);
        item["kind"] = godot::String(sp.kind.c_str());
        item["role"] = godot::String(sp.role.c_str());
        item["world_pos"] = godot::Vector3(sp.world_x, sp.world_y, sp.world_z);
        item["yaw_rad"] = sp.yaw_rad;
        item["group"] = static_cast<int64_t>(sp.group);
        item["unique_id"] = static_cast<int64_t>(sp.unique_id);
        item["thing_offset"] = static_cast<int64_t>(sp.thing_offset);
        item["health"] = static_cast<int64_t>(sp.health);
        item["speed"] = static_cast<int64_t>(sp.speed);
        item["owner"] = static_cast<int64_t>(sp.owner);
        item["start_frame"] = static_cast<int64_t>(sp.start_frame);
        item["com_head"] = static_cast<int64_t>(sp.com_head);
        item["com_cur"] = static_cast<int64_t>(sp.com_cur);
        item["current_weapon"] = static_cast<int64_t>(sp.current_weapon);
        item["weapons_carried"] = static_cast<int64_t>(sp.weapons_carried);
        item["flag"] = static_cast<int64_t>(sp.flag);
        item["flag2"] = static_cast<int64_t>(sp.flag2);
        spawns_arr.append(item);
    }

    godot::Array objectives_arr;
    for (const BlueprintObjective &bo : bp.objectives) {
        godot::Dictionary item;
        item["index"] = bo.index;
        item["next"] = static_cast<int64_t>(bo.next);
        item["map"] = static_cast<int64_t>(bo.map);
        item["level"] = static_cast<int64_t>(bo.level);
        item["status"] = static_cast<int64_t>(bo.status);
        item["type"] = static_cast<int64_t>(bo.type);
        item["flags"] = static_cast<int64_t>(bo.flags);
        item["thing"] = static_cast<int64_t>(bo.thing);
        item["unique_id"] = static_cast<int64_t>(bo.unique_id);
        item["string_index"] = static_cast<int64_t>(bo.string_index);
        item["pri"] = static_cast<int64_t>(bo.pri);
        item["arg2"] = static_cast<int64_t>(bo.arg2);
        item["obj_text"] = static_cast<int64_t>(bo.obj_text);
        item["world_pos"] = godot::Vector3(bo.world_x, bo.world_y, bo.world_z);
        item["radius_m"] = bo.radius_m;
        objectives_arr.append(item);
    }

    godot::Array commands_arr;
    for (const BlueprintCommand &bc : bp.commands) {
        godot::Dictionary item;
        item["index"] = bc.index;
        item["next"] = static_cast<int64_t>(bc.next);
        item["other_thing"] = static_cast<int64_t>(bc.other_thing);
        item["type"] = static_cast<int64_t>(bc.type);
        item["sub_type"] = static_cast<int64_t>(bc.sub_type);
        item["arg1"] = static_cast<int64_t>(bc.arg1);
        item["arg2"] = static_cast<int64_t>(bc.arg2);
        item["time"] = static_cast<int64_t>(bc.time);
        item["my_thing"] = static_cast<int64_t>(bc.my_thing);
        item["parent"] = static_cast<int64_t>(bc.parent);
        item["flags"] = static_cast<int64_t>(bc.flags);
        item["world_pos"] = godot::Vector3(bc.world_x, bc.world_y, bc.world_z);
        commands_arr.append(item);
    }

    result["ok"] = true;
    result["error"] = "";
    result["grid_width"] = bp.grid_width;
    result["grid_height"] = bp.grid_height;
    result["tile_size_m"] = bp.tile_size_m;
    result["alt_step_m"] = bp.alt_step_m;
    result["world_size_m"] = bp.world_size_m;
    result["min_height_m"] = bp.min_height_m;
    result["max_height_m"] = bp.max_height_m;

    result["raw_heights_m"] = raw_heights;
    result["smooth_heights_m"] = smooth_heights;
    result["surface_categories"] = surface_categories;
    result["perimeter_fence_mask"] = perimeter_fence_mask;
    result["category_counts"] = category_counts;
    result["splat_rgba"] = splat_rgba;
    result["splat_image"] = splat_image;
    result["height_image"] = height_image;

    if (create_textures) {
        result["splat_texture"] = make_image_texture(splat_image);
        result["height_texture"] = make_image_texture(height_image);
    }

    result["building_count"] = static_cast<int64_t>(bp.buildings.size());
    result["building_archetype_counts"] = archetype_counts_dict;
    result["buildings"] = buildings_arr;

    result["light_count"] = static_cast<int64_t>(bp.lights.size());
    result["lights"] = lights_arr;

    result["traffic_node_count"] = static_cast<int64_t>(bp.traffic_nodes.size());
    result["traffic_nodes"] = traffic_arr;

    result["has_level_data"] = bp.has_level_data;
    result["cam_yaw"] = static_cast<int64_t>(bp.cam_yaw);
    result["level_unique_id"] = static_cast<int64_t>(bp.level_unique_id);
    result["playable_groups"] = playable_groups;
    result["person_count"] = bp.person_count;
    result["vehicle_count"] = bp.vehicle_count;
    result["agent_count"] = bp.agent_count;
    result["spawn_count"] = static_cast<int64_t>(bp.spawns.size());
    result["spawns"] = spawns_arr;
    result["objective_count"] = static_cast<int64_t>(bp.objectives.size());
    result["objectives"] = objectives_arr;
    result["command_count"] = static_cast<int64_t>(bp.commands.size());
    result["commands"] = commands_arr;

    return result;
}

} // namespace syndwars
