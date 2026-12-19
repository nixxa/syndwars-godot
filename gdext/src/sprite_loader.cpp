#include "sprite_loader.h"

#include <algorithm>
#include <cctype>
#include <filesystem>
#include <map>
#include <unordered_set>
#include <vector>

#include <godot_cpp/classes/image.hpp>
#include <godot_cpp/classes/image_texture.hpp>
#include <godot_cpp/classes/object.hpp>
#include <godot_cpp/classes/ref.hpp>
#include <godot_cpp/variant/array.hpp>

#include "palette_texture.h"

namespace fs = std::filesystem;

namespace syndwars {

namespace {

struct SpriteFrameEntry {
    int frame = 0;
    std::string path;
};

bool parse_nonneg_int(const std::string &s, int &out) {
    if (s.empty()) {
        return false;
    }
    int val = 0;
    for (unsigned char ch : s) {
        if (!std::isdigit(ch)) {
            return false;
        }
        val = val * 10 + (ch - '0');
    }
    out = val;
    return true;
}

godot::Dictionary build_frame_dict(
    int frame_index,
    const godot::Ref<godot::Image> &image,
    bool mirrored,
    bool create_textures
) {
    godot::Dictionary d;
    d["frame"] = frame_index;
    d["width"] = image->get_width();
    d["height"] = image->get_height();
    d["mirrored"] = mirrored;
    d["image"] = image;
    if (create_textures) {
        d["texture"] = make_image_texture(image);
    }
    return d;
}

} // namespace

std::string resolve_character_folder(const std::string &name) {
    if (name == "agent") {
        return "agent-red";
    }
    if (name == "civilian") {
        return "briefc_m-grey";
    }
    if (name == "police") {
        return "police_m-blue";
    }
    if (name == "enemy") {
        return "mercen_m-black";
    }
    if (name == "zealot") {
        return "zealot-white";
    }
    return name;
}

bool parse_sprite_filename(
    const std::string &filename,
    std::string &anim,
    int &angle,
    int &frame
) {
    constexpr const char *kExt = ".png";
    constexpr size_t kExtLen = 4;
    if (filename.size() <= kExtLen
        || filename.compare(filename.size() - kExtLen, kExtLen, kExt) != 0) {
        return false;
    }

    const std::string stem = filename.substr(0, filename.size() - kExtLen);
    const size_t f_pos = stem.rfind("_f");
    if (f_pos == std::string::npos || f_pos == 0) {
        return false;
    }

    const std::string frame_str = stem.substr(f_pos + 2);
    if (!parse_nonneg_int(frame_str, frame)) {
        return false;
    }

    const size_t ang_pos = stem.rfind("_ang", f_pos);
    if (ang_pos == std::string::npos || ang_pos == 0) {
        return false;
    }

    const std::string ang_str = stem.substr(ang_pos + 4, f_pos - (ang_pos + 4));
    if (!parse_nonneg_int(ang_str, angle) || angle < 0 || angle > 7) {
        return false;
    }

    anim = stem.substr(0, ang_pos);
    return !anim.empty();
}

godot::Dictionary load_character_sprites_dict(
    const godot::String &sprites_root,
    const godot::String &character_name,
    const godot::PackedStringArray &anim_filter,
    bool create_textures
) {
    godot::Dictionary result;
    const std::string root_str = sprites_root.utf8().get_data();
    const std::string char_str = character_name.utf8().get_data();
    const std::string folder = resolve_character_folder(char_str);
    const fs::path dir_path = fs::path(root_str) / folder;

    result["character"] = character_name;
    result["folder"] = godot::String(folder.c_str());
    result["dir_path"] = godot::String(dir_path.string().c_str());

    std::error_code ec;
    if (!fs::exists(dir_path, ec) || !fs::is_directory(dir_path, ec)) {
        result["ok"] = false;
        result["raw_file_count"] = 0;
        result["animation_count"] = 0;
        result["total_loaded_frames"] = 0;
        result["animations"] = godot::Dictionary();
        result["error"] = "Sprite directory not found: " + godot::String(dir_path.string().c_str());
        return result;
    }

    std::unordered_set<std::string> filter_set;
    for (int64_t i = 0; i < anim_filter.size(); ++i) {
        filter_set.insert(anim_filter[i].utf8().get_data());
    }

    // anim -> angle -> sorted frames
    std::map<std::string, std::map<int, std::vector<SpriteFrameEntry>>> grouped;
    int raw_file_count = 0;

    for (const fs::directory_entry &entry : fs::directory_iterator(dir_path, ec)) {
        if (!entry.is_regular_file(ec)) {
            continue;
        }
        const std::string fname = entry.path().filename().string();
        std::string anim;
        int angle = 0;
        int frame = 0;
        if (!parse_sprite_filename(fname, anim, angle, frame)) {
            continue;
        }
        ++raw_file_count;
        if (!filter_set.empty() && filter_set.find(anim) == filter_set.end()) {
            continue;
        }
        grouped[anim][angle].push_back({frame, entry.path().string()});
    }

    if (ec) {
        result["ok"] = false;
        result["raw_file_count"] = raw_file_count;
        result["animation_count"] = 0;
        result["total_loaded_frames"] = 0;
        result["animations"] = godot::Dictionary();
        result["error"] = godot::String(ec.message().c_str());
        return result;
    }

    godot::Dictionary animations_dict;
    int total_loaded_frames = 0;

    for (auto &anim_pair : grouped) {
        const std::string &anim_name = anim_pair.first;
        auto &angles_map = anim_pair.second;

        godot::Dictionary directions_dict;
        std::vector<std::vector<godot::Ref<godot::Image>>> loaded_images(8);
        std::vector<std::vector<int>> loaded_frame_indices(8);

        // First load all directions that exist on disk
        for (auto &ang_pair : angles_map) {
            const int dir = ang_pair.first;
            auto &entries = ang_pair.second;
            std::sort(entries.begin(), entries.end(), [](const SpriteFrameEntry &a, const SpriteFrameEntry &b) {
                return a.frame < b.frame;
            });

            godot::Array frames_arr;
            for (const SpriteFrameEntry &e : entries) {
                godot::Ref<godot::Image> img = godot::Image::load_from_file(godot::String(e.path.c_str()));
                if (img.is_null() || img->is_empty()) {
                    continue;
                }
                loaded_images[static_cast<size_t>(dir)].push_back(img);
                loaded_frame_indices[static_cast<size_t>(dir)].push_back(e.frame);
                frames_arr.append(build_frame_dict(e.frame, img, false, create_textures));
                ++total_loaded_frames;
            }
            if (!frames_arr.is_empty()) {
                directions_dict[dir] = frames_arr;
            }
        }

        // Synthesize mirrored directions 5..7 from 3..1 when absent
        for (int dir = 5; dir <= 7; ++dir) {
            if (directions_dict.has(dir)) {
                continue;
            }
            const int src_dir = 8 - dir;
            const auto &src_imgs = loaded_images[static_cast<size_t>(src_dir)];
            const auto &src_indices = loaded_frame_indices[static_cast<size_t>(src_dir)];
            if (src_imgs.empty()) {
                continue;
            }
            godot::Array frames_arr;
            for (size_t k = 0; k < src_imgs.size(); ++k) {
                godot::Ref<godot::Image> mirrored_img(
                    godot::Object::cast_to<godot::Image>(src_imgs[k]->duplicate().ptr())
                );
                if (mirrored_img.is_null() || mirrored_img->is_empty()) {
                    continue;
                }
                mirrored_img->flip_x();
                frames_arr.append(build_frame_dict(src_indices[k], mirrored_img, true, create_textures));
                ++total_loaded_frames;
            }
            if (!frames_arr.is_empty()) {
                directions_dict[dir] = frames_arr;
            }
        }

        if (directions_dict.is_empty()) {
            continue;
        }

        const int dir_count = directions_dict.size();
        godot::Dictionary anim_entry;
        anim_entry["direction_count"] = dir_count;
        anim_entry["has_full_8_dirs"] = (dir_count == 8);
        anim_entry["directions"] = directions_dict;
        animations_dict[godot::String(anim_name.c_str())] = anim_entry;
    }

    result["ok"] = !animations_dict.is_empty();
    result["raw_file_count"] = raw_file_count;
    result["animation_count"] = animations_dict.size();
    result["total_loaded_frames"] = total_loaded_frames;
    result["animations"] = animations_dict;
    result["error"] = animations_dict.is_empty() ? godot::String("No matching sprite frames loaded") : godot::String("");
    return result;
}

godot::Dictionary list_character_sprite_sets_dict(const godot::String &sprites_root) {
    godot::Dictionary result;
    result["sprites_root"] = sprites_root;

    const fs::path root_path(sprites_root.utf8().get_data());
    std::error_code ec;
    if (!fs::exists(root_path, ec) || !fs::is_directory(root_path, ec)) {
        result["ok"] = false;
        result["count"] = 0;
        result["sets"] = godot::PackedStringArray();
        result["error"] = "Sprites root directory not found";
        return result;
    }

    std::vector<std::string> sets;
    for (const fs::directory_entry &sub : fs::directory_iterator(root_path, ec)) {
        if (!sub.is_directory(ec)) {
            continue;
        }
        bool has_sprite = false;
        std::error_code inner_ec;
        for (const fs::directory_entry &file : fs::directory_iterator(sub.path(), inner_ec)) {
            if (!file.is_regular_file(inner_ec)) {
                continue;
            }
            std::string anim;
            int angle = 0;
            int frame = 0;
            if (parse_sprite_filename(file.path().filename().string(), anim, angle, frame)) {
                has_sprite = true;
                break;
            }
        }
        if (has_sprite) {
            sets.push_back(sub.path().filename().string());
        }
    }

    std::sort(sets.begin(), sets.end());
    godot::PackedStringArray packed;
    for (const std::string &s : sets) {
        packed.append(godot::String(s.c_str()));
    }

    result["ok"] = true;
    result["count"] = static_cast<int64_t>(sets.size());
    result["sets"] = packed;
    result["error"] = "";
    return result;
}

} // namespace syndwars
