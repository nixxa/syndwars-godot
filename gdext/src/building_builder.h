#ifndef SYNDWARS_BUILDING_BUILDER_H
#define SYNDWARS_BUILDING_BUILDER_H

#include <godot_cpp/variant/dictionary.hpp>

#include "mad_parser.h"
#include "terrain_builder.h"

namespace syndwars {

/**
 * Generates ArrayMesh and optional ConcavePolygonShape3D collision data
 * for all non-empty SingleObject buildings and props in a .MAD map.
 */
godot::Dictionary build_map_objects_dict(
    const MadMapData &mad,
    float tile_size_m = kDefaultTileSizeMeters,
    bool build_collisions = true
);

} // namespace syndwars

#endif // SYNDWARS_BUILDING_BUILDER_H
