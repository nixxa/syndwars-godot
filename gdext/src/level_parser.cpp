#include "level_parser.h"

#include "binary_reader.h"

namespace syndwars {

namespace {

constexpr size_t kThingDiskSize = 168;
constexpr size_t kSimpleThingDiskSize = 60;
constexpr size_t kCommandDiskSize = 32;
constexpr size_t kLevelDefDiskSize = 44;
constexpr size_t kWarFlagArraySize = 32 * 40;
constexpr size_t kObjectiveDiskSize = 32;
constexpr size_t kLevelMiscArraySize = 200 * 22;

bool read_thing_spawn(BinaryReader &r, LevelThingSpawn &t) {
    const size_t start = r.position();
    if (r.remaining() < kThingDiskSize) {
        return false;
    }

    if (!r.skip(8)
        || !r.read_u8(t.sub_type)
        || !r.read_u8(t.type)
        || !r.read_i16(t.state)
        || !r.read_u32(t.flag)
        || !r.skip(6)
        || !r.read_i16(t.thing_offset)
        || !r.read_i32(t.x)
        || !r.read_i32(t.y)
        || !r.read_i32(t.z)
        || !r.skip(2)
        || !r.read_u16(t.start_frame)
        || !r.skip(16)
        || !r.read_i16(t.speed)
        || !r.read_i16(t.health)
        || !r.read_i16(t.owner)
        || !r.skip(6)
        || !r.read_u32(t.flag2)
        || !r.skip(6)
        || !r.read_u16(t.unique_id)
        || !r.read_u8(t.group)
        || !r.skip(1)
        || !r.read_u16(t.com_head)
        || !r.read_u16(t.com_cur)
        || !r.seek(start + 153)
        || !r.read_u8(t.current_weapon)
        || !r.seek(start + 164)
        || !r.read_u32(t.weapons_carried)) {
        return false;
    }

    t.map_x = t.x >> 8;
    t.map_y = t.y >> 8;
    t.map_z = t.z >> 8;

    return r.seek(start + kThingDiskSize);
}

bool read_simple_thing(BinaryReader &r, LevelSimpleThing &st) {
    const size_t start = r.position();
    if (r.remaining() < kSimpleThingDiskSize) {
        return false;
    }

    if (!r.skip(8)
        || !r.read_u8(st.sub_type)
        || !r.read_u8(st.type)
        || !r.read_i16(st.state)
        || !r.read_u32(st.flag)
        || !r.skip(6)
        || !r.read_i16(st.thing_offset)
        || !r.read_i32(st.x)
        || !r.read_i32(st.y)
        || !r.read_i32(st.z)
        || !r.skip(2)
        || !r.read_i16(st.start_frame)
        || !r.seek(start + 58)
        || !r.read_u16(st.unique_id)) {
        return false;
    }

    st.map_x = st.x >> 8;
    st.map_y = st.y >> 8;
    st.map_z = st.z >> 8;

    return r.seek(start + kSimpleThingDiskSize);
}

bool read_level_command(BinaryReader &r, LevelCommand &cmd) {
    const size_t start = r.position();
    if (r.remaining() < kCommandDiskSize) {
        return false;
    }

    if (!r.read_i16(cmd.next)
        || !r.read_i16(cmd.other_thing)
        || !r.read_i16(cmd.x)
        || !r.read_i16(cmd.y)
        || !r.read_i16(cmd.z)
        || !r.read_u8(cmd.type)
        || !r.read_u8(cmd.sub_type)
        || !r.read_i16(cmd.field_16)
        || !r.read_i16(cmd.arg1)
        || !r.read_i16(cmd.arg2)
        || !r.read_i16(cmd.time)
        || !r.read_i16(cmd.my_thing)
        || !r.read_i16(cmd.parent)
        || !r.read_u32(cmd.flags)
        || !r.read_i16(cmd.field_1c)
        || !r.read_i16(cmd.field_1e)) {
        return false;
    }

    return r.position() == (start + kCommandDiskSize);
}

bool read_level_objective(BinaryReader &r, LevelObjective &obj) {
    const size_t start = r.position();
    if (r.remaining() < kObjectiveDiskSize) {
        return false;
    }

    if (!r.read_u16(obj.next)
        || !r.read_u8(obj.map)
        || !r.read_u8(obj.level)
        || !r.read_u16(obj.status)
        || !r.read_u16(obj.type)
        || !r.read_u16(obj.flags)
        || !r.read_i16(obj.thing)
        || !r.read_i16(obj.x)
        || !r.read_i16(obj.y)
        || !r.read_i16(obj.z)
        || !r.read_i16(obj.radius)
        || !r.read_u8(obj.pri)
        || !r.read_u8(obj.arg2)
        || !r.read_u16(obj.string_index)
        || !r.read_u16(obj.unique_id)
        || !r.read_u8(obj.obj_text)
        || !r.read_bytes(obj.field_1b.data(), obj.field_1b.size())
        || !r.read_u8(obj.field_1f)) {
        return false;
    }

    return r.position() == (start + kObjectiveDiskSize);
}

} // namespace

bool parse_level_from_bytes(const std::vector<uint8_t> &bytes, LevelData &out, std::string &error) {
    out = LevelData{};
    out.file_size = bytes.size();

    BinaryReader reader(bytes);
    if (!reader.read_u32(out.format_version) || out.format_version == 0) {
        error = "Invalid or missing level format version";
        return false;
    }
    if (out.format_version < 13) {
        error = "Unsupported legacy level format version " + std::to_string(out.format_version)
            + " (expected >= 13)";
        return false;
    }

    uint16_t n_things = 0;
    if (!reader.read_u16(n_things)) {
        error = "Unexpected EOF reading level thing count";
        return false;
    }

    out.things.resize(n_things);
    for (uint16_t i = 0; i < n_things; ++i) {
        LevelThingSpawn &t = out.things[i];
        if (!read_thing_spawn(reader, t)) {
            error = "Truncated Thing #" + std::to_string(i);
            return false;
        }
        if (t.type == kThingTypeVehicle) {
            t.has_matrix = true;
            for (size_t k = 0; k < 9; ++k) {
                if (!reader.read_i32(t.matrix[k])) {
                    error = "Truncated M33 vehicle matrix on Thing #" + std::to_string(i);
                    return false;
                }
            }
            ++out.vehicle_count;
        } else if (t.type == kThingTypePerson) {
            ++out.person_count;
            if (t.sub_type == 1 || t.sub_type == 2) {
                ++out.agent_count;
            }
        }
    }

    if (!reader.read_u16(out.command_count)) {
        error = "Unexpected EOF reading command_count in level file";
        return false;
    }
    if (reader.remaining() < static_cast<size_t>(out.command_count) * kCommandDiskSize) {
        error = "Truncated commands section in level file";
        return false;
    }
    out.commands.resize(out.command_count);
    for (uint16_t i = 0; i < out.command_count; ++i) {
        if (!read_level_command(reader, out.commands[i])) {
            error = "Truncated Command #" + std::to_string(i);
            return false;
        }
    }

    if (out.format_version >= 2) {
        if (reader.remaining() < kLevelDefDiskSize) {
            error = "Truncated LevelDef section in level file";
            return false;
        }
        for (size_t i = 0; i < 8; ++i) {
            if (!reader.read_u8(out.playable_groups[i])) {
                error = "Failed reading PlayableGroups in level file";
                return false;
            }
        }
        if (!reader.skip(kLevelDefDiskSize - 8)) {
            error = "Failed skipping LevelDef tail";
            return false;
        }
    }

    if (out.format_version >= 3) {
        if (!reader.skip(1320 + kWarFlagArraySize)) {
            error = "Truncated WarFlag section in level file";
            return false;
        }
        uint16_t word_1531e0 = 0;
        if (!reader.read_u16(word_1531e0)
            || !reader.skip(static_cast<size_t>(word_1531e0) * 15)) {
            error = "Truncated word_1531E0 table in level file";
            return false;
        }
        uint16_t unkn3de_len = 0;
        if (!reader.read_u16(unkn3de_len) || !reader.skip(unkn3de_len)) {
            error = "Truncated unkn3de table in level file";
            return false;
        }
    }

    if (out.format_version >= 4) {
        uint16_t n_sthings = 0;
        if (!reader.read_u16(n_sthings)) {
            error = "Unexpected EOF reading SimpleThing count";
            return false;
        }
        out.sthings.resize(n_sthings);
        for (uint16_t i = 0; i < n_sthings; ++i) {
            if (!read_simple_thing(reader, out.sthings[i])) {
                error = "Truncated SimpleThing #" + std::to_string(i);
                return false;
            }
        }
    }

    if (out.format_version >= 6) {
        if (!reader.read_u16(out.unique_id)) {
            error = "Truncated level unique_id";
            return false;
        }
    }

    if (out.format_version >= 7) {
        if (!reader.read_u16(out.objective_count)) {
            error = "Unexpected EOF reading objective_count in level file";
            return false;
        }
        if (reader.remaining() < static_cast<size_t>(out.objective_count) * kObjectiveDiskSize) {
            error = "Truncated level objectives section";
            return false;
        }
        out.objectives.resize(out.objective_count);
        for (uint16_t i = 0; i < out.objective_count; ++i) {
            if (!read_level_objective(reader, out.objectives[i])) {
                error = "Truncated Objective #" + std::to_string(i);
                return false;
            }
        }
    }

    if (out.format_version >= 9) {
        if (!reader.skip(80)) {
            error = "Truncated level unkn1/unkn2 arrays";
            return false;
        }
    }

    if (out.format_version >= 10) {
        if (!reader.skip(kLevelMiscArraySize)) {
            error = "Truncated LevelMisc section";
            return false;
        }
    }

    if (out.format_version >= 16) {
        if (!reader.read_i32(out.cam_yaw)) {
            error = "Truncated cam_yaw field";
            return false;
        }
    }

    out.bytes_consumed = reader.position();
    error.clear();
    return true;
}

bool load_level_file(const std::string &path, LevelData &out, std::string &error) {
    std::vector<uint8_t> bytes;
    if (!read_file_bytes(path, bytes, error)) {
        return false;
    }
    return parse_level_from_bytes(bytes, out, error);
}

} // namespace syndwars
