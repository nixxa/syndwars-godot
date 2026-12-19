#ifndef SYNDWARS_PALETTE_TEXTURE_H
#define SYNDWARS_PALETTE_TEXTURE_H

#include <array>
#include <cstdint>
#include <string>
#include <vector>

#include <godot_cpp/classes/image.hpp>
#include <godot_cpp/classes/image_texture.hpp>
#include <godot_cpp/classes/ref.hpp>

namespace syndwars {

constexpr int kPaletteEntries = 256;
constexpr int kPaletteSize = kPaletteEntries * 3;
constexpr int kTexPageWidth = 256;
constexpr int kTexPageHeight = 256;
constexpr int kTexPageSize = kTexPageWidth * kTexPageHeight;

struct Palette {
    std::array<uint8_t, kPaletteSize> rgb8{};
    bool is_6bit_source = false;
};

struct TexturePageData {
    int width = kTexPageWidth;
    int height = kTexPageHeight;
    std::vector<uint8_t> rgba;
    std::vector<uint8_t> emission_rgba;
    int nonzero_pixels = 0;
    int emissive_pixels = 0;
};

/**
 * Parses a 768-byte RGB palette (auto-expanding 6-bit VGA palettes to 8-bit).
 */
bool load_palette_from_bytes(const std::vector<uint8_t> &bytes, Palette &out, std::string &error);

/**
 * Loads and parses a 768-byte palette file from disk.
 */
bool load_palette_file(const std::string &path, Palette &out, std::string &error);

/**
 * Decodes a 256x256 indexed tex00..05 texture page into RGBA8 albedo and emission buffers.
 */
bool decode_tex_page_from_bytes(
    const std::vector<uint8_t> &bytes,
    const Palette &pal,
    bool transparent_zero,
    TexturePageData &out,
    std::string &error
);

/**
 * Loads and decodes a tex00..05 texture page file from disk.
 */
bool load_tex_page_file(
    const std::string &path,
    const Palette &pal,
    bool transparent_zero,
    TexturePageData &out,
    std::string &error
);

godot::Ref<godot::Image> make_rgba8_image(int width, int height, const std::vector<uint8_t> &rgba);
godot::Ref<godot::ImageTexture> make_image_texture(const godot::Ref<godot::Image> &image);

} // namespace syndwars

#endif // SYNDWARS_PALETTE_TEXTURE_H
