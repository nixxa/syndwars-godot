#include "primveh_builder.h"

#include <array>

#include "mesh_utils.h"

namespace syndwars {

godot::Dictionary build_primveh_meshes_dict(const PrimVehData &pv, float tile_size_m) {
    godot::Dictionary result;
    if (tile_size_m <= 0.0f) {
        result["ok"] = false;
        result["error"] = "tile_size_m must be positive";
        return result;
    }

    const float unit_scale = tile_size_m / 256.0f;
    godot::Dictionary models_dict;
    int total_triangles = 0;
    int skipped_faces = 0;

    for (size_t obj_idx = 1; obj_idx < pv.objects.size(); ++obj_idx) {
        const SingleObject &obj = pv.objects[obj_idx];
        if (obj.numb_faces == 0 && obj.numb_faces4 == 0) {
            continue;
        }

        std::array<SurfaceBucket, kSurfaceBucketCount> buckets;
        const int obj_tris = emit_single_object_geometry(
            obj,
            pv.points,
            pv.faces3,
            pv.faces4,
            pv.face_textures,
            pv.prim4_textures,
            unit_scale,
            buckets,
            nullptr,
            skipped_faces
        );
        if (obj_tris == 0) {
            continue;
        }

        godot::PackedInt32Array surface_pages;
        godot::Ref<godot::ArrayMesh> mesh = build_array_mesh_from_buckets(buckets, surface_pages);
        total_triangles += obj_tris;

        godot::Dictionary model;
        model["object_index"] = static_cast<int64_t>(obj_idx);
        model["mesh"] = mesh;
        model["surface_pages"] = surface_pages;
        model["triangle_count"] = obj_tris;
        models_dict[static_cast<int64_t>(obj_idx)] = model;
    }

    result["ok"] = true;
    result["error"] = "";
    result["model_count"] = models_dict.size();
    result["total_triangles"] = total_triangles;
    result["skipped_faces"] = skipped_faces;
    result["models"] = models_dict;
    return result;
}

} // namespace syndwars
