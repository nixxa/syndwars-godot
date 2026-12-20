#ifndef SYNDWARS_MAP_BLUEPRINT_H
#define SYNDWARS_MAP_BLUEPRINT_H

#include <array>
#include <cstdint>
#include <string>
#include <vector>

#include "level_parser.h"
#include "mad_parser.h"

namespace syndwars {

enum TerrainSurfaceCategory {
    kSurfaceWater = 0,
    kSurfaceAsphalt = 1,
    kSurfaceConcrete = 2,
    kSurfaceFoliage = 3,
    kSurfaceCategoryCount = 4
};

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

struct MapBlueprintConfig {
    float tile_size_m = 4.0f;
    int height_smooth_passes = 2;
    int splat_blur_passes = 1;
    float height_edge_threshold_m = 2.0f;
};

struct BuildingFootprint {
    int object_index = 0;
    int object_no = 0;
    int thing_no = 0;

    float world_x = 0.0f;
    float world_y = 0.0f;
    float world_z = 0.0f;

    float min_x = 0.0f;
    float min_y = 0.0f;
    float min_z = 0.0f;
    float max_x = 0.0f;
    float max_y = 0.0f;
    float max_z = 0.0f;

    float center_x = 0.0f;
    float center_y = 0.0f;
    float center_z = 0.0f;
    float size_x = 0.0f;
    float size_y = 0.0f;
    float size_z = 0.0f;

    float ground_y = 0.0f;
    float yaw_rad = 0.0f;
    int floor_count = 1;
    int face_count = 0;
    int vertex_count = 0;
    int dominant_tex_page = -1;
    std::string archetype;
};

struct BlueprintLight {
    int index = 0;
    int raw_x = 0;
    int raw_y = 0;
    int raw_z = 0;
    float world_x = 0.0f;
    float world_y = 0.0f;
    float world_z = 0.0f;
    int intensity = 0;
    int true_intensity = 0;
    int command = 0;
    uint16_t flags = 0;
    float radius_m = 12.0f;
    std::string light_kind;
};

struct BlueprintTrafficNode {
    int index = 0;
    float world_x = 0.0f;
    float world_y = 0.0f;
    float world_z = 0.0f;
    std::array<int16_t, 4> raw_links{};
    std::array<uint8_t, 4> link_flags{};
    std::vector<int> neighbor_nodes;
    uint16_t flags = 0;
    int16_t gate_link = 0;
};

struct BlueprintSpawn {
    int index = 0;
    uint8_t type = 0;
    uint8_t sub_type = 0;
    std::string kind;
    std::string role;
    float world_x = 0.0f;
    float world_y = 0.0f;
    float world_z = 0.0f;
    float yaw_rad = 0.0f;
    uint8_t group = 0;
    uint16_t unique_id = 0;
    int16_t thing_offset = 0;
    int16_t health = 0;
    int16_t speed = 0;
    int16_t owner = 0;
    uint16_t start_frame = 0;
    uint16_t com_head = 0;
    uint16_t com_cur = 0;
    uint8_t current_weapon = 0;
    uint32_t weapons_carried = 0;
    uint32_t flag = 0;
    uint32_t flag2 = 0;
};

struct BlueprintObjective {
    int index = 0;
    uint16_t next = 0;
    uint8_t map = 0;
    uint8_t level = 0;
    uint16_t status = 0;
    uint16_t type = 0;
    uint16_t flags = 0;
    int16_t thing = 0;
    uint16_t unique_id = 0;
    uint16_t string_index = 0;
    uint8_t pri = 0;
    uint8_t arg2 = 0;
    uint8_t obj_text = 0;
    float world_x = 0.0f;
    float world_y = 0.0f;
    float world_z = 0.0f;
    float radius_m = 0.0f;
};

struct BlueprintCommand {
    int index = 0;
    int16_t next = 0;
    int16_t other_thing = 0;
    uint8_t type = 0;
    uint8_t sub_type = 0;
    int16_t arg1 = 0;
    int16_t arg2 = 0;
    int16_t time = 0;
    int16_t my_thing = 0;
    int16_t parent = 0;
    uint32_t flags = 0;
    float world_x = 0.0f;
    float world_y = 0.0f;
    float world_z = 0.0f;
};

struct MapBlueprintData {
    int grid_width = kMapGridWidth;
    int grid_height = kMapGridHeight;
    float tile_size_m = 4.0f;
    float alt_step_m = 0.125f;
    float world_size_m = 512.0f;
    float min_height_m = 0.0f;
    float max_height_m = 0.0f;

    std::vector<float> raw_heights_m;
    std::vector<float> smooth_heights_m;
    std::vector<uint8_t> surface_categories;
    std::vector<uint8_t> perimeter_fence_mask;
    std::array<int, kSurfaceCategoryCount> category_counts{};
    std::vector<uint8_t> splat_rgba;

    std::vector<BuildingFootprint> buildings;
    std::vector<BlueprintLight> lights;
    std::vector<BlueprintTrafficNode> traffic_nodes;

    bool has_level_data = false;
    int32_t cam_yaw = 0;
    uint16_t level_unique_id = 0;
    std::array<uint8_t, 8> playable_groups{};
    std::vector<BlueprintSpawn> spawns;
    std::vector<BlueprintObjective> objectives;
    std::vector<BlueprintCommand> commands;
    int person_count = 0;
    int vehicle_count = 0;
    int agent_count = 0;
};

/**
 * Transforms raw .MAD and optional CxxxLxxx.DAT data into a metric semantic MapBlueprint.
 */
bool build_map_blueprint(
    const MadMapData &mad,
    const LevelData *lvl,
    const MapBlueprintConfig &cfg,
    MapBlueprintData &out,
    std::string &error
);

} // namespace syndwars

#endif // SYNDWARS_MAP_BLUEPRINT_H
