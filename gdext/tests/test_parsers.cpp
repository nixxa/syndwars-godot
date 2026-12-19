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
    CHECK_EQ(lvl.objective_count, uint16_t(1));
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

} // namespace

int main(int argc, char **argv) {
    const fs::path assets_root = (argc > 1) ? fs::path(argv[1]) : fs::path("/workspace/assets");

    test_binary_reader();
    test_map001_mad(assets_root);
    test_all_mad_maps(assets_root);
    test_c001l001_dat(assets_root);
    test_primveh_negative_and_conf();

    std::cout << "[C++ TEST] passed=" << g_passed << " failed=" << g_failed << "\n";
    return (g_failed == 0) ? 0 : 1;
}
