#ifndef SYNDWARS_LEVEL_PARSER_H
#define SYNDWARS_LEVEL_PARSER_H

#include <array>
#include <cstddef>
#include <cstdint>
#include <string>
#include <vector>

namespace syndwars {

constexpr uint8_t kThingTypeVehicle = 2;
constexpr uint8_t kThingTypePerson = 3;

struct LevelThingSpawn {
    uint8_t type = 0;
    uint8_t sub_type = 0;
    int16_t state = 0;
    uint32_t flag = 0;
    uint32_t flag2 = 0;
    int16_t thing_offset = 0;
    uint16_t unique_id = 0;
    uint8_t group = 0;

    int32_t x = 0;
    int32_t y = 0;
    int32_t z = 0;
    int32_t map_x = 0;
    int32_t map_y = 0;
    int32_t map_z = 0;

    uint16_t start_frame = 0;
    int16_t health = 0;
    int16_t speed = 0;
    int16_t owner = 0;
    uint16_t com_head = 0;
    uint16_t com_cur = 0;
    uint8_t current_weapon = 0;
    uint32_t weapons_carried = 0;

    bool has_matrix = false;
    std::array<int32_t, 9> matrix{};
};

struct LevelSimpleThing {
    uint8_t type = 0;
    uint8_t sub_type = 0;
    int16_t state = 0;
    uint32_t flag = 0;
    int16_t thing_offset = 0;
    uint16_t unique_id = 0;

    int32_t x = 0;
    int32_t y = 0;
    int32_t z = 0;
    int32_t map_x = 0;
    int32_t map_y = 0;
    int32_t map_z = 0;
    int16_t start_frame = 0;
};

struct LevelCommand {
    int16_t next = 0;
    int16_t other_thing = 0;
    int16_t x = 0;
    int16_t y = 0;
    int16_t z = 0;
    uint8_t type = 0;
    uint8_t sub_type = 0;
    int16_t field_16 = 0;
    int16_t arg1 = 0;
    int16_t arg2 = 0;
    int16_t time = 0;
    int16_t my_thing = 0;
    int16_t parent = 0;
    uint32_t flags = 0;
    int16_t field_1c = 0;
    int16_t field_1e = 0;
};

struct LevelObjective {
    uint16_t next = 0;
    uint8_t map = 0;
    uint8_t level = 0;
    uint16_t status = 0;
    uint16_t type = 0;
    uint16_t flags = 0;
    int16_t thing = 0;
    int16_t x = 0;
    int16_t y = 0;
    int16_t z = 0;
    int16_t radius = 0;
    uint8_t pri = 0;
    uint8_t arg2 = 0;
    uint16_t string_index = 0;
    uint16_t unique_id = 0;
    uint8_t obj_text = 0;
    std::array<uint8_t, 4> field_1b{};
    uint8_t field_1f = 0;
};

struct LevelData {
    uint32_t format_version = 0;
    size_t file_size = 0;
    size_t bytes_consumed = 0;

    std::vector<LevelThingSpawn> things;
    std::vector<LevelSimpleThing> sthings;
    std::vector<LevelCommand> commands;
    std::vector<LevelObjective> objectives;

    uint16_t command_count = 0;
    uint16_t objective_count = 0;
    uint16_t unique_id = 0;
    int32_t cam_yaw = 0;
    std::array<uint8_t, 8> playable_groups{};

    int person_count = 0;
    int vehicle_count = 0;
    int agent_count = 0;
};

/**
 * Parses a Syndicate Wars CxxxLxxx.DAT level file from an in-memory buffer.
 */
bool parse_level_from_bytes(const std::vector<uint8_t> &bytes, LevelData &out, std::string &error);

/**
 * Loads and parses a Syndicate Wars CxxxLxxx.DAT level file from disk.
 */
bool load_level_file(const std::string &path, LevelData &out, std::string &error);

} // namespace syndwars

#endif // SYNDWARS_LEVEL_PARSER_H
