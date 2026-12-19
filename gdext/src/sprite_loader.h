#ifndef SYNDWARS_SPRITE_LOADER_H
#define SYNDWARS_SPRITE_LOADER_H

#include <string>

#include <godot_cpp/variant/dictionary.hpp>
#include <godot_cpp/variant/packed_string_array.hpp>
#include <godot_cpp/variant/string.hpp>

namespace syndwars {

/**
 * Resolves a logical character role ("agent", "civilian", "police", "enemy", "zealot")
 * or direct folder name to a directory under engine_sprites-32.
 */
std::string resolve_character_folder(const std::string &name);

/**
 * Parses a sprite filename of the form "<anim>_ang<A>_f<F>.png".
 */
bool parse_sprite_filename(
    const std::string &filename,
    std::string &anim,
    int &angle,
    int &frame
);

/**
 * Loads character animations with 8 directions (mirroring angles 5..7 from 3..1 when absent).
 */
godot::Dictionary load_character_sprites_dict(
    const godot::String &sprites_root,
    const godot::String &character_name,
    const godot::PackedStringArray &anim_filter,
    bool create_textures
);

/**
 * Lists all character sprite folders under sprites_root containing *_ang*_f*.png frames.
 */
godot::Dictionary list_character_sprite_sets_dict(const godot::String &sprites_root);

} // namespace syndwars

#endif // SYNDWARS_SPRITE_LOADER_H
