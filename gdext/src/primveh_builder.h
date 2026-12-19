#ifndef SYNDWARS_PRIMVEH_BUILDER_H
#define SYNDWARS_PRIMVEH_BUILDER_H

#include <godot_cpp/variant/dictionary.hpp>

#include "primveh_parser.h"
#include "terrain_builder.h"

namespace syndwars {

/**
 * Generates Godot ArrayMesh models for all non-empty primitive vehicles in primveh.obj.
 */
godot::Dictionary build_primveh_meshes_dict(
    const PrimVehData &pv,
    float tile_size_m = kDefaultTileSizeMeters
);

} // namespace syndwars

#endif // SYNDWARS_PRIMVEH_BUILDER_H
