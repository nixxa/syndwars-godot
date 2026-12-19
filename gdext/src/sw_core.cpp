#include "sw_core.h"

#include <cstdint>
#include <fstream>
#include <godot_cpp/core/class_db.hpp>
#include <godot_cpp/variant/packed_byte_array.hpp>

namespace syndwars {

void SWCore::_bind_methods() {
    godot::ClassDB::bind_method(godot::D_METHOD("get_banner"), &SWCore::get_banner);
    godot::ClassDB::bind_method(godot::D_METHOD("inspect_mad_file", "path"), &SWCore::inspect_mad_file);
}

godot::String SWCore::get_banner() const {
    return "SyndWars Godot C++ GDExtension v0.1 (Phase 0)";
}

godot::Dictionary SWCore::inspect_mad_file(const godot::String &path) const {
    godot::Dictionary result;
    result["path"] = path;

    std::string std_path = path.utf8().get_data();
    std::ifstream file(std_path, std::ios::binary | std::ios::ate);
    if (!file.is_open()) {
        result["ok"] = false;
        result["size"] = 0;
        result["error"] = "Failed to open file";
        return result;
    }

    std::streamsize size = file.tellg();
    if (size < 0) {
        result["ok"] = false;
        result["size"] = 0;
        result["error"] = "Failed to determine file size";
        return result;
    }

    file.seekg(0, std::ios::beg);
    uint8_t header[16] = {};
    std::streamsize to_read = size < 16 ? size : 16;
    if (to_read > 0 && !file.read(reinterpret_cast<char *>(header), to_read)) {
        result["ok"] = false;
        result["size"] = static_cast<int64_t>(size);
        result["error"] = "Failed to read file header";
        return result;
    }

    godot::PackedByteArray head_bytes;
    head_bytes.resize(static_cast<int64_t>(to_read));
    for (std::streamsize i = 0; i < to_read; ++i) {
        head_bytes.set(static_cast<int64_t>(i), header[i]);
    }

    result["ok"] = true;
    result["size"] = static_cast<int64_t>(size);
    result["header_bytes"] = head_bytes;
    result["error"] = "";
    return result;
}

} // namespace syndwars
