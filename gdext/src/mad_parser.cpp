#include "mad_parser.h"

#include <algorithm>
#include <limits>

#include "binary_reader.h"

namespace syndwars {

namespace {

enum QuickLoadSectionId {
    QL_MY_BIG_MAP = 0,
    QL_FLOOR_TEXTURES = 1,
    QL_FACE_TEXTURES = 2,
    QL_OBJECT_POINTS = 3,
    QL_OBJECT_FACES3 = 4,
    QL_OBJECTS = 5,
    QL_QUICK_LIGHTS = 6,
    QL_FULL_LIGHTS = 7,
    QL_NORMALS = 8,
    QL_OBJECT_FACES4 = 9,
    QL_ANIM_TMAPS = 10,
    QL_TRAFFIC_NODES = 11,
    QL_LIGHT_COMMANDS = 12,
    QL_COL_VECTS_LIST = 13,
    QL_COL_VECTS = 14,
    QL_WALK_HEADERS = 15,
    QL_WALK_ITEMS = 16,
    QL_COL_COLUMNS = 17,
    QL_SECTION_COUNT = 18
};

struct QuickLoadDesc {
    const char *name;
    size_t entry_size;
    size_t extra;
    bool has_count;
};

constexpr std::array<QuickLoadDesc, QL_SECTION_COUNT> kQuickLoadTable = {{
    {"my_big_map", 18, kMapTileCount, false},
    {"floor_textures", 18, 800, true},
    {"face_textures", 16, 800, true},
    {"object_points", 10, 2000, true},
    {"object_faces3", 32, 2000, true},
    {"objects", 36, 120, true},
    {"quick_lights", 6, 4000, true},
    {"full_lights", 32, 10, true},
    {"normals", 16, 3500, true},
    {"object_faces4", 40, 2000, true},
    {"anim_tmaps", 54, 50, true},
    {"traffic_nodes", 36, 50, true},
    {"light_commands", 36, 50, true},
    {"col_vects_list", 6, 1000, true},
    {"col_vects", 14, 600, true},
    {"walk_headers", 4, 0, true},
    {"walk_items", 2, 0, true},
    {"col_columns", 16, 0, true},
}};

bool read_map_element(BinaryReader &r, MyMapElement &el) {
    return r.read_u16(el.texture)
        && r.read_u16(el.shade)
        && r.read_u8(el.shade_r)
        && r.read_u8(el.flags)
        && r.read_i16(el.alt)
        && r.read_i16(el.child)
        && r.read_u16(el.col_head)
        && r.read_u16(el.ambient)
        && r.read_u8(el.zip)
        && r.read_u8(el.flags2)
        && r.read_u16(el.column_head);
}

bool read_normal(BinaryReader &r, Normal &n) {
    return r.read_i32(n.nx) && r.read_i32(n.ny) && r.read_i32(n.nz) && r.read_i32(n.light_ratio);
}

bool read_quick_light(BinaryReader &r, QuickLight &ql) {
    return r.read_u16(ql.ratio) && r.read_u16(ql.light) && r.read_u16(ql.next_quick);
}

bool read_full_light(BinaryReader &r, FullLight &fl) {
    return r.read_i16(fl.intensity)
        && r.read_i16(fl.true_intensity)
        && r.read_i16(fl.command)
        && r.read_i16(fl.next_full)
        && r.read_i16(fl.x)
        && r.read_i16(fl.y)
        && r.read_i16(fl.z)
        && r.read_i16(fl.lgtfld_e)
        && r.read_i16(fl.lgtfld_10)
        && r.read_i16(fl.lgtfld_12)
        && r.skip(10)
        && r.read_u16(fl.flags);
}

bool read_traffic_node(BinaryReader &r, TrafficNode &tn) {
    if (!r.read_i16(tn.x) || !r.read_i16(tn.y) || !r.read_i16(tn.z)) {
        return false;
    }
    for (int i = 0; i < 4; ++i) {
        if (!r.read_i16(tn.link[static_cast<size_t>(i)])) {
            return false;
        }
    }
    for (int i = 0; i < 4; ++i) {
        if (!r.read_u8(tn.link_flags[static_cast<size_t>(i)])) {
            return false;
        }
    }
    return r.read_u16(tn.flags) && r.read_i16(tn.gate_link) && r.skip(14);
}

template <typename T, typename ReadFn>
bool parse_section_entries(
    BinaryReader &r,
    size_t count,
    const char *section_name,
    std::vector<T> &out,
    ReadFn read_fn,
    std::string &error
) {
    out.resize(count);
    for (size_t i = 0; i < count; ++i) {
        if (!read_fn(r, out[i])) {
            error = std::string("Failed reading ") + section_name + " entry #" + std::to_string(i);
            return false;
        }
    }
    return true;
}

} // namespace

bool read_floor_texture(BinaryReader &r, SingleFloorTexture &ft) {
    for (int i = 0; i < 4; ++i) {
        if (!r.read_u8(ft.u[static_cast<size_t>(i)]) || !r.read_u8(ft.v[static_cast<size_t>(i)])) {
            return false;
        }
    }
    return r.read_u8(ft.page) && r.skip(9);
}

bool read_face_texture(BinaryReader &r, SingleTexture &tx) {
    for (int i = 0; i < 3; ++i) {
        if (!r.read_u8(tx.u[static_cast<size_t>(i)]) || !r.read_u8(tx.v[static_cast<size_t>(i)])) {
            return false;
        }
    }
    return r.read_u8(tx.page) && r.read_u8(tx.padding1) && r.read_i16(tx.pal) && r.skip(6);
}

bool read_single_point(BinaryReader &r, SinglePoint &pt) {
    return r.read_u16(pt.point_offset)
        && r.read_i16(pt.x)
        && r.read_i16(pt.y)
        && r.read_i16(pt.z)
        && r.read_u8(pt.pad1)
        && r.read_u8(pt.flags);
}

bool read_object_face3(BinaryReader &r, SingleObjectFace3 &f) {
    for (int i = 0; i < 3; ++i) {
        if (!r.read_i16(f.point_no[static_cast<size_t>(i)])) {
            return false;
        }
    }
    if (!r.read_u16(f.texture) || !r.read_u8(f.g_flags) || !r.read_u8(f.flags)
        || !r.read_u16(f.ex_col) || !r.read_u16(f.object)) {
        return false;
    }
    for (int i = 0; i < 3; ++i) {
        if (!r.read_i16(f.shade[static_cast<size_t>(i)])) {
            return false;
        }
    }
    for (int i = 0; i < 3; ++i) {
        if (!r.read_u16(f.light[static_cast<size_t>(i)])) {
            return false;
        }
    }
    return r.read_u16(f.face_normal) && r.read_u16(f.walk_header) && r.read_u16(f.unkn_tringl);
}

bool read_object_face4(BinaryReader &r, SingleObjectFace4 &f) {
    for (int i = 0; i < 4; ++i) {
        if (!r.read_i16(f.point_no[static_cast<size_t>(i)])) {
            return false;
        }
    }
    if (!r.read_u16(f.texture) || !r.read_u8(f.g_flags) || !r.read_u8(f.flags)
        || !r.read_u16(f.ex_col) || !r.read_u16(f.object)) {
        return false;
    }
    for (int i = 0; i < 4; ++i) {
        if (!r.read_i16(f.shade[static_cast<size_t>(i)])) {
            return false;
        }
    }
    for (int i = 0; i < 4; ++i) {
        if (!r.read_i16(f.light[static_cast<size_t>(i)])) {
            return false;
        }
    }
    return r.read_u16(f.face_normal)
        && r.read_u16(f.walk_header)
        && r.read_u16(f.unkn_tringl1)
        && r.read_u16(f.unkn_tringl2);
}

bool read_single_object(BinaryReader &r, SingleObject &obj) {
    return r.read_u16(obj.start_face)
        && r.read_u16(obj.numb_faces)
        && r.read_u16(obj.next_object)
        && r.read_u16(obj.start_face4)
        && r.read_u16(obj.numb_faces4)
        && r.read_i16(obj.thing_no)
        && r.read_i16(obj.offset_x)
        && r.read_i16(obj.offset_y)
        && r.read_i16(obj.offset_z)
        && r.read_i16(obj.object_no)
        && r.read_i16(obj.map_x)
        && r.read_i16(obj.map_z)
        && r.read_u16(obj.start_point)
        && r.read_u16(obj.end_point)
        && r.skip(8);
}

bool parse_mad_from_bytes(const std::vector<uint8_t> &bytes, MadMapData &out, std::string &error) {
    out = MadMapData{};
    out.file_size = bytes.size();

    BinaryReader reader(bytes);
    if (!reader.read_u32(out.format_version) || out.format_version == 0) {
        error = "Invalid or missing MAD format version header";
        return false;
    }

    std::array<uint16_t, QL_SECTION_COUNT> counts{};
    for (int i = 0; i < QL_SECTION_COUNT; ++i) {
        if (kQuickLoadTable[static_cast<size_t>(i)].has_count) {
            if (!reader.read_u16(counts[static_cast<size_t>(i)])) {
                error = std::string("Unexpected EOF reading count for section ")
                    + kQuickLoadTable[static_cast<size_t>(i)].name;
                return false;
            }
        } else {
            counts[static_cast<size_t>(i)] = static_cast<uint16_t>(kQuickLoadTable[static_cast<size_t>(i)].extra);
        }
    }

    for (int i = 0; i < QL_SECTION_COUNT; ++i) {
        const QuickLoadDesc &desc = kQuickLoadTable[static_cast<size_t>(i)];
        const uint16_t count = counts[static_cast<size_t>(i)];
        const size_t total_slots = desc.has_count ? (desc.extra + static_cast<size_t>(count)) : desc.extra;
        const size_t section_bytes = total_slots * desc.entry_size + 2;
        const size_t section_start = reader.position();

        if (reader.remaining() < section_bytes) {
            error = std::string("Truncated MAD section ") + desc.name
                + " (need " + std::to_string(section_bytes)
                + " bytes, have " + std::to_string(reader.remaining()) + ")";
            return false;
        }

        bool ok = true;
        switch (i) {
            case QL_MY_BIG_MAP:
                ok = parse_section_entries(reader, kMapTileCount, desc.name, out.map_elements, read_map_element, error);
                break;
            case QL_FLOOR_TEXTURES:
                ok = parse_section_entries(reader, count, desc.name, out.floor_textures, read_floor_texture, error);
                break;
            case QL_FACE_TEXTURES:
                ok = parse_section_entries(reader, count, desc.name, out.face_textures, read_face_texture, error);
                break;
            case QL_OBJECT_POINTS:
                ok = parse_section_entries(reader, count, desc.name, out.object_points, read_single_point, error);
                break;
            case QL_OBJECT_FACES3:
                ok = parse_section_entries(reader, count, desc.name, out.object_faces3, read_object_face3, error);
                break;
            case QL_OBJECTS:
                ok = parse_section_entries(reader, count, desc.name, out.objects, read_single_object, error);
                break;
            case QL_QUICK_LIGHTS:
                out.quick_lights_meta = {count, section_start, section_bytes};
                ok = parse_section_entries(reader, count, desc.name, out.quick_lights, read_quick_light, error);
                break;
            case QL_FULL_LIGHTS:
                out.full_lights_meta = {count, section_start, section_bytes};
                ok = parse_section_entries(reader, count, desc.name, out.full_lights, read_full_light, error);
                break;
            case QL_NORMALS:
                ok = parse_section_entries(reader, count, desc.name, out.normals, read_normal, error);
                break;
            case QL_OBJECT_FACES4:
                ok = parse_section_entries(reader, count, desc.name, out.object_faces4, read_object_face4, error);
                break;
            case QL_TRAFFIC_NODES:
                out.traffic_nodes_meta = {count, section_start, section_bytes};
                ok = parse_section_entries(reader, count, desc.name, out.traffic_nodes, read_traffic_node, error);
                break;
            default:
                break;
        }

        if (!ok) {
            return false;
        }

        if (!reader.seek(section_start + section_bytes)) {
            error = std::string("Failed seeking past section ") + desc.name;
            return false;
        }
    }

    out.quick_load_end_offset = reader.position();

    // Match fix_map_outranged_properties(): clamp invalid texture pages (>= 6) to 0.
    for (SingleFloorTexture &ft : out.floor_textures) {
        if (ft.page >= kMaxTexturePages) {
            ft.page = 0;
            ++out.clamped_texture_pages;
        }
    }
    for (SingleTexture &tx : out.face_textures) {
        if (tx.page >= kMaxTexturePages) {
            tx.page = 0;
            ++out.clamped_texture_pages;
        }
    }

    if (!out.map_elements.empty()) {
        int min_alt = std::numeric_limits<int>::max();
        int max_alt = std::numeric_limits<int>::min();
        for (const MyMapElement &el : out.map_elements) {
            min_alt = std::min(min_alt, static_cast<int>(el.alt));
            max_alt = std::max(max_alt, static_cast<int>(el.alt));
        }
        out.min_alt = min_alt;
        out.max_alt = max_alt;
    }

    for (const SingleObject &obj : out.objects) {
        if (obj.numb_faces > 0 || obj.numb_faces4 > 0) {
            ++out.non_empty_objects;
        }
    }

    for (const QuickLight &ql : out.quick_lights) {
        if (static_cast<int>(ql.light) > out.max_quick_light_ref) {
            out.max_quick_light_ref = static_cast<int>(ql.light);
        }
    }

    for (size_t i = 1; i < out.full_lights.size(); ++i) {
        const FullLight &fl = out.full_lights[i];
        if (fl.intensity != 0 || fl.true_intensity != 0) {
            ++out.active_full_lights;
        }
    }

    for (size_t i = 1; i < out.traffic_nodes.size(); ++i) {
        const TrafficNode &tn = out.traffic_nodes[i];
        if (tn.link[0] != 0 || tn.link[1] != 0 || tn.link[2] != 0 || tn.link[3] != 0) {
            ++out.linked_traffic_nodes;
        }
    }

    error.clear();
    return true;
}

bool load_mad_file(const std::string &path, MadMapData &out, std::string &error) {
    std::vector<uint8_t> bytes;
    if (!read_file_bytes(path, bytes, error)) {
        return false;
    }
    return parse_mad_from_bytes(bytes, out, error);
}

} // namespace syndwars
