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

inline TerrainSurfaceCategory classify_terrain_tile(
    const MyMapElement &el,
    uint8_t page,
    uint8_t tu,
    uint8_t tv
) {
    if ((el.flags & 0x50u) != 0 || (page == 2 && tu >= 2 && tu <= 4 && tv == 2 && el.alt <= -24)) {
        return kSurfaceWater;
    }
    if (page == 0 && ((tu == 1 && tv == 5) || (tu == 0 && tv == 5) || (tu == 2 && tv == 1) || (tu == 0 && tv == 4))) {
        return kSurfaceFoliage;
    }
    if ((page == 0 && ((tu == 5 && tv == 1) || (tu == 1 && tv == 1) || (tu == 1 && tv == 3)))
        || (page == 2 && tu == 1 && tv == 0)) {
        return kSurfaceAsphalt;
    }
    return kSurfaceConcrete;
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

} // namespace syndwars
