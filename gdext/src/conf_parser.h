#ifndef SYNDWARS_CONF_PARSER_H
#define SYNDWARS_CONF_PARSER_H

#include <string>
#include <vector>

namespace syndwars {

struct WeaponConfig {
    int id = 0;
    std::string name;
    int category = 0;
    int range_blocks = 0;
    int hit_damage = 0;
    int refire_delay = 0;
    int weight = 0;
    int energy_used = 0;
    int accuracy = 0;
    int target_type = 0;
    int target_mode = 0;
    int sprite = 0;
    int cost = 0;
    int research_funding = 0;
    int research_percent_per_day = 0;
};

struct PersonConfig {
    int id = 0;
    std::string name;
    int max_health = 0;
    int max_shield = 0;
    int maximum_stamina = 0;
    int max_energy = 0;
    int persuade_required = 0;
    int persuade_worth = 0;
    int speed = 0;
};

/**
 * Loads weapon definitions from conf/weapons.ini.
 */
bool load_weapons_ini(const std::string &path, std::vector<WeaponConfig> &out, std::string &error);

/**
 * Loads person type definitions from conf/people.ini.
 */
bool load_people_ini(const std::string &path, std::vector<PersonConfig> &out, std::string &error);

} // namespace syndwars

#endif // SYNDWARS_CONF_PARSER_H
