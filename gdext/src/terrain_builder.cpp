#include "terrain_builder.h"

#include <algorithm>
#include <array>
#include <vector>

#include <godot_cpp/classes/concave_polygon_shape3d.hpp>

#include "mesh_utils.h"

namespace syndwars {

namespace {

inline float tile_altitude_meters(const MadMapData &mad, int tx, int tz, float alt_step_m) {
    const int cx = std::clamp(tx, 0, kMapGridWidth - 1);
    const int cz = std::clamp(tz, 0, kMapGridHeight - 1);
    const MyMapElement &el = mad.map_elements[static_cast<size_t>(cz * kMapGridWidth + cx)];
    return static_cast<float>(el.alt) * alt_step_m;
}

constexpr size_t kTerrainBucketCount = static_cast<size_t>(kSurfaceCategoryCount) * static_cast<size_t>(kSurfaceBucketCount);

godot::Ref<godot::ArrayMesh> build_categorized_terrain_mesh(
    const std::array<SurfaceBucket, kTerrainBucketCount> &buckets,
    godot::PackedInt32Array &out_surface_pages,
    godot::PackedInt32Array &out_surface_categories
) {
    godot::Ref<godot::ArrayMesh> mesh;
    mesh.instantiate();
    out_surface_pages.clear();
    out_surface_categories.clear();

    for (int cat = 0; cat < kSurfaceCategoryCount; ++cat) {
        for (int page_b = 0; page_b < kSurfaceBucketCount; ++page_b) {
            const SurfaceBucket &bucket = buckets[static_cast<size_t>(cat) * static_cast<size_t>(kSurfaceBucketCount) + static_cast<size_t>(page_b)];
            if (bucket.vertices.empty()) {
                continue;
            }
            godot::Array arrays;
            arrays.resize(godot::Mesh::ARRAY_MAX);
            arrays[godot::Mesh::ARRAY_VERTEX] = to_packed_array<godot::PackedVector3Array>(bucket.vertices);
            arrays[godot::Mesh::ARRAY_NORMAL] = to_packed_array<godot::PackedVector3Array>(bucket.normals);
            arrays[godot::Mesh::ARRAY_TEX_UV] = to_packed_array<godot::PackedVector2Array>(bucket.uvs);

            mesh->add_surface_from_arrays(godot::Mesh::PRIMITIVE_TRIANGLES, arrays);
            out_surface_pages.append(page_b < kMaxTexturePages ? static_cast<int32_t>(page_b) : -1);
            out_surface_categories.append(static_cast<int32_t>(cat));
        }
    }

    return mesh;
}

} // namespace

godot::Dictionary build_terrain_chunks_dict(
    const MadMapData &mad,
    int chunk_tiles,
    float tile_size_m
) {
    godot::Dictionary result;
    if (mad.map_elements.size() != static_cast<size_t>(kMapTileCount)) {
        result["ok"] = false;
        result["error"] = "Invalid map_elements count (expected 16384)";
        return result;
    }
    if (chunk_tiles <= 0 || (kMapGridWidth % chunk_tiles) != 0 || (kMapGridHeight % chunk_tiles) != 0) {
        result["ok"] = false;
        result["error"] = "chunk_tiles must evenly divide 128";
        return result;
    }
    if (tile_size_m <= 0.0f) {
        result["ok"] = false;
        result["error"] = "tile_size_m must be positive";
        return result;
    }

    const int chunks_x = kMapGridWidth / chunk_tiles;
    const int chunks_z = kMapGridHeight / chunk_tiles;
    const float alt_step_m = tile_size_m / 32.0f;

    godot::Array chunks_arr;
    std::array<int, kSurfaceCategoryCount> category_counts{};
    int total_triangles = 0;
    int total_surfaces = 0;

    for (int cz = 0; cz < chunks_z; ++cz) {
        for (int cx = 0; cx < chunks_x; ++cx) {
            std::array<SurfaceBucket, kTerrainBucketCount> buckets;
            std::vector<godot::Vector3> collision_faces;
            collision_faces.reserve(static_cast<size_t>(chunk_tiles) * static_cast<size_t>(chunk_tiles) * 6);

            const int tx_start = cx * chunk_tiles;
            const int tz_start = cz * chunk_tiles;
            const int tx_end = tx_start + chunk_tiles;
            const int tz_end = tz_start + chunk_tiles;

            godot::Vector3 bounds_min(
                static_cast<float>(tx_start) * tile_size_m,
                1e9f,
                static_cast<float>(tz_start) * tile_size_m
            );
            godot::Vector3 bounds_max(
                static_cast<float>(tx_end) * tile_size_m,
                -1e9f,
                static_cast<float>(tz_end) * tile_size_m
            );

            for (int tz = tz_start; tz < tz_end; ++tz) {
                for (int tx = tx_start; tx < tx_end; ++tx) {
                    const MyMapElement &el = mad.map_elements[static_cast<size_t>(tz * kMapGridWidth + tx)];

                    const float y0 = tile_altitude_meters(mad, tx, tz, alt_step_m);
                    const float y1 = tile_altitude_meters(mad, tx + 1, tz, alt_step_m);
                    const float y2 = tile_altitude_meters(mad, tx + 1, tz + 1, alt_step_m);
                    const float y3 = tile_altitude_meters(mad, tx, tz + 1, alt_step_m);

                    bounds_min.y = std::min({bounds_min.y, y0, y1, y2, y3});
                    bounds_max.y = std::max({bounds_max.y, y0, y1, y2, y3});

                    const float x0 = static_cast<float>(tx) * tile_size_m;
                    const float x1 = static_cast<float>(tx + 1) * tile_size_m;
                    const float z0 = static_cast<float>(tz) * tile_size_m;
                    const float z1 = static_cast<float>(tz + 1) * tile_size_m;

                    const godot::Vector3 p0(x0, y0, z0);
                    const godot::Vector3 p1(x1, y1, z0);
                    const godot::Vector3 p2(x1, y2, z1);
                    const godot::Vector3 p3(x0, y3, z1);

                    godot::Vector2 uv0(0.0f, 0.0f);
                    godot::Vector2 uv1(1.0f, 0.0f);
                    godot::Vector2 uv2(1.0f, 1.0f);
                    godot::Vector2 uv3(0.0f, 1.0f);
                    uint8_t page = kMaxTexturePages;
                    uint8_t tu = 0;
                    uint8_t tv = 0;
                    int page_bucket = kUntexturedBucket;

                    const uint16_t tex_idx = el.texture_index();
                    if (el.texture != 0 && tex_idx < mad.floor_textures.size()) {
                        const SingleFloorTexture &ft = mad.floor_textures[tex_idx];
                        page = ft.page;
                        if (ft.page < kMaxTexturePages) {
                            page_bucket = static_cast<int>(ft.page);
                        }
                        const int u_center = (static_cast<int>(ft.u[0]) + ft.u[1] + ft.u[2] + ft.u[3]) >> 2;
                        const int v_center = (static_cast<int>(ft.v[0]) + ft.v[1] + ft.v[2] + ft.v[3]) >> 2;
                        tu = static_cast<uint8_t>(std::clamp(u_center >> 5, 0, 7));
                        tv = static_cast<uint8_t>(std::clamp(v_center >> 5, 0, 7));

                        uv0 = godot::Vector2(static_cast<float>(ft.u[0]) / 256.0f, static_cast<float>(ft.v[0]) / 256.0f);
                        uv1 = godot::Vector2(static_cast<float>(ft.u[1]) / 256.0f, static_cast<float>(ft.v[1]) / 256.0f);
                        uv2 = godot::Vector2(static_cast<float>(ft.u[2]) / 256.0f, static_cast<float>(ft.v[2]) / 256.0f);
                        uv3 = godot::Vector2(static_cast<float>(ft.u[3]) / 256.0f, static_cast<float>(ft.v[3]) / 256.0f);
                    }

                    const TerrainSurfaceCategory cat = classify_terrain_tile(el, page, tu, tv);
                    ++category_counts[static_cast<size_t>(cat)];

                    const size_t bucket_idx = static_cast<size_t>(cat) * static_cast<size_t>(kSurfaceBucketCount) + static_cast<size_t>(page_bucket);
                    SurfaceBucket &bucket = buckets[bucket_idx];
                    push_triangle(bucket, &collision_faces, p0, p1, p2, uv0, uv1, uv2);
                    push_triangle(bucket, &collision_faces, p0, p2, p3, uv0, uv2, uv3);
                }
            }

            godot::PackedInt32Array surface_pages;
            godot::PackedInt32Array surface_categories;
            godot::Ref<godot::ArrayMesh> mesh = build_categorized_terrain_mesh(buckets, surface_pages, surface_categories);
            total_surfaces += static_cast<int>(surface_pages.size());

            godot::Ref<godot::ConcavePolygonShape3D> shape;
            shape.instantiate();
            shape->set_faces(to_packed_array<godot::PackedVector3Array>(collision_faces));

            const int chunk_tris = static_cast<int>(collision_faces.size() / 3);
            total_triangles += chunk_tris;

            godot::Dictionary chunk_dict;
            chunk_dict["cx"] = cx;
            chunk_dict["cz"] = cz;
            chunk_dict["mesh"] = mesh;
            chunk_dict["collision_shape"] = shape;
            chunk_dict["surface_pages"] = surface_pages;
            chunk_dict["surface_categories"] = surface_categories;
            chunk_dict["triangle_count"] = chunk_tris;
            chunk_dict["bounds_min"] = bounds_min;
            chunk_dict["bounds_max"] = bounds_max;
            chunks_arr.append(chunk_dict);
        }
    }

    godot::Dictionary cat_counts_dict;
    cat_counts_dict["water"] = category_counts[kSurfaceWater];
    cat_counts_dict["asphalt"] = category_counts[kSurfaceAsphalt];
    cat_counts_dict["concrete"] = category_counts[kSurfaceConcrete];
    cat_counts_dict["foliage"] = category_counts[kSurfaceFoliage];

    result["ok"] = true;
    result["error"] = "";
    result["chunk_tiles"] = chunk_tiles;
    result["chunks_x"] = chunks_x;
    result["chunks_z"] = chunks_z;
    result["chunk_count"] = chunks_arr.size();
    result["total_tiles"] = kMapTileCount;
    result["total_triangles"] = total_triangles;
    result["total_surfaces"] = total_surfaces;
    result["tile_size_m"] = tile_size_m;
    result["alt_step_m"] = alt_step_m;
    result["world_size_m"] = static_cast<float>(kMapGridWidth) * tile_size_m;
    result["category_counts"] = cat_counts_dict;
    result["chunks"] = chunks_arr;
    return result;
}

namespace {

inline float bp_height(const MapBlueprintData &bp, int tx, int tz) {
    const int cx = std::clamp(tx, 0, kMapGridWidth - 1);
    const int cz = std::clamp(tz, 0, kMapGridHeight - 1);
    return bp.smooth_heights_m[static_cast<size_t>(cz * kMapGridWidth + cx)];
}

inline float bp_corner_height_for_tile(const MapBlueprintData &bp, int vx, int vz, bool tile_is_water) {
    bool all_match = true;
    float sum = 0.0f;
    int count = 0;
    for (int dz = -1; dz <= 0; ++dz) {
        const int tz = std::clamp(vz + dz, 0, kMapGridHeight - 1);
        for (int dx = -1; dx <= 0; ++dx) {
            const int tx = std::clamp(vx + dx, 0, kMapGridWidth - 1);
            const size_t idx = static_cast<size_t>(tz * kMapGridWidth + tx);
            const bool is_w = (bp.surface_categories[idx] == kSurfaceWater);
            if (is_w == tile_is_water) {
                sum += bp.smooth_heights_m[idx];
                ++count;
            } else {
                all_match = false;
            }
        }
    }
    if (all_match || count == 0) {
        return bp_height(bp, vx, vz);
    }
    return sum / static_cast<float>(count);
}

inline bool is_water_boundary_corner(const MapBlueprintData &bp, int vx, int vz) {
    int water_hits = 0;
    int total_hits = 0;
    for (int dz = -1; dz <= 0; ++dz) {
        const int tz = std::clamp(vz + dz, 0, kMapGridHeight - 1);
        for (int dx = -1; dx <= 0; ++dx) {
            const int tx = std::clamp(vx + dx, 0, kMapGridWidth - 1);
            if (bp.surface_categories[static_cast<size_t>(tz * kMapGridWidth + tx)] == kSurfaceWater) {
                ++water_hits;
            }
            ++total_hits;
        }
    }
    return water_hits > 0 && water_hits < total_hits;
}

inline godot::Vector3 smooth_corner_normal(const MapBlueprintData &bp, int vx, int vz, float tile_size_m) {
    const float hl = bp_height(bp, vx - 1, vz);
    const float hr = bp_height(bp, vx + 1, vz);
    const float hu = bp_height(bp, vx, vz - 1);
    const float hd = bp_height(bp, vx, vz + 1);
    godot::Vector3 n(hl - hr, 2.0f * tile_size_m, hu - hd);
    const float len_sq = n.length_squared();
    if (len_sq > 1e-12f) {
        return n / std::sqrt(len_sq);
    }
    return godot::Vector3(0.0f, 1.0f, 0.0f);
}

inline godot::Vector3 flat_tri_normal(const godot::Vector3 &a, const godot::Vector3 &b, const godot::Vector3 &c) {
    godot::Vector3 n = (c - a).cross(b - a);
    const float len_sq = n.length_squared();
    if (len_sq > 1e-12f) {
        return n / std::sqrt(len_sq);
    }
    return godot::Vector3(0.0f, 1.0f, 0.0f);
}

} // namespace

godot::Dictionary build_terrain_v2_chunks_dict(
    const MadMapData &mad,
    int chunk_tiles,
    float tile_size_m,
    int height_smooth_passes,
    int splat_blur_passes
) {
    godot::Dictionary result;
    if (mad.map_elements.size() != static_cast<size_t>(kMapTileCount)) {
        result["ok"] = false;
        result["error"] = "Invalid map_elements count (expected 16384)";
        return result;
    }
    if (chunk_tiles <= 0 || (kMapGridWidth % chunk_tiles) != 0 || (kMapGridHeight % chunk_tiles) != 0) {
        result["ok"] = false;
        result["error"] = "chunk_tiles must evenly divide 128";
        return result;
    }
    if (tile_size_m <= 0.0f) {
        result["ok"] = false;
        result["error"] = "tile_size_m must be positive";
        return result;
    }

    MapBlueprintConfig cfg;
    cfg.tile_size_m = tile_size_m;
    cfg.height_smooth_passes = height_smooth_passes;
    cfg.splat_blur_passes = splat_blur_passes;

    MapBlueprintData bp;
    std::string bp_error;
    if (!build_map_blueprint(mad, nullptr, cfg, bp, bp_error)) {
        result["ok"] = false;
        result["error"] = godot::String(bp_error.c_str());
        return result;
    }

    const int chunks_x = kMapGridWidth / chunk_tiles;
    const int chunks_z = kMapGridHeight / chunk_tiles;
    const float world_size_m = bp.world_size_m;

    godot::Array chunks_arr;
    int total_triangles = 0;

    for (int cz = 0; cz < chunks_z; ++cz) {
        for (int cx = 0; cx < chunks_x; ++cx) {
            SurfaceBucket bucket;
            std::vector<godot::Vector3> collision_faces;
            const size_t expected_verts = static_cast<size_t>(chunk_tiles) * static_cast<size_t>(chunk_tiles) * 6;
            bucket.vertices.reserve(expected_verts);
            bucket.normals.reserve(expected_verts);
            bucket.uvs.reserve(expected_verts);
            collision_faces.reserve(expected_verts);

            const int tx_start = cx * chunk_tiles;
            const int tz_start = cz * chunk_tiles;
            const int tx_end = tx_start + chunk_tiles;
            const int tz_end = tz_start + chunk_tiles;

            godot::Vector3 bounds_min(
                static_cast<float>(tx_start) * tile_size_m,
                1e9f,
                static_cast<float>(tz_start) * tile_size_m
            );
            godot::Vector3 bounds_max(
                static_cast<float>(tx_end) * tile_size_m,
                -1e9f,
                static_cast<float>(tz_end) * tile_size_m
            );

            for (int tz = tz_start; tz < tz_end; ++tz) {
                for (int tx = tx_start; tx < tx_end; ++tx) {
                    const size_t tile_idx = static_cast<size_t>(tz * kMapGridWidth + tx);
                    const bool tile_is_water = (bp.surface_categories[tile_idx] == kSurfaceWater);
                    const float y0 = bp_corner_height_for_tile(bp, tx, tz, tile_is_water);
                    const float y1 = bp_corner_height_for_tile(bp, tx + 1, tz, tile_is_water);
                    const float y2 = bp_corner_height_for_tile(bp, tx + 1, tz + 1, tile_is_water);
                    const float y3 = bp_corner_height_for_tile(bp, tx, tz + 1, tile_is_water);

                    const float min_y = std::min({y0, y1, y2, y3});
                    const float max_y = std::max({y0, y1, y2, y3});
                    bounds_min.y = std::min(bounds_min.y, min_y);
                    bounds_max.y = std::max(bounds_max.y, max_y);

                    const float x0 = static_cast<float>(tx) * tile_size_m;
                    const float x1 = static_cast<float>(tx + 1) * tile_size_m;
                    const float z0 = static_cast<float>(tz) * tile_size_m;
                    const float z1 = static_cast<float>(tz + 1) * tile_size_m;

                    const godot::Vector3 p0(x0, y0, z0);
                    const godot::Vector3 p1(x1, y1, z0);
                    const godot::Vector3 p2(x1, y2, z1);
                    const godot::Vector3 p3(x0, y3, z1);

                    const godot::Vector2 uv0(x0 / world_size_m, z0 / world_size_m);
                    const godot::Vector2 uv1(x1 / world_size_m, z0 / world_size_m);
                    const godot::Vector2 uv2(x1 / world_size_m, z1 / world_size_m);
                    const godot::Vector2 uv3(x0 / world_size_m, z1 / world_size_m);

                    const bool steep_tile = (max_y - min_y) > 2.0f;
                    const bool edge0 = steep_tile || is_water_boundary_corner(bp, tx, tz);
                    const bool edge1 = steep_tile || is_water_boundary_corner(bp, tx + 1, tz);
                    const bool edge2 = steep_tile || is_water_boundary_corner(bp, tx + 1, tz + 1);
                    const bool edge3 = steep_tile || is_water_boundary_corner(bp, tx, tz + 1);

                    const godot::Vector3 flat0 = flat_tri_normal(p0, p1, p2);
                    const godot::Vector3 flat1 = flat_tri_normal(p0, p2, p3);

                    const godot::Vector3 n0_a = edge0 ? flat0 : smooth_corner_normal(bp, tx, tz, tile_size_m);
                    const godot::Vector3 n1_a = edge1 ? flat0 : smooth_corner_normal(bp, tx + 1, tz, tile_size_m);
                    const godot::Vector3 n2_a = edge2 ? flat0 : smooth_corner_normal(bp, tx + 1, tz + 1, tile_size_m);

                    const godot::Vector3 n0_b = edge0 ? flat1 : smooth_corner_normal(bp, tx, tz, tile_size_m);
                    const godot::Vector3 n2_b = edge2 ? flat1 : smooth_corner_normal(bp, tx + 1, tz + 1, tile_size_m);
                    const godot::Vector3 n3_b = edge3 ? flat1 : smooth_corner_normal(bp, tx, tz + 1, tile_size_m);

                    bucket.vertices.push_back(p0);
                    bucket.vertices.push_back(p1);
                    bucket.vertices.push_back(p2);
                    bucket.normals.push_back(n0_a);
                    bucket.normals.push_back(n1_a);
                    bucket.normals.push_back(n2_a);
                    bucket.uvs.push_back(uv0);
                    bucket.uvs.push_back(uv1);
                    bucket.uvs.push_back(uv2);

                    bucket.vertices.push_back(p0);
                    bucket.vertices.push_back(p2);
                    bucket.vertices.push_back(p3);
                    bucket.normals.push_back(n0_b);
                    bucket.normals.push_back(n2_b);
                    bucket.normals.push_back(n3_b);
                    bucket.uvs.push_back(uv0);
                    bucket.uvs.push_back(uv2);
                    bucket.uvs.push_back(uv3);

                    collision_faces.push_back(p0);
                    collision_faces.push_back(p1);
                    collision_faces.push_back(p2);
                    collision_faces.push_back(p0);
                    collision_faces.push_back(p2);
                    collision_faces.push_back(p3);

                    // Emit watertight vertical concrete canal walls along land -> water transitions.
                    if (!tile_is_water) {
                        struct CliffEdge {
                            int dx;
                            int dz;
                            float ax;
                            float az;
                            float bx;
                            float bz;
                            float y_top_a;
                            float y_top_b;
                            int vax;
                            int vaz;
                            int vbx;
                            int vbz;
                        };
                        const CliffEdge edges[4] = {
                            { 1,  0, x1, z1, x1, z0, y2, y1, tx + 1, tz + 1, tx + 1, tz},
                            {-1,  0, x0, z0, x0, z1, y0, y3, tx,     tz,     tx,     tz + 1},
                            { 0,  1, x0, z1, x1, z1, y3, y2, tx,     tz + 1, tx + 1, tz + 1},
                            { 0, -1, x1, z0, x0, z0, y1, y0, tx + 1, tz,     tx,     tz},
                        };
                        const godot::Vector2 land_uv((x0 + 0.5f * tile_size_m) / world_size_m, (z0 + 0.5f * tile_size_m) / world_size_m);
                        for (const CliffEdge &ce : edges) {
                            const int nx = tx + ce.dx;
                            const int nz = tz + ce.dz;
                            if (nx < 0 || nx >= kMapGridWidth || nz < 0 || nz >= kMapGridHeight) {
                                continue;
                            }
                            if (bp.surface_categories[static_cast<size_t>(nz * kMapGridWidth + nx)] != kSurfaceWater) {
                                continue;
                            }
                            const float y_bot_a = bp_corner_height_for_tile(bp, ce.vax, ce.vaz, true) - 0.15f;
                            const float y_bot_b = bp_corner_height_for_tile(bp, ce.vbx, ce.vbz, true) - 0.15f;
                            bounds_min.y = std::min(bounds_min.y, std::min(y_bot_a, y_bot_b));
                            const godot::Vector3 wa(ce.ax, ce.y_top_a, ce.az);
                            const godot::Vector3 wb(ce.bx, ce.y_top_b, ce.bz);
                            const godot::Vector3 wc(ce.bx, y_bot_b, ce.bz);
                            const godot::Vector3 wd(ce.ax, y_bot_a, ce.az);
                            const godot::Vector3 wn(static_cast<float>(ce.dx), 0.0f, static_cast<float>(ce.dz));

                            bucket.vertices.push_back(wa);
                            bucket.vertices.push_back(wb);
                            bucket.vertices.push_back(wc);
                            bucket.normals.push_back(wn);
                            bucket.normals.push_back(wn);
                            bucket.normals.push_back(wn);
                            bucket.uvs.push_back(land_uv);
                            bucket.uvs.push_back(land_uv);
                            bucket.uvs.push_back(land_uv);

                            bucket.vertices.push_back(wa);
                            bucket.vertices.push_back(wc);
                            bucket.vertices.push_back(wd);
                            bucket.normals.push_back(wn);
                            bucket.normals.push_back(wn);
                            bucket.normals.push_back(wn);
                            bucket.uvs.push_back(land_uv);
                            bucket.uvs.push_back(land_uv);
                            bucket.uvs.push_back(land_uv);

                            collision_faces.push_back(wa);
                            collision_faces.push_back(wb);
                            collision_faces.push_back(wc);
                            collision_faces.push_back(wa);
                            collision_faces.push_back(wc);
                            collision_faces.push_back(wd);
                        }
                    }
                }
            }

            godot::Array arrays;
            arrays.resize(godot::Mesh::ARRAY_MAX);
            arrays[godot::Mesh::ARRAY_VERTEX] = to_packed_array<godot::PackedVector3Array>(bucket.vertices);
            arrays[godot::Mesh::ARRAY_NORMAL] = to_packed_array<godot::PackedVector3Array>(bucket.normals);
            arrays[godot::Mesh::ARRAY_TEX_UV] = to_packed_array<godot::PackedVector2Array>(bucket.uvs);

            godot::Ref<godot::ArrayMesh> mesh;
            mesh.instantiate();
            mesh->add_surface_from_arrays(godot::Mesh::PRIMITIVE_TRIANGLES, arrays);

            godot::Ref<godot::ConcavePolygonShape3D> shape;
            shape.instantiate();
            shape->set_faces(to_packed_array<godot::PackedVector3Array>(collision_faces));

            const int chunk_tris = static_cast<int>(collision_faces.size() / 3);
            total_triangles += chunk_tris;

            godot::Dictionary chunk_dict;
            chunk_dict["cx"] = cx;
            chunk_dict["cz"] = cz;
            chunk_dict["mesh"] = mesh;
            chunk_dict["collision_shape"] = shape;
            chunk_dict["triangle_count"] = chunk_tris;
            chunk_dict["bounds_min"] = bounds_min;
            chunk_dict["bounds_max"] = bounds_max;
            chunks_arr.append(chunk_dict);
        }
    }

    godot::Dictionary cat_counts_dict;
    cat_counts_dict["water"] = bp.category_counts[kSurfaceWater];
    cat_counts_dict["asphalt"] = bp.category_counts[kSurfaceAsphalt];
    cat_counts_dict["concrete"] = bp.category_counts[kSurfaceConcrete];
    cat_counts_dict["foliage"] = bp.category_counts[kSurfaceFoliage];

    result["ok"] = true;
    result["error"] = "";
    result["chunk_tiles"] = chunk_tiles;
    result["chunks_x"] = chunks_x;
    result["chunks_z"] = chunks_z;
    result["chunk_count"] = chunks_arr.size();
    result["total_tiles"] = kMapTileCount;
    result["total_triangles"] = total_triangles;
    result["total_surfaces"] = chunks_arr.size();
    result["tile_size_m"] = tile_size_m;
    result["alt_step_m"] = bp.alt_step_m;
    result["world_size_m"] = world_size_m;
    result["category_counts"] = cat_counts_dict;
    result["chunks"] = chunks_arr;
    return result;
}

} // namespace syndwars
