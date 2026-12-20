#ifndef SYNDWARS_SW_CORE_H
#define SYNDWARS_SW_CORE_H

#include <godot_cpp/classes/ref_counted.hpp>
#include <godot_cpp/variant/dictionary.hpp>
#include <godot_cpp/variant/packed_string_array.hpp>
#include <godot_cpp/variant/string.hpp>

namespace syndwars {

class SWCore : public godot::RefCounted {
    GDCLASS(SWCore, godot::RefCounted)

protected:
    static void _bind_methods();

public:
    SWCore() = default;
    ~SWCore() override = default;

    godot::String get_banner() const;
    godot::Dictionary inspect_mad_file(const godot::String &path) const;
    godot::Dictionary parse_mad_file(const godot::String &path) const;
    godot::Dictionary parse_mad_lights_and_traffic(const godot::String &path) const;
    godot::Dictionary parse_primveh_file(const godot::String &path) const;
    godot::Dictionary parse_level_file(const godot::String &path) const;
    godot::Dictionary load_weapons_config(const godot::String &path) const;
    godot::Dictionary load_people_config(const godot::String &path) const;

    godot::Dictionary list_character_sprite_sets(const godot::String &sprites_root) const;
    godot::Dictionary load_character_sprites(
        const godot::String &sprites_root,
        const godot::String &character_name,
        const godot::PackedStringArray &anim_filter = godot::PackedStringArray(),
        bool create_textures = true
    ) const;

    godot::Dictionary build_terrain_chunks(
        const godot::String &mad_path,
        int chunk_tiles = 16,
        float tile_size_m = 4.0f
    ) const;

    godot::Dictionary build_terrain_v2_chunks(
        const godot::String &mad_path,
        int chunk_tiles = 16,
        float tile_size_m = 4.0f,
        int height_smooth_passes = 2,
        int splat_blur_passes = 1
    ) const;

    godot::Dictionary build_map_objects(
        const godot::String &mad_path,
        float tile_size_m = 4.0f,
        bool build_collisions = true
    ) const;

    godot::Dictionary build_primveh_meshes(
        const godot::String &primveh_path,
        float tile_size_m = 4.0f
    ) const;

    godot::Dictionary build_map_blueprint(
        const godot::String &mad_path,
        const godot::String &level_path = godot::String(),
        float tile_size_m = 4.0f,
        int height_smooth_passes = 2,
        int splat_blur_passes = 1,
        bool create_textures = true
    ) const;

    godot::Dictionary load_palette(const godot::String &path) const;
    godot::Dictionary load_texture_page(
        const godot::String &tex_path,
        const godot::String &pal_path,
        bool transparent_zero = true,
        bool create_textures = true
    ) const;
    godot::Dictionary load_texture_pack(
        const godot::String &data_dir,
        const godot::String &pal_path,
        bool transparent_zero = true,
        bool create_textures = true
    ) const;
};

} // namespace syndwars

#endif // SYNDWARS_SW_CORE_H
