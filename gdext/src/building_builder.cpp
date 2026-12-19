#include "building_builder.h"

#include <array>
#include <vector>

#include <godot_cpp/classes/concave_polygon_shape3d.hpp>
#include <godot_cpp/variant/vector3.hpp>

#include "mesh_utils.h"

namespace syndwars {

godot::Dictionary build_map_objects_dict(
    const MadMapData &mad,
    float tile_size_m,
    bool build_collisions
) {
    godot::Dictionary result;
    if (tile_size_m <= 0.0f) {
        result["ok"] = false;
        result["error"] = "tile_size_m must be positive";
        return result;
    }

    const float unit_scale = tile_size_m / 256.0f;
    godot::Array objects_arr;
    int total_triangles = 0;
    int total_surfaces = 0;
    int skipped_faces = 0;

    for (size_t obj_idx = 1; obj_idx < mad.objects.size(); ++obj_idx) {
        const SingleObject &obj = mad.objects[obj_idx];
        if (obj.numb_faces == 0 && obj.numb_faces4 == 0) {
            continue;
        }

        std::array<SurfaceBucket, kSurfaceBucketCount> buckets;
        std::vector<godot::Vector3> collision_faces;
        const int obj_tris = emit_single_object_geometry(
            obj,
            mad.object_points,
            mad.object_faces3,
            mad.object_faces4,
            mad.face_textures,
            mad.floor_textures,
            unit_scale,
            buckets,
            build_collisions ? &collision_faces : nullptr,
            skipped_faces
        );
        if (obj_tris == 0) {
            continue;
        }

        godot::PackedInt32Array surface_pages;
        godot::Ref<godot::ArrayMesh> mesh = build_array_mesh_from_buckets(buckets, surface_pages);
        total_surfaces += static_cast<int>(surface_pages.size());
        total_triangles += obj_tris;

        godot::Dictionary obj_dict;
        obj_dict["object_index"] = static_cast<int64_t>(obj_idx);
        obj_dict["object_no"] = static_cast<int64_t>(obj.object_no);
        obj_dict["thing_no"] = static_cast<int64_t>(obj.thing_no);
        obj_dict["world_pos"] = godot::Vector3(
            static_cast<float>(obj.map_x) * unit_scale,
            static_cast<float>(obj.offset_y) * unit_scale,
            static_cast<float>(obj.map_z) * unit_scale
        );
        obj_dict["mesh"] = mesh;
        obj_dict["surface_pages"] = surface_pages;
        obj_dict["triangle_count"] = obj_tris;

        if (build_collisions) {
            godot::Ref<godot::ConcavePolygonShape3D> shape;
            shape.instantiate();
            shape->set_faces(to_packed_array<godot::PackedVector3Array>(collision_faces));
            obj_dict["collision_shape"] = shape;
        }

        objects_arr.append(obj_dict);
    }

    result["ok"] = true;
    result["error"] = "";
    result["object_count"] = objects_arr.size();
    result["total_triangles"] = total_triangles;
    result["total_surfaces"] = total_surfaces;
    result["skipped_faces"] = skipped_faces;
    result["objects"] = objects_arr;
    return result;
}

} // namespace syndwars
