#include "conf_parser.h"

#include <algorithm>
#include <cctype>
#include <cstdlib>
#include <sstream>
#include <unordered_map>

#include "binary_reader.h"

namespace syndwars {

namespace {

std::string trim(const std::string &s) {
    size_t start = 0;
    while (start < s.size() && std::isspace(static_cast<unsigned char>(s[start]))) {
        ++start;
    }
    size_t end = s.size();
    while (end > start && std::isspace(static_cast<unsigned char>(s[end - 1]))) {
        --end;
    }
    return s.substr(start, end - start);
}

using IniSectionMap = std::unordered_map<std::string, std::string>;
using IniData = std::unordered_map<std::string, IniSectionMap>;

bool parse_ini_file(const std::string &path, IniData &out, std::string &error) {
    std::vector<uint8_t> bytes;
    if (!read_file_bytes(path, bytes, error)) {
        return false;
    }

    out.clear();
    std::string text(bytes.begin(), bytes.end());
    std::istringstream iss(text);
    std::string line;
    std::string current_section;

    while (std::getline(iss, line)) {
        std::string cleaned = trim(line);
        if (cleaned.empty() || cleaned[0] == ';' || cleaned[0] == '#') {
            continue;
        }
        if (cleaned.front() == '[' && cleaned.back() == ']') {
            current_section = trim(cleaned.substr(1, cleaned.size() - 2));
            out[current_section];
            continue;
        }
        const size_t eq = cleaned.find('=');
        if (eq == std::string::npos || current_section.empty()) {
            continue;
        }
        const std::string key = trim(cleaned.substr(0, eq));
        const std::string val = trim(cleaned.substr(eq + 1));
        out[current_section][key] = val;
    }

    error.clear();
    return true;
}

int get_int(const IniSectionMap &sec, const char *key, int fallback = 0) {
    auto it = sec.find(key);
    if (it == sec.end() || it->second.empty()) {
        return fallback;
    }
    return std::atoi(it->second.c_str());
}

std::string get_str(const IniSectionMap &sec, const char *key, const char *fallback = "") {
    auto it = sec.find(key);
    if (it == sec.end()) {
        return fallback;
    }
    return it->second;
}

} // namespace

bool load_weapons_ini(const std::string &path, std::vector<WeaponConfig> &out, std::string &error) {
    IniData ini;
    if (!parse_ini_file(path, ini, error)) {
        return false;
    }

    auto common_it = ini.find("common");
    int count = 0;
    if (common_it != ini.end()) {
        count = get_int(common_it->second, "WeaponsCount", 0);
    }

    out.clear();
    for (int i = 0; count == 0 || i < count; ++i) {
        const std::string sec_name = "weapon" + std::to_string(i);
        auto sec_it = ini.find(sec_name);
        if (sec_it == ini.end()) {
            if (count == 0) {
                break;
            }
            continue;
        }
        const IniSectionMap &sec = sec_it->second;
        WeaponConfig w;
        w.id = i;
        w.name = get_str(sec, "Name");
        w.category = get_int(sec, "Category");
        w.range_blocks = get_int(sec, "RangeBlocks");
        w.hit_damage = get_int(sec, "HitDamage");
        w.refire_delay = get_int(sec, "ReFireDelay");
        w.weight = get_int(sec, "Weight");
        w.energy_used = get_int(sec, "EnergyUsed");
        w.accuracy = get_int(sec, "Accuracy");
        w.target_type = get_int(sec, "TargetType");
        w.target_mode = get_int(sec, "TargetMode");
        w.sprite = get_int(sec, "Sprite");
        w.cost = get_int(sec, "Cost");
        w.research_funding = get_int(sec, "ResearchFunding");
        w.research_percent_per_day = get_int(sec, "ResearchPercentPerDay");
        out.push_back(w);
    }

    if (out.empty()) {
        error = "No [weaponN] sections found in " + path;
        return false;
    }

    error.clear();
    return true;
}

bool load_people_ini(const std::string &path, std::vector<PersonConfig> &out, std::string &error) {
    IniData ini;
    if (!parse_ini_file(path, ini, error)) {
        return false;
    }

    auto common_it = ini.find("common");
    int count = 0;
    if (common_it != ini.end()) {
        count = get_int(common_it->second, "PersonTypesCount", 0);
    }

    out.clear();
    for (int i = 0; count == 0 || i < count; ++i) {
        const std::string sec_name = "person" + std::to_string(i);
        auto sec_it = ini.find(sec_name);
        if (sec_it == ini.end()) {
            if (count == 0) {
                break;
            }
            continue;
        }
        const IniSectionMap &sec = sec_it->second;
        PersonConfig p;
        p.id = i;
        p.name = get_str(sec, "Name");
        p.max_health = get_int(sec, "MaxHealth");
        p.max_shield = get_int(sec, "MaxShield");
        p.maximum_stamina = get_int(sec, "MaximumStamina");
        p.max_energy = get_int(sec, "MaxEnergy");
        p.persuade_required = get_int(sec, "PersuadeRequired");
        p.persuade_worth = get_int(sec, "PersuadeWorth");
        p.speed = get_int(sec, "Speed");
        out.push_back(p);
    }

    if (out.empty()) {
        error = "No [personN] sections found in " + path;
        return false;
    }

    error.clear();
    return true;
}

} // namespace syndwars
