#ifndef SYNDWARS_SW_CORE_H
#define SYNDWARS_SW_CORE_H

#include <godot_cpp/classes/ref_counted.hpp>
#include <godot_cpp/variant/dictionary.hpp>
#include <godot_cpp/variant/string.hpp>

namespace syndwars {

class SWCore : public godot::RefCounted {
    GDCLASS(SWCore, godot::RefCounted)

protected:
    static void _bind_methods();

public:
    SWCore() = default;
    ~SWCore() override = default;

    godot::String get_banner() const;
    godot::Dictionary inspect_mad_file(const godot::String &path) const;
};

} // namespace syndwars

#endif // SYNDWARS_SW_CORE_H
