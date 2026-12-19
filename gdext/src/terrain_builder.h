#ifndef SYNDWARS_TERRAIN_BUILDER_H
#define SYNDWARS_TERRAIN_BUILDER_H

#include <godot_cpp/variant/dictionary.hpp>

#include "mad_parser.h"

namespace syndwars {

constexpr int kDefaultChunkTiles = 16;
constexpr float kDefaultTileSizeMeters = 4.0f;

enum TerrainSurfaceCategory {
    kSurfaceWater = 0,
    kSurfaceAsphalt = 1,
    kSurfaceConcrete = 2,
    kSurfaceFoliage = 3,
    kSurfaceCategoryCount = 4
};

/**
 * Generates 16x16 ArrayMesh chunks and ConcavePolygonShape3D collision shapes
 * for the 128x128 Syndicate Wars terrain, bucketed by (surface category, texture page).
 */
godot::Dictionary build_terrain_chunks_dict(
    const MadMapData &mad,
    int chunk_tiles = kDefaultChunkTiles,
    float tile_size_m = kDefaultTileSizeMeters
);

} // namespace syndwars

#endif // SYNDWARS_TERRAIN_BUILDER_H
