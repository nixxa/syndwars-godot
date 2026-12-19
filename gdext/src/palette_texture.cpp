#include "palette_texture.h"

#include <algorithm>
#include <cstring>

#include <godot_cpp/variant/packed_byte_array.hpp>

#include "binary_reader.h"

namespace syndwars {

namespace {

inline uint8_t expand_6bit_channel(uint8_t v) {
    return static_cast<uint8_t>((v << 2) | (v >> 4));
}

inline bool is_emissive_color(uint8_t r, uint8_t g, uint8_t b) {
    const int max_c = std::max({r, g, b});
    const int min_c = std::min({r, g, b});
    const int chroma = max_c - min_c;
    const int lum = (54 * static_cast<int>(r) + 183 * static_cast<int>(g) + 19 * static_cast<int>(b)) / 255;
    return lum >= 220 || (max_c >= 200 && chroma >= 110);
}

} // namespace

bool load_palette_from_bytes(const std::vector<uint8_t> &bytes, Palette &out, std::string &error) {
    if (bytes.size() != static_cast<size_t>(kPaletteSize)) {
        error = "Expected 768-byte palette, got " + std::to_string(bytes.size()) + " bytes";
        return false;
    }

    BinaryReader reader(bytes);
    uint8_t max_val = 0;
    for (int i = 0; i < kPaletteSize; ++i) {
        uint8_t v = 0;
        if (!reader.read_u8(v)) {
            error = "Unexpected EOF while reading palette";
            return false;
        }
        out.rgb8[static_cast<size_t>(i)] = v;
        if (v > max_val) {
            max_val = v;
        }
    }

    out.is_6bit_source = (max_val <= 63);
    if (out.is_6bit_source) {
        for (int i = 0; i < kPaletteSize; ++i) {
            out.rgb8[static_cast<size_t>(i)] = expand_6bit_channel(out.rgb8[static_cast<size_t>(i)]);
        }
    }

    error.clear();
    return true;
}

bool load_palette_file(const std::string &path, Palette &out, std::string &error) {
    std::vector<uint8_t> bytes;
    if (!read_file_bytes(path, bytes, error)) {
        return false;
    }
    return load_palette_from_bytes(bytes, out, error);
}

bool decode_tex_page_from_bytes(
    const std::vector<uint8_t> &bytes,
    const Palette &pal,
    bool transparent_zero,
    TexturePageData &out,
    std::string &error
) {
    if (bytes.size() >= 3 && bytes[0] == 'R' && bytes[1] == 'N' && bytes[2] == 'C') {
        error = "RNC-compressed texture pages are not supported yet";
        return false;
    }

    if (bytes.size() != static_cast<size_t>(kTexPageSize)) {
        error = "Expected 65536-byte texture page, got " + std::to_string(bytes.size()) + " bytes";
        return false;
    }

    out.width = kTexPageWidth;
    out.height = kTexPageHeight;
    out.nonzero_pixels = 0;
    out.emissive_pixels = 0;
    out.rgba.resize(static_cast<size_t>(kTexPageSize) * 4);
    out.emission_rgba.resize(static_cast<size_t>(kTexPageSize) * 4);

    BinaryReader reader(bytes);
    for (int i = 0; i < kTexPageSize; ++i) {
        uint8_t idx = 0;
        if (!reader.read_u8(idx)) {
            error = "Unexpected EOF while decoding texture page";
            return false;
        }

        const size_t pal_offset = static_cast<size_t>(idx) * 3;
        const uint8_t r = pal.rgb8[pal_offset];
        const uint8_t g = pal.rgb8[pal_offset + 1];
        const uint8_t b = pal.rgb8[pal_offset + 2];
        const uint8_t a = (transparent_zero && idx == 0) ? 0 : 255;

        const size_t px_offset = static_cast<size_t>(i) * 4;
        out.rgba[px_offset] = r;
        out.rgba[px_offset + 1] = g;
        out.rgba[px_offset + 2] = b;
        out.rgba[px_offset + 3] = a;

        if (idx != 0) {
            ++out.nonzero_pixels;
            if (is_emissive_color(r, g, b)) {
                out.emission_rgba[px_offset] = r;
                out.emission_rgba[px_offset + 1] = g;
                out.emission_rgba[px_offset + 2] = b;
                out.emission_rgba[px_offset + 3] = 255;
                ++out.emissive_pixels;
                continue;
            }
        }

        out.emission_rgba[px_offset] = 0;
        out.emission_rgba[px_offset + 1] = 0;
        out.emission_rgba[px_offset + 2] = 0;
        out.emission_rgba[px_offset + 3] = 255;
    }

    error.clear();
    return true;
}

bool load_tex_page_file(
    const std::string &path,
    const Palette &pal,
    bool transparent_zero,
    TexturePageData &out,
    std::string &error
) {
    std::vector<uint8_t> bytes;
    if (!read_file_bytes(path, bytes, error)) {
        return false;
    }
    return decode_tex_page_from_bytes(bytes, pal, transparent_zero, out, error);
}

godot::Ref<godot::Image> make_rgba8_image(int width, int height, const std::vector<uint8_t> &rgba) {
    if (width <= 0 || height <= 0) {
        return godot::Ref<godot::Image>();
    }
    const size_t expected = static_cast<size_t>(width) * static_cast<size_t>(height) * 4;
    if (rgba.size() != expected) {
        return godot::Ref<godot::Image>();
    }

    godot::PackedByteArray packed;
    packed.resize(static_cast<int64_t>(rgba.size()));
    std::memcpy(packed.ptrw(), rgba.data(), rgba.size());
    return godot::Image::create_from_data(width, height, false, godot::Image::FORMAT_RGBA8, packed);
}

godot::Ref<godot::ImageTexture> make_image_texture(const godot::Ref<godot::Image> &image) {
    if (image.is_null() || image->is_empty()) {
        return godot::Ref<godot::ImageTexture>();
    }
    return godot::ImageTexture::create_from_image(image);
}

} // namespace syndwars
