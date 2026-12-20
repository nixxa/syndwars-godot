#include "map_blueprint.h"

#include <algorithm>
#include <array>
#include <cmath>
#include <limits>
#include <unordered_set>

namespace syndwars {

namespace {

struct Vec3f {
    float x = 0.0f;
    float y = 0.0f;
    float z = 0.0f;
};

inline Vec3f cross_vec3(const Vec3f &a, const Vec3f &b) {
    return {
        a.y * b.z - a.z * b.y,
        a.z * b.x - a.x * b.z,
        a.x * b.y - a.y * b.x,
    };
}

inline Vec3f sub_vec3(const Vec3f &a, const Vec3f &b) {
    return {a.x - b.x, a.y - b.y, a.z - b.z};
}

inline float sample_height_grid(
    const std::vector<float> &heights_m,
    float world_x,
    float world_z,
    float tile_size_m
) {
    if (heights_m.size() < static_cast<size_t>(kMapTileCount)) {
        return 0.0f;
    }
    const int tx = std::clamp(static_cast<int>(std::floor(world_x / tile_size_m)), 0, kMapGridWidth - 1);
    const int tz = std::clamp(static_cast<int>(std::floor(world_z / tile_size_m)), 0, kMapGridHeight - 1);
    return heights_m[static_cast<size_t>(tz * kMapGridWidth + tx)];
}

inline bool read_world_point(
    const std::vector<SinglePoint> &points,
    int16_t idx,
    const SingleObject &obj,
    float unit_scale,
    Vec3f &out
) {
    if (idx < 0 || static_cast<size_t>(idx) >= points.size()) {
        return false;
    }
    const SinglePoint &pt = points[static_cast<size_t>(idx)];
    out.x = (static_cast<float>(obj.map_x) + static_cast<float>(pt.x)) * unit_scale;
    out.y = (static_cast<float>(obj.offset_y) + static_cast<float>(pt.y)) * unit_scale;
    out.z = (static_cast<float>(obj.map_z) + static_cast<float>(pt.z)) * unit_scale;
    return true;
}

inline std::string classify_building_archetype(
    float min_y,
    float max_y,
    float ground_y,
    float size_x,
    float size_y,
    float size_z,
    int water_tiles,
    int total_tiles,
    bool center_is_water,
    int face_count
) {
    const float max_horiz = std::max(size_x, size_z);
    if (water_tiles == 0 && min_y >= -0.5f && min_y <= 0.5f && min_y > ground_y + 1.5f
        && size_y >= 8.0f && max_horiz >= 20.0f && face_count >= 30) {
        return "gate_arch";
    }
    if (min_y > ground_y + 1.5f) {
        return "bridge_or_overpass";
    }
    if (water_tiles > 0 && (center_is_water || water_tiles * 4 >= total_tiles) && max_y <= 3.0f && size_y <= 9.0f) {
        return "bridge_or_overpass";
    }
    if (center_is_water && water_tiles == total_tiles && face_count <= 8) {
        return "bridge_or_overpass";
    }
    if (size_y >= 16.0f) {
        return "tower";
    }
    if (max_horiz >= 16.0f && size_y >= 6.0f) {
        return "plaza_block";
    }
    if (size_y >= 6.0f) {
        return "commercial";
    }
    if (max_horiz < 8.0f) {
        return "kiosk_or_prop";
    }
    return "low_building";
}

inline std::string role_for_person_subtype(uint8_t sub_type) {
    switch (sub_type) {
        case 1:
        case 2:
            return "agent";
        case 8:
            return "police";
        case 3:
        case 6:
        case 7:
        case 9:
        case 10:
        case 11:
        case 12:
            return "enemy";
        default:
            return "civilian";
    }
}

void build_terrain_semantics(
    const MadMapData &mad,
    const MapBlueprintConfig &cfg,
    MapBlueprintData &out
) {
    const float alt_step_m = cfg.tile_size_m / 32.0f;
    out.grid_width = kMapGridWidth;
    out.grid_height = kMapGridHeight;
    out.tile_size_m = cfg.tile_size_m;
    out.alt_step_m = alt_step_m;
    out.world_size_m = static_cast<float>(kMapGridWidth) * cfg.tile_size_m;

    out.raw_heights_m.resize(kMapTileCount);
    out.surface_categories.resize(kMapTileCount);
    out.category_counts.fill(0);

    float min_h = std::numeric_limits<float>::max();
    float max_h = std::numeric_limits<float>::lowest();

    std::vector<float> splat_weights(static_cast<size_t>(kMapTileCount) * kSurfaceCategoryCount, 0.0f);

    for (int tz = 0; tz < kMapGridHeight; ++tz) {
        for (int tx = 0; tx < kMapGridWidth; ++tx) {
            const size_t idx = static_cast<size_t>(tz * kMapGridWidth + tx);
            const MyMapElement &el = mad.map_elements[idx];

            uint8_t page = kMaxTexturePages;
            uint8_t tu = 0;
            uint8_t tv = 0;
            const uint16_t tex_idx = el.texture_index();
            if (el.texture != 0 && tex_idx < mad.floor_textures.size()) {
                const SingleFloorTexture &ft = mad.floor_textures[tex_idx];
                page = ft.page;
                const int u_center = (static_cast<int>(ft.u[0]) + ft.u[1] + ft.u[2] + ft.u[3]) >> 2;
                const int v_center = (static_cast<int>(ft.v[0]) + ft.v[1] + ft.v[2] + ft.v[3]) >> 2;
                tu = static_cast<uint8_t>(std::clamp(u_center >> 5, 0, 7));
                tv = static_cast<uint8_t>(std::clamp(v_center >> 5, 0, 7));
            }

            const TerrainSurfaceCategory cat = classify_terrain_tile(el, page, tu, tv);
            const float h = static_cast<float>(el.alt) * alt_step_m - (cat == kSurfaceWater ? 2.2f : 0.0f);
            out.raw_heights_m[idx] = h;
            min_h = std::min(min_h, h);
            max_h = std::max(max_h, h);

            out.surface_categories[idx] = static_cast<uint8_t>(cat);
            ++out.category_counts[static_cast<size_t>(cat)];
            splat_weights[idx * kSurfaceCategoryCount + static_cast<size_t>(cat)] = 1.0f;
        }
    }

    // Flatten artificial sharp-edged island perimeter embankments (e.g. around gated compounds)
    // to normal ground level (0.0m) and mark them for 3D concrete perimeter fences.
    out.perimeter_fence_mask.assign(kMapTileCount, 0);
    {
        std::vector<uint8_t> visited(kMapTileCount, 0);
        std::vector<size_t> comp;
        std::vector<size_t> queue;
        for (int tz = 0; tz < kMapGridHeight; ++tz) {
            for (int tx = 0; tx < kMapGridWidth; ++tx) {
                const size_t start_idx = static_cast<size_t>(tz * kMapGridWidth + tx);
                if (visited[start_idx] || out.surface_categories[start_idx] == kSurfaceWater
                    || out.raw_heights_m[start_idx] < 4.5f) {
                    continue;
                }
                comp.clear();
                queue.clear();
                visited[start_idx] = 1;
                queue.push_back(start_idx);
                bool has_sharp_cliff = false;
                bool all_thin_berm = true;
                static constexpr int kCard[4][2] = {{1, 0}, {-1, 0}, {0, 1}, {0, -1}};
                size_t q_head = 0;
                while (q_head < queue.size()) {
                    const size_t cidx = queue[q_head++];
                    comp.push_back(cidx);
                    const int cx = static_cast<int>(cidx % kMapGridWidth);
                    const int cz = static_cast<int>(cidx / kMapGridWidth);
                    bool near_low_land = false;
                    for (int dz = -2; dz <= 2 && !near_low_land; ++dz) {
                        const int nz = cz + dz;
                        if (nz < 0 || nz >= kMapGridHeight) {
                            continue;
                        }
                        for (int dx = -2; dx <= 2; ++dx) {
                            const int nx = cx + dx;
                            if (nx < 0 || nx >= kMapGridWidth) {
                                continue;
                            }
                            const size_t nidx = static_cast<size_t>(nz * kMapGridWidth + nx);
                            if (out.surface_categories[nidx] != kSurfaceWater && out.raw_heights_m[nidx] <= 1.0f) {
                                near_low_land = true;
                                break;
                            }
                        }
                    }
                    if (!near_low_land) {
                        all_thin_berm = false;
                    }
                    for (const auto &d : kCard) {
                        const int nx = cx + d[0];
                        const int nz = cz + d[1];
                        if (nx < 0 || nx >= kMapGridWidth || nz < 0 || nz >= kMapGridHeight) {
                            continue;
                        }
                        const size_t nidx = static_cast<size_t>(nz * kMapGridWidth + nx);
                        if (out.surface_categories[nidx] == kSurfaceWater) {
                            continue;
                        }
                        if (out.raw_heights_m[nidx] <= 1.0f) {
                            has_sharp_cliff = true;
                        } else if (!visited[nidx] && out.raw_heights_m[nidx] >= 4.5f) {
                            visited[nidx] = 1;
                            queue.push_back(nidx);
                        }
                    }
                }
                if (has_sharp_cliff && all_thin_berm) {
                    for (const size_t fidx : comp) {
                        out.perimeter_fence_mask[fidx] = 1;
                        out.raw_heights_m[fidx] = 0.0f;
                    }
                }
            }
        }
    }

    // Flatten sloped canal embankments on raw_heights_m so horizontal land (sidewalk/foliage)
    // extends cleanly to the canal brink with a crisp vertical drop into the water.
    {
        std::vector<uint8_t> near_water(kMapTileCount, 0);
        for (int tz = 0; tz < kMapGridHeight; ++tz) {
            for (int tx = 0; tx < kMapGridWidth; ++tx) {
                const size_t idx = static_cast<size_t>(tz * kMapGridWidth + tx);
                if (out.surface_categories[idx] == kSurfaceWater) {
                    continue;
                }
                bool adj_water = false;
                for (int dz = -2; dz <= 2 && !adj_water; ++dz) {
                    const int nz = tz + dz;
                    if (nz < 0 || nz >= kMapGridHeight) {
                        continue;
                    }
                    for (int dx = -2; dx <= 2; ++dx) {
                        const int nx = tx + dx;
                        if (nx < 0 || nx >= kMapGridWidth) {
                            continue;
                        }
                        if (out.surface_categories[static_cast<size_t>(nz * kMapGridWidth + nx)] == kSurfaceWater) {
                            adj_water = true;
                            break;
                        }
                    }
                }
                near_water[idx] = adj_water ? 1 : 0;
            }
        }

        std::vector<float> next_raw(kMapTileCount);
        for (int pass = 0; pass < 3; ++pass) {
            next_raw = out.raw_heights_m;
            for (int tz = 0; tz < kMapGridHeight; ++tz) {
                for (int tx = 0; tx < kMapGridWidth; ++tx) {
                    const size_t idx = static_cast<size_t>(tz * kMapGridWidth + tx);
                    if (!near_water[idx]) {
                        continue;
                    }
                    float max_land_h = out.raw_heights_m[idx];
                    for (int dz = -1; dz <= 1; ++dz) {
                        const int nz = std::clamp(tz + dz, 0, kMapGridHeight - 1);
                        for (int dx = -1; dx <= 1; ++dx) {
                            const int nx = std::clamp(tx + dx, 0, kMapGridWidth - 1);
                            const size_t nidx = static_cast<size_t>(nz * kMapGridWidth + nx);
                            if (out.surface_categories[nidx] != kSurfaceWater) {
                                max_land_h = std::max(max_land_h, out.raw_heights_m[nidx]);
                            }
                        }
                    }
                    if (max_land_h - out.raw_heights_m[idx] >= 0.4f) {
                        next_raw[idx] = max_land_h;
                    }
                }
            }
            out.raw_heights_m.swap(next_raw);
        }

        min_h = std::numeric_limits<float>::max();
        max_h = std::numeric_limits<float>::lowest();
        for (size_t i = 0; i < static_cast<size_t>(kMapTileCount); ++i) {
            min_h = std::min(min_h, out.raw_heights_m[i]);
            max_h = std::max(max_h, out.raw_heights_m[i]);
        }
    }

    out.min_height_m = min_h;
    out.max_height_m = max_h;

    // Edge-aware 3x3 height smoothing (preserves canal embankments / sharp cliffs and water boundaries).
    out.smooth_heights_m = out.raw_heights_m;
    const int smooth_passes = std::max(0, cfg.height_smooth_passes);
    if (smooth_passes > 0) {
        std::vector<float> next_heights(kMapTileCount);
        static constexpr int kHeightKernel[3][3] = {
            {1, 2, 1},
            {2, 4, 2},
            {1, 2, 1},
        };

        for (int pass = 0; pass < smooth_passes; ++pass) {
            for (int tz = 0; tz < kMapGridHeight; ++tz) {
                for (int tx = 0; tx < kMapGridWidth; ++tx) {
                    const size_t idx = static_cast<size_t>(tz * kMapGridWidth + tx);
                    const float h_center = out.smooth_heights_m[idx];
                    const bool is_water = (out.surface_categories[idx] == kSurfaceWater);

                    float accum = 0.0f;
                    float weight_sum = 0.0f;

                    for (int dz = -1; dz <= 1; ++dz) {
                        const int nz = std::clamp(tz + dz, 0, kMapGridHeight - 1);
                        for (int dx = -1; dx <= 1; ++dx) {
                            const int nx = std::clamp(tx + dx, 0, kMapGridWidth - 1);
                            const size_t nidx = static_cast<size_t>(nz * kMapGridWidth + nx);
                            const bool n_water = (out.surface_categories[nidx] == kSurfaceWater);
                            if (n_water != is_water) {
                                continue;
                            }
                            const float nh = out.smooth_heights_m[nidx];
                            if (std::abs(nh - h_center) > cfg.height_edge_threshold_m) {
                                continue;
                            }
                            const float w = static_cast<float>(kHeightKernel[dz + 1][dx + 1]);
                            accum += nh * w;
                            weight_sum += w;
                        }
                    }

                    next_heights[idx] = (weight_sum > 0.0f) ? (accum / weight_sum) : h_center;
                }
            }
            out.smooth_heights_m.swap(next_heights);
        }
    }

    // 3x3 weighted splat blur so terrain surface transitions blend smoothly without harsh 32x32 squares.
    const int blur_passes = std::max(0, cfg.splat_blur_passes);
    if (blur_passes > 0) {
        std::vector<float> next_splat(splat_weights.size());
        static constexpr int kSplatKernel[3][3] = {
            {1, 2, 1},
            {2, 8, 2},
            {1, 2, 1},
        };

        for (int pass = 0; pass < blur_passes; ++pass) {
            for (int tz = 0; tz < kMapGridHeight; ++tz) {
                for (int tx = 0; tx < kMapGridWidth; ++tx) {
                    const size_t idx = static_cast<size_t>(tz * kMapGridWidth + tx);
                    const bool is_water = (out.surface_categories[idx] == kSurfaceWater);
                    std::array<float, kSurfaceCategoryCount> ch_sum{};
                    float weight_sum = 0.0f;

                    for (int dz = -1; dz <= 1; ++dz) {
                        const int nz = std::clamp(tz + dz, 0, kMapGridHeight - 1);
                        for (int dx = -1; dx <= 1; ++dx) {
                            const int nx = std::clamp(tx + dx, 0, kMapGridWidth - 1);
                            const size_t nidx = static_cast<size_t>(nz * kMapGridWidth + nx);
                            if ((out.surface_categories[nidx] == kSurfaceWater) != is_water) {
                                continue;
                            }
                            const float w = static_cast<float>(kSplatKernel[dz + 1][dx + 1]);
                            for (int c = 0; c < kSurfaceCategoryCount; ++c) {
                                ch_sum[static_cast<size_t>(c)] += splat_weights[nidx * kSurfaceCategoryCount + static_cast<size_t>(c)] * w;
                            }
                            weight_sum += w;
                        }
                    }

                    const float inv = (weight_sum > 0.0f) ? (1.0f / weight_sum) : 1.0f;
                    for (int c = 0; c < kSurfaceCategoryCount; ++c) {
                        next_splat[idx * kSurfaceCategoryCount + static_cast<size_t>(c)] = ch_sum[static_cast<size_t>(c)] * inv;
                    }
                }
            }
            splat_weights.swap(next_splat);
        }
    }

    // Quantize normalized weights to RGBA8 with exact per-texel sum == 255.
    out.splat_rgba.resize(static_cast<size_t>(kMapTileCount) * kSurfaceCategoryCount);
    for (size_t idx = 0; idx < static_cast<size_t>(kMapTileCount); ++idx) {
        std::array<float, kSurfaceCategoryCount> w{};
        float sum = 0.0f;
        int dominant = 0;
        for (int c = 0; c < kSurfaceCategoryCount; ++c) {
            const float val = std::max(0.0f, splat_weights[idx * kSurfaceCategoryCount + static_cast<size_t>(c)]);
            w[static_cast<size_t>(c)] = val;
            sum += val;
            if (val > w[static_cast<size_t>(dominant)]) {
                dominant = c;
            }
        }

        std::array<int, kSurfaceCategoryCount> q{};
        if (sum <= 1e-6f) {
            q[kSurfaceConcrete] = 255;
        } else {
            int q_sum = 0;
            for (int c = 0; c < kSurfaceCategoryCount; ++c) {
                const int qi = std::clamp(static_cast<int>(std::round((w[static_cast<size_t>(c)] / sum) * 255.0f)), 0, 255);
                q[static_cast<size_t>(c)] = qi;
                q_sum += qi;
            }
            q[static_cast<size_t>(dominant)] = std::clamp(q[static_cast<size_t>(dominant)] + (255 - q_sum), 0, 255);
        }

        for (int c = 0; c < kSurfaceCategoryCount; ++c) {
            out.splat_rgba[idx * kSurfaceCategoryCount + static_cast<size_t>(c)] = static_cast<uint8_t>(q[static_cast<size_t>(c)]);
        }
    }
}

void build_building_footprints(
    const MadMapData &mad,
    float tile_size_m,
    float unit_scale,
    MapBlueprintData &out
) {
    out.buildings.clear();
    out.buildings.reserve(mad.objects.size());

    for (size_t obj_idx = 1; obj_idx < mad.objects.size(); ++obj_idx) {
        const SingleObject &obj = mad.objects[obj_idx];
        if (obj.numb_faces == 0 && obj.numb_faces4 == 0) {
            continue;
        }

        Vec3f bmin{std::numeric_limits<float>::max(), std::numeric_limits<float>::max(), std::numeric_limits<float>::max()};
        Vec3f bmax{std::numeric_limits<float>::lowest(), std::numeric_limits<float>::lowest(), std::numeric_limits<float>::lowest()};

        std::unordered_set<int16_t> unique_pts;
        std::array<int, kMaxTexturePages> page_hist{};
        int valid_faces = 0;

        float best_wall_len = 0.0f;
        float best_yaw_rad = 0.0f;

        auto consider_vertex = [&](int16_t pt_idx, const Vec3f &v) {
            unique_pts.insert(pt_idx);
            bmin.x = std::min(bmin.x, v.x);
            bmin.y = std::min(bmin.y, v.y);
            bmin.z = std::min(bmin.z, v.z);
            bmax.x = std::max(bmax.x, v.x);
            bmax.y = std::max(bmax.y, v.y);
            bmax.z = std::max(bmax.z, v.z);
        };

        auto consider_wall_normal = [&](const Vec3f &p0, const Vec3f &p1, const Vec3f &p2) {
            const Vec3f n = cross_vec3(sub_vec3(p2, p0), sub_vec3(p1, p0));
            const float horiz_len = std::sqrt(n.x * n.x + n.z * n.z);
            if (horiz_len > std::abs(n.y) && horiz_len > 1e-4f && horiz_len > best_wall_len) {
                best_wall_len = horiz_len;
                best_yaw_rad = std::atan2(n.x, n.z);
            }
        };

        const size_t f3_start = obj.start_face;
        const size_t f3_end = std::min(f3_start + static_cast<size_t>(obj.numb_faces), mad.object_faces3.size());
        for (size_t fi = f3_start; fi < f3_end; ++fi) {
            const SingleObjectFace3 &f = mad.object_faces3[fi];
            Vec3f p0, p1, p2;
            if (!read_world_point(mad.object_points, f.point_no[0], obj, unit_scale, p0)
                || !read_world_point(mad.object_points, f.point_no[1], obj, unit_scale, p1)
                || !read_world_point(mad.object_points, f.point_no[2], obj, unit_scale, p2)) {
                continue;
            }
            consider_vertex(f.point_no[0], p0);
            consider_vertex(f.point_no[1], p1);
            consider_vertex(f.point_no[2], p2);
            consider_wall_normal(p0, p1, p2);
            if (f.texture < mad.face_textures.size()) {
                const uint8_t page = mad.face_textures[f.texture].page;
                if (page < kMaxTexturePages) {
                    ++page_hist[page];
                }
            }
            ++valid_faces;
        }

        const size_t f4_start = obj.start_face4;
        const size_t f4_end = std::min(f4_start + static_cast<size_t>(obj.numb_faces4), mad.object_faces4.size());
        for (size_t fi = f4_start; fi < f4_end; ++fi) {
            const SingleObjectFace4 &f = mad.object_faces4[fi];
            Vec3f p0, p1, p2, p3;
            if (!read_world_point(mad.object_points, f.point_no[0], obj, unit_scale, p0)
                || !read_world_point(mad.object_points, f.point_no[1], obj, unit_scale, p1)
                || !read_world_point(mad.object_points, f.point_no[2], obj, unit_scale, p2)
                || !read_world_point(mad.object_points, f.point_no[3], obj, unit_scale, p3)) {
                continue;
            }
            consider_vertex(f.point_no[0], p0);
            consider_vertex(f.point_no[1], p1);
            consider_vertex(f.point_no[2], p2);
            consider_vertex(f.point_no[3], p3);
            consider_wall_normal(p0, p1, p2);
            if (f.texture < mad.floor_textures.size()) {
                const uint8_t page = mad.floor_textures[f.texture].page;
                if (page < kMaxTexturePages) {
                    ++page_hist[page];
                }
            }
            ++valid_faces;
        }

        if (valid_faces == 0 || unique_pts.empty()) {
            continue;
        }

        int dominant_page = -1;
        int dominant_hits = 0;
        for (int p = 0; p < kMaxTexturePages; ++p) {
            if (page_hist[static_cast<size_t>(p)] > dominant_hits) {
                dominant_hits = page_hist[static_cast<size_t>(p)];
                dominant_page = p;
            }
        }

        BuildingFootprint fp;
        fp.object_index = static_cast<int>(obj_idx);
        fp.object_no = static_cast<int>(obj.object_no);
        fp.thing_no = static_cast<int>(obj.thing_no);
        fp.world_x = static_cast<float>(obj.map_x) * unit_scale;
        fp.world_y = static_cast<float>(obj.offset_y) * unit_scale;
        fp.world_z = static_cast<float>(obj.map_z) * unit_scale;
        fp.min_x = bmin.x;
        fp.min_y = bmin.y;
        fp.min_z = bmin.z;
        fp.max_x = bmax.x;
        fp.max_y = bmax.y;
        fp.max_z = bmax.z;
        fp.center_x = 0.5f * (bmin.x + bmax.x);
        fp.center_y = 0.5f * (bmin.y + bmax.y);
        fp.center_z = 0.5f * (bmin.z + bmax.z);
        fp.size_x = std::max(0.0f, bmax.x - bmin.x);
        fp.size_y = std::max(0.0f, bmax.y - bmin.y);
        fp.size_z = std::max(0.0f, bmax.z - bmin.z);
        fp.ground_y = sample_height_grid(out.smooth_heights_m, fp.center_x, fp.center_z, tile_size_m);
        fp.yaw_rad = best_yaw_rad;
        fp.floor_count = std::max(1, static_cast<int>(std::round(fp.size_y / 3.5f)));
        fp.face_count = valid_faces;
        fp.vertex_count = static_cast<int>(unique_pts.size());
        fp.dominant_tex_page = dominant_page;
        int tx0 = std::clamp(static_cast<int>(std::floor(fp.min_x / tile_size_m)), 0, kMapGridWidth - 1);
        int tx1 = std::clamp(static_cast<int>(std::floor(fp.max_x / tile_size_m)), 0, kMapGridWidth - 1);
        int tz0 = std::clamp(static_cast<int>(std::floor(fp.min_z / tile_size_m)), 0, kMapGridHeight - 1);
        int tz1 = std::clamp(static_cast<int>(std::floor(fp.max_z / tile_size_m)), 0, kMapGridHeight - 1);
        int water_tiles = 0;
        int total_tiles = 0;
        for (int tz = tz0; tz <= tz1; ++tz) {
            for (int tx = tx0; tx <= tx1; ++tx) {
                ++total_tiles;
                if (out.surface_categories[static_cast<size_t>(tz * kMapGridWidth + tx)] == kSurfaceWater) {
                    ++water_tiles;
                }
            }
        }
        const int cx = std::clamp(static_cast<int>(std::floor(fp.center_x / tile_size_m)), 0, kMapGridWidth - 1);
        const int cz = std::clamp(static_cast<int>(std::floor(fp.center_z / tile_size_m)), 0, kMapGridHeight - 1);
        const bool center_is_water =
            (out.surface_categories[static_cast<size_t>(cz * kMapGridWidth + cx)] == kSurfaceWater);

        fp.archetype = classify_building_archetype(
            fp.min_y,
            fp.max_y,
            fp.ground_y,
            fp.size_x,
            fp.size_y,
            fp.size_z,
            water_tiles,
            total_tiles,
            center_is_water,
            fp.face_count
        );
        out.buildings.push_back(std::move(fp));
    }

    // Promote collinear canal bank ramp/abutment segments that touch a canal road bridge
    // even if their footprint sits a fraction of a meter outside the water tiles.
    for (int pass = 0; pass < 2; ++pass) {
        bool changed = false;
        for (size_t i = 0; i < out.buildings.size(); ++i) {
            BuildingFootprint &b = out.buildings[i];
            if (b.archetype == "bridge_or_overpass" || b.max_y > 3.0f || b.min_y > -2.0f) {
                continue;
            }
            for (size_t j = 0; j < out.buildings.size(); ++j) {
                if (i == j) {
                    continue;
                }
                const BuildingFootprint &br = out.buildings[j];
                if (br.archetype != "bridge_or_overpass" || br.max_y > 3.0f) {
                    continue;
                }
                const float dx = std::abs(b.center_x - br.center_x);
                const float dz = std::abs(b.center_z - br.center_z);
                const bool align_x = (dz <= 1.5f && std::abs(b.size_z - br.size_z) <= 1.5f
                    && dx <= 0.5f * (b.size_x + br.size_x) + 1.5f);
                const bool align_z = (dx <= 1.5f && std::abs(b.size_x - br.size_x) <= 1.5f
                    && dz <= 0.5f * (b.size_z + br.size_z) + 1.5f);
                if (align_x || align_z) {
                    b.archetype = "bridge_or_overpass";
                    changed = true;
                    break;
                }
            }
        }
        if (!changed) {
            break;
        }
    }

    // Suppress inner gate panels strictly enclosed by a city gatehouse archway
    for (size_t i = 0; i < out.buildings.size(); ++i) {
        BuildingFootprint &b = out.buildings[i];
        if (b.archetype == "gate_arch" || b.size_x > 12.0f || b.size_z > 12.0f) {
            continue;
        }
        for (size_t j = 0; j < out.buildings.size(); ++j) {
            if (i == j) {
                continue;
            }
            const BuildingFootprint &ga = out.buildings[j];
            if (ga.archetype != "gate_arch") {
                continue;
            }
            if (b.center_x >= ga.min_x && b.center_x <= ga.max_x
                && b.center_z >= ga.min_z && b.center_z <= ga.max_z) {
                b.archetype = "gate_arch_interior";
                break;
            }
        }
    }

    // Classify ground-touching staircases / access ramps directly attached to elevated bridges.
    for (size_t i = 0; i < out.buildings.size(); ++i) {
        BuildingFootprint &b = out.buildings[i];
        if (b.archetype == "bridge_or_overpass" || b.archetype == "bridge_ramp") {
            continue;
        }
        if (b.min_y > b.ground_y + 0.5f || b.max_y < 2.5f || b.max_y > 9.0f || b.face_count > 12) {
            continue;
        }
        for (size_t j = 0; j < out.buildings.size(); ++j) {
            if (i == j) {
                continue;
            }
            const BuildingFootprint &br = out.buildings[j];
            if (br.archetype != "bridge_or_overpass" || br.max_y <= 3.0f) {
                continue;
            }
            if (std::abs(b.max_y - br.max_y) > 1.5f) {
                continue;
            }
            const float dx = std::abs(b.center_x - br.center_x);
            const float dz = std::abs(b.center_z - br.center_z);
            const bool align_x = (dz <= 1.5f && std::abs(b.size_z - br.size_z) <= 2.0f
                && dx <= 0.5f * (b.size_x + br.size_x) + 1.5f);
            const bool align_z = (dx <= 1.5f && std::abs(b.size_x - br.size_x) <= 2.0f
                && dz <= 0.5f * (b.size_z + br.size_z) + 1.5f);
            if (align_x || align_z) {
                b.archetype = "bridge_ramp";
                break;
            }
        }
    }
}

void build_lights_and_traffic(
    const MadMapData &mad,
    float tile_size_m,
    float unit_scale,
    MapBlueprintData &out
) {
    out.lights.clear();
    out.lights.reserve(mad.full_lights.size());
    for (size_t i = 1; i < mad.full_lights.size(); ++i) {
        const FullLight &fl = mad.full_lights[i];
        if (fl.intensity == 0 && fl.true_intensity == 0) {
            continue;
        }
        const int mag = std::max(std::abs(static_cast<int>(fl.intensity)), std::abs(static_cast<int>(fl.true_intensity)));
        BlueprintLight bl;
        bl.index = static_cast<int>(i);
        bl.raw_x = fl.x;
        bl.raw_y = fl.y;
        bl.raw_z = fl.z;
        bl.world_x = static_cast<float>(fl.x) * unit_scale;
        bl.world_y = static_cast<float>(fl.y) * unit_scale;
        bl.world_z = static_cast<float>(fl.z) * unit_scale;
        bl.intensity = fl.intensity;
        bl.true_intensity = fl.true_intensity;
        bl.command = fl.command;
        bl.flags = fl.flags;
        bl.radius_m = std::clamp(static_cast<float>(mag) * 0.55f, 8.0f, 36.0f);
        if (fl.command != 0) {
            bl.light_kind = "neon_accent";
        } else if (mag >= 16) {
            bl.light_kind = "street_lamp";
        } else {
            bl.light_kind = "ambient_fill";
        }
        out.lights.push_back(std::move(bl));
    }

    out.traffic_nodes.clear();
    out.traffic_nodes.reserve(mad.traffic_nodes.size());
    for (size_t i = 1; i < mad.traffic_nodes.size(); ++i) {
        const TrafficNode &tn = mad.traffic_nodes[i];
        BlueprintTrafficNode node;
        node.index = static_cast<int>(i);
        node.world_x = static_cast<float>(tn.x) * unit_scale;
        node.world_z = static_cast<float>(tn.z) * unit_scale;
        node.world_y = (tn.y == 0)
            ? sample_height_grid(out.smooth_heights_m, node.world_x, node.world_z, tile_size_m)
            : static_cast<float>(tn.y) * unit_scale;
        node.raw_links = tn.link;
        node.link_flags = tn.link_flags;
        node.flags = tn.flags;
        node.gate_link = tn.gate_link;
        for (int k = 0; k < 4; ++k) {
            const int16_t raw = tn.link[static_cast<size_t>(k)];
            if (raw < 0) {
                const size_t target = static_cast<size_t>(-static_cast<int>(raw));
                if (target > 0 && target < mad.traffic_nodes.size()) {
                    node.neighbor_nodes.push_back(static_cast<int>(target));
                }
            }
        }
        out.traffic_nodes.push_back(std::move(node));
    }
}

void build_level_semantics(
    const LevelData &lvl,
    float tile_size_m,
    float unit_scale,
    MapBlueprintData &out
) {
    out.has_level_data = true;
    out.cam_yaw = lvl.cam_yaw;
    out.level_unique_id = lvl.unique_id;
    out.playable_groups = lvl.playable_groups;
    out.person_count = lvl.person_count;
    out.vehicle_count = lvl.vehicle_count;
    out.agent_count = lvl.agent_count;

    out.spawns.clear();
    out.spawns.reserve(lvl.things.size());
    for (size_t i = 0; i < lvl.things.size(); ++i) {
        const LevelThingSpawn &t = lvl.things[i];
        BlueprintSpawn sp;
        sp.index = static_cast<int>(i);
        sp.type = t.type;
        sp.sub_type = t.sub_type;
        sp.world_x = static_cast<float>(t.map_x) * unit_scale;
        sp.world_z = static_cast<float>(t.map_z) * unit_scale;
        sp.world_y = sample_height_grid(out.smooth_heights_m, sp.world_x, sp.world_z, tile_size_m);
        if (t.type == kThingTypePerson) {
            sp.kind = "person";
            sp.role = role_for_person_subtype(t.sub_type);
        } else if (t.type == kThingTypeVehicle) {
            sp.kind = "vehicle";
            sp.role = "vehicle";
        } else {
            sp.kind = "other";
            sp.role = "other";
        }
        sp.yaw_rad = t.has_matrix
            ? static_cast<float>(std::atan2(static_cast<double>(t.matrix[2]), static_cast<double>(t.matrix[8])))
            : 0.0f;
        sp.group = t.group;
        sp.unique_id = t.unique_id;
        sp.thing_offset = t.thing_offset;
        sp.health = t.health;
        sp.speed = t.speed;
        sp.owner = t.owner;
        sp.start_frame = t.start_frame;
        sp.com_head = t.com_head;
        sp.com_cur = t.com_cur;
        sp.current_weapon = t.current_weapon;
        sp.weapons_carried = t.weapons_carried;
        sp.flag = t.flag;
        sp.flag2 = t.flag2;
        out.spawns.push_back(std::move(sp));
    }

    out.objectives.clear();
    out.objectives.reserve(lvl.objectives.size());
    for (size_t i = 0; i < lvl.objectives.size(); ++i) {
        const LevelObjective &o = lvl.objectives[i];
        BlueprintObjective bo;
        bo.index = static_cast<int>(i);
        bo.next = o.next;
        bo.map = o.map;
        bo.level = o.level;
        bo.status = o.status;
        bo.type = o.type;
        bo.flags = o.flags;
        bo.thing = o.thing;
        bo.unique_id = o.unique_id;
        bo.string_index = o.string_index;
        bo.pri = o.pri;
        bo.arg2 = o.arg2;
        bo.obj_text = o.obj_text;
        bo.world_x = static_cast<float>(o.x) * unit_scale;
        bo.world_y = static_cast<float>(o.y) * unit_scale;
        bo.world_z = static_cast<float>(o.z) * unit_scale;
        bo.radius_m = static_cast<float>(o.radius) * unit_scale;
        out.objectives.push_back(std::move(bo));
    }

    out.commands.clear();
    out.commands.reserve(lvl.commands.size());
    for (size_t i = 0; i < lvl.commands.size(); ++i) {
        const LevelCommand &c = lvl.commands[i];
        BlueprintCommand bc;
        bc.index = static_cast<int>(i);
        bc.next = c.next;
        bc.other_thing = c.other_thing;
        bc.type = c.type;
        bc.sub_type = c.sub_type;
        bc.arg1 = c.arg1;
        bc.arg2 = c.arg2;
        bc.time = c.time;
        bc.my_thing = c.my_thing;
        bc.parent = c.parent;
        bc.flags = c.flags;
        bc.world_x = static_cast<float>(c.x) * unit_scale;
        bc.world_y = static_cast<float>(c.y) * unit_scale;
        bc.world_z = static_cast<float>(c.z) * unit_scale;
        out.commands.push_back(std::move(bc));
    }
}

} // namespace

bool build_map_blueprint(
    const MadMapData &mad,
    const LevelData *lvl,
    const MapBlueprintConfig &cfg,
    MapBlueprintData &out,
    std::string &error
) {
    out = MapBlueprintData{};
    if (mad.map_elements.size() != static_cast<size_t>(kMapTileCount)) {
        error = "Invalid map_elements count (expected 16384)";
        return false;
    }
    if (cfg.tile_size_m <= 0.0f) {
        error = "tile_size_m must be positive";
        return false;
    }

    const float unit_scale = cfg.tile_size_m / 256.0f;

    build_terrain_semantics(mad, cfg, out);
    build_building_footprints(mad, cfg.tile_size_m, unit_scale, out);
    build_lights_and_traffic(mad, cfg.tile_size_m, unit_scale, out);

    if (lvl != nullptr) {
        build_level_semantics(*lvl, cfg.tile_size_m, unit_scale, out);
    }

    error.clear();
    return true;
}

} // namespace syndwars
