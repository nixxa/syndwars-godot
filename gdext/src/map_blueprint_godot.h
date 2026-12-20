#ifndef SYNDWARS_MAP_BLUEPRINT_GODOT_H
#define SYNDWARS_MAP_BLUEPRINT_GODOT_H

#include <godot_cpp/variant/dictionary.hpp>

#include "map_blueprint.h"

namespace syndwars {

/**
 * Converts a pure C++ MapBlueprintData structure into a Godot Dictionary
 * with Packed arrays, RGBA8 splat image/texture, RF height image/texture,
 * and semantic dictionaries for buildings, lights, traffic, spawns, objectives, and commands.
 */
godot::Dictionary build_map_blueprint_dict(const MapBlueprintData &bp, bool create_textures = true);

} // namespace syndwars

#endif // SYNDWARS_MAP_BLUEPRINT_GODOT_H
