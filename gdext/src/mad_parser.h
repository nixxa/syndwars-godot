#ifndef SYNDWARS_MAD_PARSER_H
#define SYNDWARS_MAD_PARSER_H

#include <array>
#include <cstddef>
#include <cstdint>
#include <string>
#include <vector>

namespace syndwars {

class BinaryReader;

constexpr int kMapGridWidth = 128;
constexpr int kMapGridHeight = 128;
constexpr int kMapTileCount = kMapGridWidth * kMapGridHeight;
constexpr int kMaxTexturePages = 6;

struct MyMapElement {
    uint16_t texture = 0;
    uint16_t shade = 0;
    uint8_t shade_r = 0;
    uint8_t flags = 0;
    int16_t alt = 0;
    int16_t child = 0;
    uint16_t col_head = 0;
    uint16_t ambient = 0;
    uint8_t zip = 0;
    uint8_t flags2 = 0;
    uint16_t column_head = 0;

    uint16_t texture_index() const { return static_cast<uint16_t>(texture & 0x3FFFu); }
    uint16_t texture_flags() const { return static_cast<uint16_t>(texture & 0xC000u); }
};

struct SingleFloorTexture {
    std::array<uint8_t, 4> u{};
    std::array<uint8_t, 4> v{};
    uint8_t page = 0;
};

struct SingleTexture {
    std::array<uint8_t, 3> u{};
    std::array<uint8_t, 3> v{};
    uint8_t page = 0;
    uint8_t padding1 = 0;
    int16_t pal = 0;
};

struct SinglePoint {
    uint16_t point_offset = 0;
    int16_t x = 0;
    int16_t y = 0;
    int16_t z = 0;
    uint8_t pad1 = 0;
    uint8_t flags = 0;
};

struct SingleObjectFace3 {
    std::array<int16_t, 3> point_no{};
    uint16_t texture = 0;
    uint8_t g_flags = 0;
    uint8_t flags = 0;
    uint16_t ex_col = 0;
    uint16_t object = 0;
    std::array<int16_t, 3> shade{};
    std::array<uint16_t, 3> light{};
    uint16_t face_normal = 0;
    uint16_t walk_header = 0;
    uint16_t unkn_tringl = 0;
};

struct SingleObjectFace4 {
    std::array<int16_t, 4> point_no{};
    uint16_t texture = 0;
    uint8_t g_flags = 0;
    uint8_t flags = 0;
    uint16_t ex_col = 0;
    uint16_t object = 0;
    std::array<int16_t, 4> shade{};
    std::array<int16_t, 4> light{};
    uint16_t face_normal = 0;
    uint16_t walk_header = 0;
    uint16_t unkn_tringl1 = 0;
    uint16_t unkn_tringl2 = 0;
};

struct SingleObject {
    uint16_t start_face = 0;
    uint16_t numb_faces = 0;
    uint16_t next_object = 0;
    uint16_t start_face4 = 0;
    uint16_t numb_faces4 = 0;
    int16_t thing_no = 0;
    int16_t offset_x = 0;
    int16_t offset_y = 0;
    int16_t offset_z = 0;
    int16_t object_no = 0;
    int16_t map_x = 0;
    int16_t map_z = 0;
    uint16_t start_point = 0;
    uint16_t end_point = 0;
};

struct Normal {
    int32_t nx = 0;
    int32_t ny = 0;
    int32_t nz = 0;
    int32_t light_ratio = 0;
};

struct QuickLight {
    uint16_t ratio = 0;
    uint16_t light = 0;
    uint16_t next_quick = 0;
};

struct FullLight {
    int16_t intensity = 0;
    int16_t true_intensity = 0;
    int16_t command = 0;
    int16_t next_full = 0;
    int16_t x = 0;
    int16_t y = 0;
    int16_t z = 0;
    int16_t lgtfld_e = 0;
    int16_t lgtfld_10 = 0;
    int16_t lgtfld_12 = 0;
    uint16_t flags = 0;
};

struct TrafficNode {
    int16_t x = 0;
    int16_t y = 0;
    int16_t z = 0;
    std::array<int16_t, 4> link{};
    std::array<uint8_t, 4> link_flags{};
    uint16_t flags = 0;
    int16_t gate_link = 0;
};

struct MadSectionMeta {
    uint16_t count = 0;
    size_t offset = 0;
    size_t byte_size = 0;
};

struct MadMapData {
    uint32_t format_version = 0;
    size_t file_size = 0;
    size_t quick_load_end_offset = 0;

    std::vector<MyMapElement> map_elements;
    std::vector<SingleFloorTexture> floor_textures;
    std::vector<SingleTexture> face_textures;
    std::vector<SinglePoint> object_points;
    std::vector<SingleObjectFace3> object_faces3;
    std::vector<SingleObject> objects;
    std::vector<QuickLight> quick_lights;
    std::vector<FullLight> full_lights;
    std::vector<Normal> normals;
    std::vector<SingleObjectFace4> object_faces4;
    std::vector<TrafficNode> traffic_nodes;

    MadSectionMeta quick_lights_meta;
    MadSectionMeta full_lights_meta;
    MadSectionMeta traffic_nodes_meta;

    int min_alt = 0;
    int max_alt = 0;
    int non_empty_objects = 0;
    int clamped_texture_pages = 0;
    int active_full_lights = 0;
    int linked_traffic_nodes = 0;
    int max_quick_light_ref = 0;
};

bool read_floor_texture(BinaryReader &r, SingleFloorTexture &ft);
bool read_face_texture(BinaryReader &r, SingleTexture &tx);
bool read_single_point(BinaryReader &r, SinglePoint &pt);
bool read_object_face3(BinaryReader &r, SingleObjectFace3 &f);
bool read_object_face4(BinaryReader &r, SingleObjectFace4 &f);
bool read_single_object(BinaryReader &r, SingleObject &obj);

/**
 * Parses a Syndicate Wars .MAD file from an in-memory buffer using bounds-checked reads.
 */
bool parse_mad_from_bytes(const std::vector<uint8_t> &bytes, MadMapData &out, std::string &error);

/**
 * Loads and parses a Syndicate Wars .MAD file from disk.
 */
bool load_mad_file(const std::string &path, MadMapData &out, std::string &error);

} // namespace syndwars

#endif // SYNDWARS_MAD_PARSER_H
