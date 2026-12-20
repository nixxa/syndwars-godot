#ifndef SYNDWARS_TERRAIN_BUILDER_H
#define SYNDWARS_TERRAIN_BUILDER_H

#include <godot_cpp/variant/dictionary.hpp>

#include "mad_parser.h"
#include "map_blueprint.h"

namespace syndwars {

constexpr int kDefaultChunkTiles = 16;
constexpr float kDefaultTileSizeMeters = 4.0f;

/**
 * Generates 16x16 ArrayMesh chunks and ConcavePolygonShape3D collision shapes
 * for the 128x128 Syndicate Wars terrain, bucketed by (surface category, texture page).
 */
godot::Dictionary build_terrain_chunks_dict(
    const MadMapData &mad,
    int chunk_tiles = kDefaultChunkTiles,
    float tile_size_m = kDefaultTileSizeMeters
);

/**
 * Generates single-surface-per-chunk TerrainV2 ArrayMesh chunks and collision shapes
 * from MapBlueprint smoothed heights and global splat UVs.
 */
godot::Dictionary build_terrain_v2_chunks_dict(
    const MadMapData &mad,
    int chunk_tiles = kDefaultChunkTiles,
    float tile_size_m = kDefaultTileSizeMeters,
    int height_smooth_passes = 2,
    int splat_blur_passes = 1
);

} // namespace syndwars

#endif // SYNDWARS_TERRAIN_BUILDER_H
