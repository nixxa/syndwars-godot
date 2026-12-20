#include "sw_core.h"

#include <cmath>
#include <cstdint>
#include <cstring>
#include <string>
#include <vector>

#include <godot_cpp/core/class_db.hpp>
#include <godot_cpp/variant/array.hpp>
#include <godot_cpp/variant/color.hpp>
#include <godot_cpp/variant/packed_byte_array.hpp>
#include <godot_cpp/variant/packed_color_array.hpp>
#include <godot_cpp/variant/packed_int32_array.hpp>
#include <godot_cpp/variant/vector3i.hpp>

#include "binary_reader.h"
#include "building_builder.h"
#include "conf_parser.h"
#include "level_parser.h"
#include "mad_parser.h"
#include "map_blueprint.h"
#include "map_blueprint_godot.h"
#include "palette_texture.h"
#include "primveh_builder.h"
#include "primveh_parser.h"
#include "sprite_loader.h"
#include "terrain_builder.h"

namespace syndwars {

namespace {

godot::Dictionary build_texture_page_dict(
    const godot::String &tex_path,
    const godot::String &pal_path,
    const Palette &pal,
    bool transparent_zero,
    bool create_textures
) {
    godot::Dictionary result;
    result["path"] = tex_path;
    result["pal_path"] = pal_path;

    TexturePageData page;
    std::string error;
    if (!load_tex_page_file(tex_path.utf8().get_data(), pal, transparent_zero, page, error)) {
        result["ok"] = false;
        result["width"] = 0;
        result["height"] = 0;
        result["nonzero_pixels"] = 0;
        result["emissive_pixels"] = 0;
        result["error"] = godot::String(error.c_str());
        return result;
    }

    godot::Ref<godot::Image> albedo_image = make_rgba8_image(page.width, page.height, page.rgba);
    godot::Ref<godot::Image> emission_image = make_rgba8_image(page.width, page.height, page.emission_rgba);
    if (albedo_image.is_null() || emission_image.is_null()) {
        result["ok"] = false;
        result["width"] = page.width;
        result["height"] = page.height;
        result["nonzero_pixels"] = page.nonzero_pixels;
        result["emissive_pixels"] = page.emissive_pixels;
        result["error"] = "Failed to construct Godot RGBA8 Image";
        return result;
    }

    result["ok"] = true;
    result["width"] = page.width;
    result["height"] = page.height;
    result["nonzero_pixels"] = page.nonzero_pixels;
    result["emissive_pixels"] = page.emissive_pixels;
    result["albedo_image"] = albedo_image;
    result["emission_image"] = emission_image;

    if (create_textures) {
        result["albedo_texture"] = make_image_texture(albedo_image);
        result["emission_texture"] = make_image_texture(emission_image);
    }

    result["error"] = "";
    return result;
}

} // namespace

void SWCore::_bind_methods() {
    godot::ClassDB::bind_method(godot::D_METHOD("get_banner"), &SWCore::get_banner);
    godot::ClassDB::bind_method(godot::D_METHOD("inspect_mad_file", "path"), &SWCore::inspect_mad_file);
    godot::ClassDB::bind_method(godot::D_METHOD("parse_mad_file", "path"), &SWCore::parse_mad_file);
    godot::ClassDB::bind_method(
        godot::D_METHOD("parse_mad_lights_and_traffic", "path"),
        &SWCore::parse_mad_lights_and_traffic
    );
    godot::ClassDB::bind_method(godot::D_METHOD("parse_primveh_file", "path"), &SWCore::parse_primveh_file);
    godot::ClassDB::bind_method(godot::D_METHOD("parse_level_file", "path"), &SWCore::parse_level_file);
    godot::ClassDB::bind_method(godot::D_METHOD("load_weapons_config", "path"), &SWCore::load_weapons_config);
    godot::ClassDB::bind_method(godot::D_METHOD("load_people_config", "path"), &SWCore::load_people_config);
    godot::ClassDB::bind_method(
        godot::D_METHOD("list_character_sprite_sets", "sprites_root"),
        &SWCore::list_character_sprite_sets
    );
    godot::ClassDB::bind_method(
        godot::D_METHOD("load_character_sprites", "sprites_root", "character_name", "anim_filter", "create_textures"),
        &SWCore::load_character_sprites,
        DEFVAL(godot::PackedStringArray()),
        DEFVAL(true)
    );
    godot::ClassDB::bind_method(
        godot::D_METHOD("build_terrain_chunks", "mad_path", "chunk_tiles", "tile_size_m"),
        &SWCore::build_terrain_chunks,
        DEFVAL(16),
        DEFVAL(4.0f)
    );
    godot::ClassDB::bind_method(
        godot::D_METHOD(
            "build_terrain_v2_chunks",
            "mad_path",
            "chunk_tiles",
            "tile_size_m",
            "height_smooth_passes",
            "splat_blur_passes"
        ),
        &SWCore::build_terrain_v2_chunks,
        DEFVAL(16),
        DEFVAL(4.0f),
        DEFVAL(2),
        DEFVAL(1)
    );
    godot::ClassDB::bind_method(
        godot::D_METHOD("build_map_objects", "mad_path", "tile_size_m", "build_collisions"),
        &SWCore::build_map_objects,
        DEFVAL(4.0f),
        DEFVAL(true)
    );
    godot::ClassDB::bind_method(
        godot::D_METHOD("build_primveh_meshes", "primveh_path", "tile_size_m"),
        &SWCore::build_primveh_meshes,
        DEFVAL(4.0f)
    );
    godot::ClassDB::bind_method(
        godot::D_METHOD(
            "build_map_blueprint",
            "mad_path",
            "level_path",
            "tile_size_m",
            "height_smooth_passes",
            "splat_blur_passes",
            "create_textures"
        ),
        &SWCore::build_map_blueprint,
        DEFVAL(godot::String()),
        DEFVAL(4.0f),
        DEFVAL(2),
        DEFVAL(1),
        DEFVAL(true)
    );
    godot::ClassDB::bind_method(godot::D_METHOD("load_palette", "path"), &SWCore::load_palette);
    godot::ClassDB::bind_method(
        godot::D_METHOD("load_texture_page", "tex_path", "pal_path", "transparent_zero", "create_textures"),
        &SWCore::load_texture_page,
        DEFVAL(true),
        DEFVAL(true)
    );
    godot::ClassDB::bind_method(
        godot::D_METHOD("load_texture_pack", "data_dir", "pal_path", "transparent_zero", "create_textures"),
        &SWCore::load_texture_pack,
        DEFVAL(true),
        DEFVAL(true)
    );
}

godot::String SWCore::get_banner() const {
    return "SyndWars Godot C++ GDExtension v2.2 (Phase 2.5)";
}

godot::Dictionary SWCore::inspect_mad_file(const godot::String &path) const {
    godot::Dictionary result;
    result["path"] = path;

    std::vector<uint8_t> bytes;
    std::string error;
    if (!read_file_bytes(path.utf8().get_data(), bytes, error)) {
        result["ok"] = false;
        result["size"] = 0;
        result["error"] = godot::String(error.c_str());
        return result;
    }

    BinaryReader reader(bytes);
    const size_t to_read = bytes.size() < 16 ? bytes.size() : 16;
    godot::PackedByteArray head_bytes;
    head_bytes.resize(static_cast<int64_t>(to_read));
    for (size_t i = 0; i < to_read; ++i) {
        uint8_t b = 0;
        reader.read_u8(b);
        head_bytes.set(static_cast<int64_t>(i), b);
    }

    result["ok"] = true;
    result["size"] = static_cast<int64_t>(bytes.size());
    result["header_bytes"] = head_bytes;
    result["error"] = "";
    return result;
}

godot::Dictionary SWCore::parse_mad_file(const godot::String &path) const {
    godot::Dictionary result;
    result["path"] = path;

    MadMapData mad;
    std::string error;
    if (!load_mad_file(path.utf8().get_data(), mad, error)) {
        result["ok"] = false;
        result["error"] = godot::String(error.c_str());
        return result;
    }

    godot::Dictionary counts;
    counts["map_elements"] = static_cast<int64_t>(mad.map_elements.size());
    counts["floor_textures"] = static_cast<int64_t>(mad.floor_textures.size());
    counts["face_textures"] = static_cast<int64_t>(mad.face_textures.size());
    counts["object_points"] = static_cast<int64_t>(mad.object_points.size());
    counts["object_faces3"] = static_cast<int64_t>(mad.object_faces3.size());
    counts["objects"] = static_cast<int64_t>(mad.objects.size());
    counts["normals"] = static_cast<int64_t>(mad.normals.size());
    counts["object_faces4"] = static_cast<int64_t>(mad.object_faces4.size());
    counts["quick_lights"] = static_cast<int64_t>(mad.quick_lights_meta.count);
    counts["full_lights"] = static_cast<int64_t>(mad.full_lights_meta.count);
    counts["traffic_nodes"] = static_cast<int64_t>(mad.traffic_nodes_meta.count);

    godot::PackedInt32Array heightmap;
    heightmap.resize(static_cast<int64_t>(mad.map_elements.size()));
    for (size_t i = 0; i < mad.map_elements.size(); ++i) {
        heightmap.set(static_cast<int64_t>(i), static_cast<int32_t>(mad.map_elements[i].alt));
    }

    godot::Dictionary sample_object;
    for (size_t i = 1; i < mad.objects.size(); ++i) {
        const SingleObject &obj = mad.objects[i];
        if (obj.numb_faces > 0 || obj.numb_faces4 > 0) {
            sample_object["index"] = static_cast<int64_t>(i);
            sample_object["start_face"] = static_cast<int64_t>(obj.start_face);
            sample_object["numb_faces"] = static_cast<int64_t>(obj.numb_faces);
            sample_object["start_face4"] = static_cast<int64_t>(obj.start_face4);
            sample_object["numb_faces4"] = static_cast<int64_t>(obj.numb_faces4);
            sample_object["start_point"] = static_cast<int64_t>(obj.start_point);
            sample_object["end_point"] = static_cast<int64_t>(obj.end_point);
            sample_object["map_x"] = static_cast<int64_t>(obj.map_x);
            sample_object["map_z"] = static_cast<int64_t>(obj.map_z);
            sample_object["object_no"] = static_cast<int64_t>(obj.object_no);
            break;
        }
    }

    result["ok"] = true;
    result["error"] = "";
    result["format_version"] = static_cast<int64_t>(mad.format_version);
    result["file_size"] = static_cast<int64_t>(mad.file_size);
    result["quick_load_end_offset"] = static_cast<int64_t>(mad.quick_load_end_offset);
    result["map_width"] = kMapGridWidth;
    result["map_height"] = kMapGridHeight;
    result["min_alt"] = mad.min_alt;
    result["max_alt"] = mad.max_alt;
    result["non_empty_objects"] = mad.non_empty_objects;
    result["clamped_texture_pages"] = mad.clamped_texture_pages;
    result["active_full_lights"] = mad.active_full_lights;
    result["linked_traffic_nodes"] = mad.linked_traffic_nodes;
    result["max_quick_light_ref"] = mad.max_quick_light_ref;
    result["counts"] = counts;
    result["heightmap"] = heightmap;
    result["sample_object"] = sample_object;
    return result;
}

godot::Dictionary SWCore::parse_mad_lights_and_traffic(const godot::String &path) const {
    godot::Dictionary result;
    result["path"] = path;

    MadMapData mad;
    std::string error;
    if (!load_mad_file(path.utf8().get_data(), mad, error)) {
        result["ok"] = false;
        result["error"] = godot::String(error.c_str());
        return result;
    }

    godot::Array full_lights;
    for (size_t i = 1; i < mad.full_lights.size(); ++i) {
        const FullLight &fl = mad.full_lights[i];
        godot::Dictionary item;
        item["index"] = static_cast<int64_t>(i);
        item["intensity"] = static_cast<int64_t>(fl.intensity);
        item["true_intensity"] = static_cast<int64_t>(fl.true_intensity);
        item["command"] = static_cast<int64_t>(fl.command);
        item["next_full"] = static_cast<int64_t>(fl.next_full);
        item["pos"] = godot::Vector3i(fl.x, fl.y, fl.z);
        item["flags"] = static_cast<int64_t>(fl.flags);
        full_lights.append(item);
    }

    godot::Array traffic_nodes;
    for (size_t i = 1; i < mad.traffic_nodes.size(); ++i) {
        const TrafficNode &tn = mad.traffic_nodes[i];
        godot::PackedInt32Array links;
        links.resize(4);
        godot::PackedByteArray link_flags;
        link_flags.resize(4);
        for (int k = 0; k < 4; ++k) {
            links.set(k, static_cast<int32_t>(tn.link[static_cast<size_t>(k)]));
            link_flags.set(k, tn.link_flags[static_cast<size_t>(k)]);
        }

        godot::Dictionary item;
        item["index"] = static_cast<int64_t>(i);
        item["pos"] = godot::Vector3i(tn.x, tn.y, tn.z);
        item["links"] = links;
        item["link_flags"] = link_flags;
        item["flags"] = static_cast<int64_t>(tn.flags);
        item["gate_link"] = static_cast<int64_t>(tn.gate_link);
        traffic_nodes.append(item);
    }

    result["ok"] = true;
    result["error"] = "";
    result["quick_light_count"] = static_cast<int64_t>(mad.quick_lights.size());
    result["max_quick_light_ref"] = mad.max_quick_light_ref;
    result["active_full_lights"] = mad.active_full_lights;
    result["linked_traffic_nodes"] = mad.linked_traffic_nodes;
    result["full_lights"] = full_lights;
    result["traffic_nodes"] = traffic_nodes;
    return result;
}

godot::Dictionary SWCore::parse_primveh_file(const godot::String &path) const {
    godot::Dictionary result;
    result["path"] = path;

    PrimVehData pv;
    std::string error;
    if (!load_primveh_file(path.utf8().get_data(), pv, error)) {
        result["ok"] = false;
        result["error"] = godot::String(error.c_str());
        return result;
    }

    godot::Dictionary counts;
    counts["points"] = static_cast<int64_t>(pv.points.size());
    counts["faces3"] = static_cast<int64_t>(pv.faces3.size());
    counts["faces4"] = static_cast<int64_t>(pv.faces4.size());
    counts["objects"] = static_cast<int64_t>(pv.objects.size());
    counts["prim4_textures"] = static_cast<int64_t>(pv.prim4_textures.size());
    counts["face_textures"] = static_cast<int64_t>(pv.face_textures.size());

    godot::Array objects;
    for (size_t i = 1; i < pv.objects.size(); ++i) {
        const SingleObject &obj = pv.objects[i];
        godot::Dictionary item;
        item["index"] = static_cast<int64_t>(i);
        item["start_face"] = static_cast<int64_t>(obj.start_face);
        item["numb_faces"] = static_cast<int64_t>(obj.numb_faces);
        item["start_face4"] = static_cast<int64_t>(obj.start_face4);
        item["numb_faces4"] = static_cast<int64_t>(obj.numb_faces4);
        item["start_point"] = static_cast<int64_t>(obj.start_point);
        item["end_point"] = static_cast<int64_t>(obj.end_point);
        item["object_no"] = static_cast<int64_t>(obj.object_no);
        objects.append(item);
    }

    result["ok"] = true;
    result["error"] = "";
    result["header_version"] = static_cast<int64_t>(pv.header_version);
    result["unkn_prop"] = static_cast<int64_t>(pv.unkn_prop);
    result["file_size"] = static_cast<int64_t>(pv.file_size);
    result["bytes_consumed"] = static_cast<int64_t>(pv.bytes_consumed);
    result["non_empty_objects"] = pv.non_empty_objects;
    result["clamped_texture_pages"] = pv.clamped_texture_pages;
    result["counts"] = counts;
    result["objects"] = objects;
    return result;
}

godot::Dictionary SWCore::parse_level_file(const godot::String &path) const {
    godot::Dictionary result;
    result["path"] = path;

    LevelData lvl;
    std::string error;
    if (!load_level_file(path.utf8().get_data(), lvl, error)) {
        result["ok"] = false;
        result["error"] = godot::String(error.c_str());
        return result;
    }

    godot::PackedByteArray playable;
    playable.resize(8);
    for (size_t i = 0; i < 8; ++i) {
        playable.set(static_cast<int64_t>(i), lvl.playable_groups[i]);
    }

    godot::Array things_arr;
    for (const LevelThingSpawn &t : lvl.things) {
        godot::Dictionary item;
        item["type"] = static_cast<int64_t>(t.type);
        item["sub_type"] = static_cast<int64_t>(t.sub_type);
        item["state"] = static_cast<int64_t>(t.state);
        item["flag"] = static_cast<int64_t>(t.flag);
        item["flag2"] = static_cast<int64_t>(t.flag2);
        item["thing_offset"] = static_cast<int64_t>(t.thing_offset);
        item["unique_id"] = static_cast<int64_t>(t.unique_id);
        item["group"] = static_cast<int64_t>(t.group);
        item["raw_pos"] = godot::Vector3i(t.x, t.y, t.z);
        item["map_pos"] = godot::Vector3i(t.map_x, t.map_y, t.map_z);
        item["start_frame"] = static_cast<int64_t>(t.start_frame);
        item["health"] = static_cast<int64_t>(t.health);
        item["speed"] = static_cast<int64_t>(t.speed);
        item["owner"] = static_cast<int64_t>(t.owner);
        item["current_weapon"] = static_cast<int64_t>(t.current_weapon);
        item["weapons_carried"] = static_cast<int64_t>(t.weapons_carried);
        item["has_matrix"] = t.has_matrix;
        item["yaw_rad"] = t.has_matrix
            ? std::atan2(static_cast<double>(t.matrix[2]), static_cast<double>(t.matrix[8]))
            : 0.0;
        things_arr.append(item);
    }

    godot::Array sthings_arr;
    for (const LevelSimpleThing &st : lvl.sthings) {
        godot::Dictionary item;
        item["type"] = static_cast<int64_t>(st.type);
        item["sub_type"] = static_cast<int64_t>(st.sub_type);
        item["state"] = static_cast<int64_t>(st.state);
        item["flag"] = static_cast<int64_t>(st.flag);
        item["thing_offset"] = static_cast<int64_t>(st.thing_offset);
        item["unique_id"] = static_cast<int64_t>(st.unique_id);
        item["map_pos"] = godot::Vector3i(st.map_x, st.map_y, st.map_z);
        item["start_frame"] = static_cast<int64_t>(st.start_frame);
        sthings_arr.append(item);
    }

    result["ok"] = true;
    result["error"] = "";
    result["format_version"] = static_cast<int64_t>(lvl.format_version);
    result["file_size"] = static_cast<int64_t>(lvl.file_size);
    result["bytes_consumed"] = static_cast<int64_t>(lvl.bytes_consumed);
    result["unique_id"] = static_cast<int64_t>(lvl.unique_id);
    result["cam_yaw"] = static_cast<int64_t>(lvl.cam_yaw);
    result["command_count"] = static_cast<int64_t>(lvl.command_count);
    result["objective_count"] = static_cast<int64_t>(lvl.objective_count);
    result["playable_groups"] = playable;
    result["person_count"] = lvl.person_count;
    result["vehicle_count"] = lvl.vehicle_count;
    result["agent_count"] = lvl.agent_count;
    result["things"] = things_arr;
    result["sthings"] = sthings_arr;
    return result;
}

godot::Dictionary SWCore::load_weapons_config(const godot::String &path) const {
    godot::Dictionary result;
    result["path"] = path;

    std::vector<WeaponConfig> weapons;
    std::string error;
    if (!load_weapons_ini(path.utf8().get_data(), weapons, error)) {
        result["ok"] = false;
        result["count"] = 0;
        result["weapons"] = godot::Array();
        result["error"] = godot::String(error.c_str());
        return result;
    }

    godot::Array arr;
    for (const WeaponConfig &w : weapons) {
        godot::Dictionary item;
        item["id"] = w.id;
        item["name"] = godot::String(w.name.c_str());
        item["category"] = w.category;
        item["range_blocks"] = w.range_blocks;
        item["hit_damage"] = w.hit_damage;
        item["refire_delay"] = w.refire_delay;
        item["weight"] = w.weight;
        item["energy_used"] = w.energy_used;
        item["accuracy"] = w.accuracy;
        item["target_type"] = w.target_type;
        item["target_mode"] = w.target_mode;
        item["sprite"] = w.sprite;
        item["cost"] = w.cost;
        item["research_funding"] = w.research_funding;
        item["research_percent_per_day"] = w.research_percent_per_day;
        arr.append(item);
    }

    result["ok"] = true;
    result["error"] = "";
    result["count"] = static_cast<int64_t>(weapons.size());
    result["weapons"] = arr;
    return result;
}

godot::Dictionary SWCore::load_people_config(const godot::String &path) const {
    godot::Dictionary result;
    result["path"] = path;

    std::vector<PersonConfig> people;
    std::string error;
    if (!load_people_ini(path.utf8().get_data(), people, error)) {
        result["ok"] = false;
        result["count"] = 0;
        result["people"] = godot::Array();
        result["error"] = godot::String(error.c_str());
        return result;
    }

    godot::Array arr;
    for (const PersonConfig &p : people) {
        godot::Dictionary item;
        item["id"] = p.id;
        item["name"] = godot::String(p.name.c_str());
        item["max_health"] = p.max_health;
        item["max_shield"] = p.max_shield;
        item["maximum_stamina"] = p.maximum_stamina;
        item["max_energy"] = p.max_energy;
        item["persuade_required"] = p.persuade_required;
        item["persuade_worth"] = p.persuade_worth;
        item["speed"] = p.speed;
        arr.append(item);
    }

    result["ok"] = true;
    result["error"] = "";
    result["count"] = static_cast<int64_t>(people.size());
    result["people"] = arr;
    return result;
}

godot::Dictionary SWCore::list_character_sprite_sets(const godot::String &sprites_root) const {
    return list_character_sprite_sets_dict(sprites_root);
}

godot::Dictionary SWCore::load_character_sprites(
    const godot::String &sprites_root,
    const godot::String &character_name,
    const godot::PackedStringArray &anim_filter,
    bool create_textures
) const {
    return load_character_sprites_dict(sprites_root, character_name, anim_filter, create_textures);
}

godot::Dictionary SWCore::build_terrain_chunks(
    const godot::String &mad_path,
    int chunk_tiles,
    float tile_size_m
) const {
    MadMapData mad;
    std::string error;
    if (!load_mad_file(mad_path.utf8().get_data(), mad, error)) {
        godot::Dictionary result;
        result["ok"] = false;
        result["error"] = godot::String(error.c_str());
        return result;
    }
    return build_terrain_chunks_dict(mad, chunk_tiles, tile_size_m);
}

godot::Dictionary SWCore::build_terrain_v2_chunks(
    const godot::String &mad_path,
    int chunk_tiles,
    float tile_size_m,
    int height_smooth_passes,
    int splat_blur_passes
) const {
    MadMapData mad;
    std::string error;
    if (!load_mad_file(mad_path.utf8().get_data(), mad, error)) {
        godot::Dictionary result;
        result["ok"] = false;
        result["error"] = godot::String(error.c_str());
        return result;
    }
    return build_terrain_v2_chunks_dict(
        mad,
        chunk_tiles,
        tile_size_m,
        height_smooth_passes,
        splat_blur_passes
    );
}

godot::Dictionary SWCore::build_map_objects(
    const godot::String &mad_path,
    float tile_size_m,
    bool build_collisions
) const {
    MadMapData mad;
    std::string error;
    if (!load_mad_file(mad_path.utf8().get_data(), mad, error)) {
        godot::Dictionary result;
        result["ok"] = false;
        result["error"] = godot::String(error.c_str());
        return result;
    }
    return build_map_objects_dict(mad, tile_size_m, build_collisions);
}

godot::Dictionary SWCore::build_primveh_meshes(
    const godot::String &primveh_path,
    float tile_size_m
) const {
    PrimVehData pv;
    std::string error;
    if (!load_primveh_file(primveh_path.utf8().get_data(), pv, error)) {
        godot::Dictionary result;
        result["ok"] = false;
        result["error"] = godot::String(error.c_str());
        return result;
    }
    return build_primveh_meshes_dict(pv, tile_size_m);
}

godot::Dictionary SWCore::build_map_blueprint(
    const godot::String &mad_path,
    const godot::String &level_path,
    float tile_size_m,
    int height_smooth_passes,
    int splat_blur_passes,
    bool create_textures
) const {
    MadMapData mad;
    std::string error;
    if (!load_mad_file(mad_path.utf8().get_data(), mad, error)) {
        godot::Dictionary result;
        result["ok"] = false;
        result["error"] = godot::String(error.c_str());
        return result;
    }

    LevelData lvl;
    const LevelData *lvl_ptr = nullptr;
    if (!level_path.is_empty()) {
        if (!load_level_file(level_path.utf8().get_data(), lvl, error)) {
            godot::Dictionary result;
            result["ok"] = false;
            result["error"] = godot::String(error.c_str());
            return result;
        }
        lvl_ptr = &lvl;
    }

    MapBlueprintConfig cfg;
    cfg.tile_size_m = tile_size_m;
    cfg.height_smooth_passes = height_smooth_passes;
    cfg.splat_blur_passes = splat_blur_passes;

    MapBlueprintData bp;
    if (!syndwars::build_map_blueprint(mad, lvl_ptr, cfg, bp, error)) {
        godot::Dictionary result;
        result["ok"] = false;
        result["error"] = godot::String(error.c_str());
        return result;
    }

    godot::Dictionary result = build_map_blueprint_dict(bp, create_textures);
    result["mad_path"] = mad_path;
    result["level_path"] = level_path;
    return result;
}

godot::Dictionary SWCore::load_palette(const godot::String &path) const {
    godot::Dictionary result;
    result["path"] = path;

    Palette pal;
    std::string error;
    if (!load_palette_file(path.utf8().get_data(), pal, error)) {
        result["ok"] = false;
        result["is_6bit_source"] = false;
        result["colors"] = godot::PackedColorArray();
        result["rgb_bytes"] = godot::PackedByteArray();
        result["error"] = godot::String(error.c_str());
        return result;
    }

    godot::PackedColorArray colors;
    colors.resize(kPaletteEntries);
    for (int i = 0; i < kPaletteEntries; ++i) {
        const size_t off = static_cast<size_t>(i) * 3;
        colors.set(
            i,
            godot::Color(
                static_cast<float>(pal.rgb8[off]) / 255.0f,
                static_cast<float>(pal.rgb8[off + 1]) / 255.0f,
                static_cast<float>(pal.rgb8[off + 2]) / 255.0f,
                1.0f
            )
        );
    }

    godot::PackedByteArray rgb_bytes;
    rgb_bytes.resize(kPaletteSize);
    std::memcpy(rgb_bytes.ptrw(), pal.rgb8.data(), kPaletteSize);

    result["ok"] = true;
    result["is_6bit_source"] = pal.is_6bit_source;
    result["colors"] = colors;
    result["rgb_bytes"] = rgb_bytes;
    result["error"] = "";
    return result;
}

godot::Dictionary SWCore::load_texture_page(
    const godot::String &tex_path,
    const godot::String &pal_path,
    bool transparent_zero,
    bool create_textures
) const {
    Palette pal;
    std::string error;
    if (!load_palette_file(pal_path.utf8().get_data(), pal, error)) {
        godot::Dictionary result;
        result["ok"] = false;
        result["path"] = tex_path;
        result["pal_path"] = pal_path;
        result["width"] = 0;
        result["height"] = 0;
        result["nonzero_pixels"] = 0;
        result["emissive_pixels"] = 0;
        result["error"] = godot::String(error.c_str());
        return result;
    }

    return build_texture_page_dict(tex_path, pal_path, pal, transparent_zero, create_textures);
}

godot::Dictionary SWCore::load_texture_pack(
    const godot::String &data_dir,
    const godot::String &pal_path,
    bool transparent_zero,
    bool create_textures
) const {
    godot::Dictionary result;
    result["data_dir"] = data_dir;
    result["pal_path"] = pal_path;

    Palette pal;
    std::string error;
    if (!load_palette_file(pal_path.utf8().get_data(), pal, error)) {
        result["ok"] = false;
        result["loaded_count"] = 0;
        result["pages"] = godot::Array();
        result["error"] = godot::String(error.c_str());
        return result;
    }

    godot::Array pages;
    int loaded_count = 0;
    godot::String first_error;

    for (int i = 0; i < 6; ++i) {
        const godot::String filename = "tex0" + godot::String::num_int64(i) + ".dat";
        const godot::String tex_path = data_dir.path_join(filename);
        godot::Dictionary page_dict = build_texture_page_dict(
            tex_path,
            pal_path,
            pal,
            transparent_zero,
            create_textures
        );
        pages.append(page_dict);
        if (static_cast<bool>(page_dict["ok"])) {
            ++loaded_count;
        } else if (first_error.is_empty()) {
            first_error = page_dict["error"];
        }
    }

    result["ok"] = (loaded_count == 6);
    result["loaded_count"] = loaded_count;
    result["pages"] = pages;
    result["error"] = first_error;
    return result;
}

} // namespace syndwars
