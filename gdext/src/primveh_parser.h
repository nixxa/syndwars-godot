#ifndef SYNDWARS_PRIMVEH_PARSER_H
#define SYNDWARS_PRIMVEH_PARSER_H

#include <cstddef>
#include <cstdint>
#include <string>
#include <vector>

#include "mad_parser.h"

namespace syndwars {

struct PrimVehData {
    uint32_t header_version = 0;
    uint16_t unkn_prop = 0;
    size_t file_size = 0;
    size_t bytes_consumed = 0;

    std::vector<SinglePoint> points;
    std::vector<SingleObjectFace3> faces3;
    std::vector<SingleObjectFace4> faces4;
    std::vector<SingleObject> objects;
    std::vector<SingleFloorTexture> prim4_textures;
    std::vector<SingleTexture> face_textures;

    int non_empty_objects = 0;
    int clamped_texture_pages = 0;
};

/**
 * Parses qdata/primveh.obj primitive vehicle 3D models from an in-memory buffer.
 */
bool parse_primveh_from_bytes(const std::vector<uint8_t> &bytes, PrimVehData &out, std::string &error);

/**
 * Loads and parses qdata/primveh.obj from disk.
 */
bool load_primveh_file(const std::string &path, PrimVehData &out, std::string &error);

} // namespace syndwars

#endif // SYNDWARS_PRIMVEH_PARSER_H
