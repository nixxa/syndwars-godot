#include <cstdint>
#include <filesystem>
#include <fstream>
#include <iostream>
#include <string>
#include <vector>

#include "binary_reader.h"
#include "conf_parser.h"
#include "level_parser.h"
#include "mad_parser.h"
#include "map_blueprint.h"
#include "primveh_parser.h"

namespace fs = std::filesystem;

namespace {

int g_passed = 0;
int g_failed = 0;

#define CHECK(cond)                                                                      \
    do {                                                                                 \
        if (cond) {                                                                      \
            ++g_passed;                                                                  \
        } else {                                                                         \
            ++g_failed;                                                                  \
            std::cerr << "[FAIL] " << __FILE__ << ":" << __LINE__ << ": " #cond << "\n"; \
        }                                                                                \
    } while (0)

#define CHECK_EQ(a, b)                                                                            \
    do {                                                                                          \
        const auto _va = (a);                                                                     \
        const auto _vb = (b);                                                                     \
        if (_va == _vb) {                                                                         \
            ++g_passed;                                                                           \
        } else {                                                                                  \
            ++g_failed;                                                                           \
            std::cerr << "[FAIL] " << __FILE__ << ":" << __LINE__ << ": " #a " (" << _va          \
                      << ") != " #b " (" << _vb << ")\n";                                         \
        }                                                                                         \
    } while (0)

void test_binary_reader() {
    const std::vector<uint8_t> buf = {
        0xFE,                   // u8=254, i8=-2
        0x34, 0x12,             // u16=0x1234
        0xFF, 0xFF,             // i16=-1
        0x78, 0x56, 0x34, 0x12, // u32=0x12345678
        0xF6, 0xFF, 0xFF, 0xFF  // i32=-10
    };
    syndwars::BinaryReader r(buf);
    CHECK_EQ(r.size(), buf.size());
    CHECK_EQ(r.remaining(), buf.size());

    uint8_t u8 = 0;
    int8_t i8 = 0;
    uint16_t u16 = 0;
    int16_t i16 = 0;
    uint32_t u32 = 0;
    int32_t i32 = 0;

    CHECK(r.read_u8(u8));
    CHECK_EQ(static_cast<int>(u8), 254);

    CHECK(r.seek(0));
    CHECK(r.read_i8(i8));
    CHECK_EQ(static_cast<int>(i8), -2);

    CHECK(r.read_u16(u16));
    CHECK_EQ(u16, static_cast<uint16_t>(0x1234));

    CHECK(r.read_i16(i16));
    CHECK_EQ(static_cast<int>(i16), -1);

    CHECK(r.read_u32(u32));
    CHECK_EQ(u32, static_cast<uint32_t>(0x12345678));

    CHECK(r.read_i32(i32));
    CHECK_EQ(i32, -10);
    CHECK_EQ(r.remaining(), size_t(0));

    // Bounds checks past EOF
    CHECK(!r.read_u8(u8));
    CHECK(!r.skip(1));
    CHECK(!r.seek(buf.size() + 1));
}

void test_map001_mad(const fs::path &assets_root) {
    const fs::path mad_path = assets_root / "levels" / "MAPS" / "MAP001.MAD";
    syndwars::MadMapData mad;
    std::string error;
    CHECK(syndwars::load_mad_file(mad_path.string(), mad, error));
    if (!error.empty()) {
        std::cerr << "  error: " << error << "\n";
    }

    CHECK_EQ(mad.format_version, uint32_t(1));
    CHECK_EQ(mad.map_elements.size(), size_t(16384));
    CHECK_EQ(mad.floor_textures.size(), size_t(2428));
    CHECK_EQ(mad.face_textures.size(), size_t(358));
    CHECK_EQ(mad.object_points.size(), size_t(6708));
    CHECK_EQ(mad.object_faces3.size(), size_t(3822));
    CHECK_EQ(mad.object_faces4.size(), size_t(2564));
    CHECK_EQ(mad.objects.size(), size_t(215));
    CHECK_EQ(mad.non_empty_objects, 214);
    CHECK_EQ(mad.normals.size(), size_t(1152));
    CHECK_EQ(mad.quick_lights.size(), size_t(21472));
    CHECK_EQ(mad.full_lights.size(), size_t(174));
    CHECK_EQ(mad.active_full_lights, 173);
    CHECK_EQ(mad.traffic_nodes.size(), size_t(216));
    CHECK_EQ(mad.linked_traffic_nodes, 212);
    CHECK_EQ(mad.max_quick_light_ref, 173);
    CHECK_EQ(mad.min_alt, -58);
    CHECK_EQ(mad.max_alt, 48);
    CHECK_EQ(mad.clamped_texture_pages, 1);

    for (const syndwars::SingleFloorTexture &ft : mad.floor_textures) {
        CHECK(ft.page < syndwars::kMaxTexturePages);
        if (ft.page >= syndwars::kMaxTexturePages) {
            break;
        }
    }
    for (const syndwars::SingleTexture &tx : mad.face_textures) {
        CHECK(tx.page < syndwars::kMaxTexturePages);
        if (tx.page >= syndwars::kMaxTexturePages) {
            break;
        }
    }

    // Negative cases: empty/truncated/invalid version
    syndwars::MadMapData bad_mad;
    std::vector<uint8_t> empty_buf;
    CHECK(!syndwars::parse_mad_from_bytes(empty_buf, bad_mad, error));

    std::vector<uint8_t> ver0_buf(64, 0);
    CHECK(!syndwars::parse_mad_from_bytes(ver0_buf, bad_mad, error));

    std::vector<uint8_t> trunc_buf(40, 0);
    trunc_buf[0] = 1; // fmtver = 1, truncated before section payloads
    CHECK(!syndwars::parse_mad_from_bytes(trunc_buf, bad_mad, error));
}

void test_all_mad_maps(const fs::path &assets_root) {
    const fs::path maps_dir = assets_root / "levels" / "MAPS";
    int map_count = 0;
    for (const fs::directory_entry &entry : fs::directory_iterator(maps_dir)) {
        if (!entry.is_regular_file()) {
            continue;
        }
        const std::string fname = entry.path().filename().string();
        if (fname.size() < 7 || fname.rfind("MAP", 0) != 0
            || fname.compare(fname.size() - 4, 4, ".MAD") != 0) {
            continue;
        }
        syndwars::MadMapData mad;
        std::string error;
        const bool ok = syndwars::load_mad_file(entry.path().string(), mad, error);
        CHECK(ok);
        CHECK_EQ(mad.map_elements.size(), size_t(16384));
        if (!ok) {
            std::cerr << "  failed MAD map: " << fname << " -> " << error << "\n";
        }
        ++map_count;
    }
    CHECK_EQ(map_count, 38);
}

void test_c001l001_dat(const fs::path &assets_root) {
    const fs::path lvl_path = assets_root / "levels" / "LEVELS" / "C001L001.DAT";
    syndwars::LevelData lvl;
    std::string error;
    CHECK(syndwars::load_level_file(lvl_path.string(), lvl, error));
    if (!error.empty()) {
        std::cerr << "  error: " << error << "\n";
    }

    CHECK_EQ(lvl.format_version, uint32_t(17));
    CHECK_EQ(lvl.file_size, size_t(66329));
    CHECK_EQ(lvl.bytes_consumed, size_t(66329));
    CHECK_EQ(lvl.things.size(), size_t(218));
    CHECK_EQ(lvl.person_count, 205);
    CHECK_EQ(lvl.vehicle_count, 13);
    CHECK_EQ(lvl.agent_count, 14);
    CHECK_EQ(lvl.sthings.size(), size_t(1));
    CHECK_EQ(lvl.command_count, uint16_t(687));
    CHECK_EQ(lvl.commands.size(), size_t(687));
    CHECK_EQ(lvl.objective_count, uint16_t(1));
    CHECK_EQ(lvl.objectives.size(), size_t(1));
    CHECK_EQ(lvl.unique_id, uint16_t(1250));
    CHECK_EQ(lvl.cam_yaw, int32_t(252948));

    int matrices_checked = 0;
    for (const syndwars::LevelThingSpawn &t : lvl.things) {
        if (t.type == syndwars::kThingTypeVehicle) {
            CHECK(t.has_matrix);
            ++matrices_checked;
        }
    }
    CHECK_EQ(matrices_checked, 13);

    // Negative cases: unsupported fmtver=5, truncated payload
    syndwars::LevelData bad_lvl;
    std::vector<uint8_t> legacy_buf(16, 0);
    legacy_buf[0] = 5;
    CHECK(!syndwars::parse_level_from_bytes(legacy_buf, bad_lvl, error));

    std::vector<uint8_t> trunc_buf(16, 0);
    trunc_buf[0] = 17; // fmtver = 17
    trunc_buf[4] = 1;  // 1 thing expected, but no payload
    CHECK(!syndwars::parse_level_from_bytes(trunc_buf, bad_lvl, error));
}

void test_primveh_negative_and_conf() {
    syndwars::PrimVehData pv;
    std::string error;

    // header_version == 1 must be rejected
    std::vector<uint8_t> ver1_buf(32, 0);
    ver1_buf[0] = 1;
    CHECK(!syndwars::parse_primveh_from_bytes(ver1_buf, pv, error));

    // Truncated body must be rejected
    std::vector<uint8_t> trunc_buf(18, 0);
    trunc_buf[0] = 102;
    trunc_buf[4] = 10; // claims 10 points, but 0 bytes follow
    CHECK(!syndwars::parse_primveh_from_bytes(trunc_buf, pv, error));

    // Missing INI files must return false
    std::vector<syndwars::WeaponConfig> weapons;
    CHECK(!syndwars::load_weapons_ini("/tmp/sw_does_not_exist_weapons.ini", weapons, error));

    std::vector<syndwars::PersonConfig> people;
    CHECK(!syndwars::load_people_ini("/tmp/sw_does_not_exist_people.ini", people, error));

    // Synthetic INI round-trip checks
    const fs::path wep_ini = "/tmp/sw_test_weapons.ini";
    {
        std::ofstream f(wep_ini);
        f << "[common]\nWeaponsCount = 2\n\n"
          << "[weapon0]\nName = WEPNONE\nHitDamage = 0\n\n"
          << "[weapon1]\nName = UZI\nCategory = 1\nRangeBlocks = 5\nHitDamage = 50\nReFireDelay = 4\n";
    }
    CHECK(syndwars::load_weapons_ini(wep_ini.string(), weapons, error));
    CHECK_EQ(weapons.size(), size_t(2));
    CHECK_EQ(weapons[1].name, std::string("UZI"));
    CHECK_EQ(weapons[1].hit_damage, 50);
    CHECK_EQ(weapons[1].range_blocks, 5);
    fs::remove(wep_ini);

    const fs::path ppl_ini = "/tmp/sw_test_people.ini";
    {
        std::ofstream f(ppl_ini);
        f << "[common]\nPersonTypesCount = 2\n\n"
          << "[person0]\nName = NOPERSON\nMaxHealth = 0\n\n"
          << "[person1]\nName = AGENT\nMaxHealth = 1000\nMaxShield = 1024\nSpeed = 512\n";
    }
    CHECK(syndwars::load_people_ini(ppl_ini.string(), people, error));
    CHECK_EQ(people.size(), size_t(2));
    CHECK_EQ(people[1].name, std::string("AGENT"));
    CHECK_EQ(people[1].max_health, 1000);
    CHECK_EQ(people[1].speed, 512);
    fs::remove(ppl_ini);
}

void test_map_blueprint(const fs::path &assets_root) {
    const fs::path mad1_path = assets_root / "levels" / "MAPS" / "MAP001.MAD";
    const fs::path lvl1_path = assets_root / "levels" / "LEVELS" / "C001L001.DAT";
    const fs::path mad2_path = assets_root / "levels" / "MAPS" / "MAP002.MAD";

    syndwars::MadMapData mad1;
    syndwars::LevelData lvl1;
    std::string error;
    CHECK(syndwars::load_mad_file(mad1_path.string(), mad1, error));
    CHECK(syndwars::load_level_file(lvl1_path.string(), lvl1, error));

    syndwars::MapBlueprintConfig cfg;
    syndwars::MapBlueprintData bp1;
    CHECK(syndwars::build_map_blueprint(mad1, &lvl1, cfg, bp1, error));
    if (!error.empty()) {
        std::cerr << "  blueprint error: " << error << "\n";
    }

    CHECK_EQ(bp1.grid_width, 128);
    CHECK_EQ(bp1.grid_height, 128);
    CHECK_EQ(bp1.raw_heights_m.size(), size_t(16384));
    CHECK_EQ(bp1.smooth_heights_m.size(), size_t(16384));
    CHECK_EQ(bp1.surface_categories.size(), size_t(16384));
    CHECK_EQ(bp1.splat_rgba.size(), size_t(16384 * 4));
    CHECK_EQ(bp1.buildings.size(), size_t(214));
    CHECK_EQ(bp1.lights.size(), size_t(173));
    CHECK_EQ(bp1.traffic_nodes.size(), size_t(215));
    CHECK(bp1.has_level_data);
    CHECK_EQ(bp1.spawns.size(), size_t(218));
    CHECK_EQ(bp1.commands.size(), size_t(687));
    CHECK_EQ(bp1.objectives.size(), size_t(1));

    int cat_sum = 0;
    for (int c = 0; c < syndwars::kSurfaceCategoryCount; ++c) {
        cat_sum += bp1.category_counts[static_cast<size_t>(c)];
    }
    CHECK_EQ(cat_sum, 16384);

    bool splat_sums_ok = true;
    for (size_t i = 0; i < 16384; ++i) {
        const int s = static_cast<int>(bp1.splat_rgba[i * 4])
            + static_cast<int>(bp1.splat_rgba[i * 4 + 1])
            + static_cast<int>(bp1.splat_rgba[i * 4 + 2])
            + static_cast<int>(bp1.splat_rgba[i * 4 + 3]);
        if (s != 255) {
            splat_sums_ok = false;
            break;
        }
    }
    CHECK(splat_sums_ok);

    bool buildings_valid = true;
    int canal_bridges_matched = 0;
    int ped_ramps_matched = 0;
    bool gate_arch_matched = false;
    for (const syndwars::BuildingFootprint &b : bp1.buildings) {
        if (b.max_x < b.min_x || b.max_y < b.min_y || b.max_z < b.min_z
            || b.archetype.empty() || b.floor_count < 1 || b.face_count <= 0) {
            buildings_valid = false;
            break;
        }
        if (b.object_index == 50 && b.archetype == "gate_arch") {
            gate_arch_matched = true;
        }
        if (b.object_index == 62 || b.object_index == 63 || b.object_index == 65
            || b.object_index == 66 || b.object_index == 67 || b.object_index == 68
            || b.object_index == 167 || b.object_index == 168 || b.object_index == 169
            || b.object_index == 170) {
            if (b.archetype == "bridge_or_overpass") {
                ++canal_bridges_matched;
            }
        }
        if (b.object_index == 148 || b.object_index == 156) {
            if (b.archetype == "bridge_ramp") {
                ++ped_ramps_matched;
            }
        }
    }
    CHECK(buildings_valid);
    CHECK(gate_arch_matched);
    CHECK_EQ(canal_bridges_matched, 10);
    CHECK_EQ(ped_ramps_matched, 2);

    bool traffic_links_valid = true;
    int total_resolved_neighbors = 0;
    for (const syndwars::BlueprintTrafficNode &tn : bp1.traffic_nodes) {
        for (int n : tn.neighbor_nodes) {
            if (n < 1 || n > static_cast<int>(bp1.traffic_nodes.size())) {
                traffic_links_valid = false;
                break;
            }
            ++total_resolved_neighbors;
        }
        if (!traffic_links_valid) {
            break;
        }
    }
    CHECK(traffic_links_valid);
    CHECK(total_resolved_neighbors > 0);

    // height_smooth_passes == 0 must preserve raw heights identically.
    syndwars::MapBlueprintConfig raw_cfg;
    raw_cfg.height_smooth_passes = 0;
    syndwars::MapBlueprintData bp1_raw;
    CHECK(syndwars::build_map_blueprint(mad1, nullptr, raw_cfg, bp1_raw, error));
    CHECK(!bp1_raw.has_level_data);
    CHECK(bp1_raw.smooth_heights_m == bp1_raw.raw_heights_m);

    // Second map without level data (verifies cross-map reusability).
    syndwars::MadMapData mad2;
    CHECK(syndwars::load_mad_file(mad2_path.string(), mad2, error));
    syndwars::MapBlueprintData bp2;
    CHECK(syndwars::build_map_blueprint(mad2, nullptr, cfg, bp2, error));
    CHECK(!bp2.has_level_data);
    CHECK(!bp2.buildings.empty());

    // Negative check: invalid tile_size_m and empty MAD.
    syndwars::MapBlueprintConfig bad_cfg;
    bad_cfg.tile_size_m = 0.0f;
    syndwars::MapBlueprintData bp_bad;
    CHECK(!syndwars::build_map_blueprint(mad1, nullptr, bad_cfg, bp_bad, error));
    syndwars::MadMapData empty_mad;
    CHECK(!syndwars::build_map_blueprint(empty_mad, nullptr, cfg, bp_bad, error));
}

} // namespace

int main(int argc, char **argv) {
    const fs::path assets_root = (argc > 1) ? fs::path(argv[1]) : fs::path("/workspace/assets");

    test_binary_reader();
    test_map001_mad(assets_root);
    test_all_mad_maps(assets_root);
    test_c001l001_dat(assets_root);
    test_primveh_negative_and_conf();
    test_map_blueprint(assets_root);

    std::cout << "[C++ TEST] passed=" << g_passed << " failed=" << g_failed << "\n";
    return (g_failed == 0) ? 0 : 1;
}
