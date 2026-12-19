#include "primveh_parser.h"

#include "binary_reader.h"

namespace syndwars {

namespace {

template <typename T, typename ReadFn>
bool read_primveh_array(
    BinaryReader &r,
    uint16_t count,
    const char *name,
    std::vector<T> &out,
    ReadFn read_fn,
    std::string &error
) {
    out.resize(count);
    for (uint16_t i = 0; i < count; ++i) {
        if (!read_fn(r, out[i])) {
            error = std::string("Failed reading primveh ") + name + " entry #" + std::to_string(i);
            return false;
        }
    }
    return true;
}

} // namespace

bool parse_primveh_from_bytes(const std::vector<uint8_t> &bytes, PrimVehData &out, std::string &error) {
    out = PrimVehData{};
    out.file_size = bytes.size();

    BinaryReader reader(bytes);
    if (!reader.read_u32(out.header_version)) {
        error = "Missing primveh.obj header version";
        return false;
    }
    if (out.header_version == 1) {
        error = "Legacy primveh.obj header_version==1 is not supported";
        return false;
    }

    uint16_t n_pts = 0;
    uint16_t n_f3 = 0;
    uint16_t n_f4 = 0;
    uint16_t n_obj = 0;
    uint16_t n_ftex = 0;
    uint16_t n_tex = 0;
    if (!reader.read_u16(n_pts)
        || !reader.read_u16(n_f3)
        || !reader.read_u16(n_f4)
        || !reader.read_u16(n_obj)
        || !reader.read_u16(n_ftex)
        || !reader.read_u16(n_tex)
        || !reader.read_u16(out.unkn_prop)) {
        error = "Truncated primveh.obj count header";
        return false;
    }

    const size_t required_bytes = static_cast<size_t>(n_pts) * 10
        + static_cast<size_t>(n_f3) * 32
        + static_cast<size_t>(n_f4) * 40
        + static_cast<size_t>(n_obj) * 36
        + static_cast<size_t>(n_ftex) * 18
        + static_cast<size_t>(n_tex) * 16;
    if (reader.remaining() < required_bytes) {
        error = "Truncated primveh.obj body (need " + std::to_string(required_bytes)
            + " bytes, have " + std::to_string(reader.remaining()) + ")";
        return false;
    }

    if (!read_primveh_array(reader, n_pts, "points", out.points, read_single_point, error)
        || !read_primveh_array(reader, n_f3, "faces3", out.faces3, read_object_face3, error)
        || !read_primveh_array(reader, n_f4, "faces4", out.faces4, read_object_face4, error)
        || !read_primveh_array(reader, n_obj, "objects", out.objects, read_single_object, error)
        || !read_primveh_array(reader, n_ftex, "prim4_textures", out.prim4_textures, read_floor_texture, error)
        || !read_primveh_array(reader, n_tex, "face_textures", out.face_textures, read_face_texture, error)) {
        return false;
    }

    out.bytes_consumed = reader.position();

    for (SingleFloorTexture &ft : out.prim4_textures) {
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

    for (size_t i = 1; i < out.objects.size(); ++i) {
        const SingleObject &obj = out.objects[i];
        if (obj.numb_faces > 0 || obj.numb_faces4 > 0) {
            ++out.non_empty_objects;
        }
    }

    error.clear();
    return true;
}

bool load_primveh_file(const std::string &path, PrimVehData &out, std::string &error) {
    std::vector<uint8_t> bytes;
    if (!read_file_bytes(path, bytes, error)) {
        return false;
    }
    return parse_primveh_from_bytes(bytes, out, error);
}

} // namespace syndwars
