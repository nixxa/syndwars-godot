#ifndef SYNDWARS_MESH_UTILS_H
#define SYNDWARS_MESH_UTILS_H

#include <algorithm>
#include <array>
#include <cmath>
#include <cstring>
#include <vector>

#include <godot_cpp/classes/array_mesh.hpp>
#include <godot_cpp/classes/mesh.hpp>
#include <godot_cpp/classes/ref.hpp>
#include <godot_cpp/variant/array.hpp>
#include <godot_cpp/variant/packed_int32_array.hpp>
#include <godot_cpp/variant/packed_vector2_array.hpp>
#include <godot_cpp/variant/packed_vector3_array.hpp>
#include <godot_cpp/variant/vector2.hpp>
#include <godot_cpp/variant/vector3.hpp>

#include "mad_parser.h"

namespace syndwars {

constexpr int kUntexturedBucket = kMaxTexturePages; // 6
constexpr int kSurfaceBucketCount = kMaxTexturePages + 1;

struct SurfaceBucket {
    std::vector<godot::Vector3> vertices;
    std::vector<godot::Vector3> normals;
    std::vector<godot::Vector2> uvs;
};

inline void push_triangle(
    SurfaceBucket &bucket,
    std::vector<godot::Vector3> *collision_faces,
    const godot::Vector3 &a,
    const godot::Vector3 &b,
    const godot::Vector3 &c,
    const godot::Vector2 &uva,
    const godot::Vector2 &uvb,
    const godot::Vector2 &uvc
) {
    godot::Vector3 normal = (c - a).cross(b - a);
    const float len_sq = normal.length_squared();
    if (len_sq > 1e-12f) {
        normal /= std::sqrt(len_sq);
    } else {
        normal = godot::Vector3(0.0f, 1.0f, 0.0f);
    }

    bucket.vertices.push_back(a);
    bucket.vertices.push_back(b);
    bucket.vertices.push_back(c);

    bucket.normals.push_back(normal);
    bucket.normals.push_back(normal);
    bucket.normals.push_back(normal);

    bucket.uvs.push_back(uva);
    bucket.uvs.push_back(uvb);
    bucket.uvs.push_back(uvc);

    if (collision_faces != nullptr) {
        collision_faces->push_back(a);
        collision_faces->push_back(b);
        collision_faces->push_back(c);
    }
}

template <typename PackedT, typename VecT>
PackedT to_packed_array(const std::vector<VecT> &src) {
    PackedT out;
    out.resize(static_cast<int64_t>(src.size()));
    if (!src.empty()) {
        std::memcpy(out.ptrw(), src.data(), src.size() * sizeof(VecT));
    }
    return out;
}

template <size_t BucketCount>
inline godot::Ref<godot::ArrayMesh> build_array_mesh_from_buckets(
    const std::array<SurfaceBucket, BucketCount> &buckets,
    godot::PackedInt32Array &out_surface_pages
) {
    godot::Ref<godot::ArrayMesh> mesh;
    mesh.instantiate();
    out_surface_pages.clear();

    for (size_t b = 0; b < BucketCount; ++b) {
        const SurfaceBucket &bucket = buckets[b];
        if (bucket.vertices.empty()) {
            continue;
        }
        godot::Array arrays;
        arrays.resize(godot::Mesh::ARRAY_MAX);
        arrays[godot::Mesh::ARRAY_VERTEX] = to_packed_array<godot::PackedVector3Array>(bucket.vertices);
        arrays[godot::Mesh::ARRAY_NORMAL] = to_packed_array<godot::PackedVector3Array>(bucket.normals);
        arrays[godot::Mesh::ARRAY_TEX_UV] = to_packed_array<godot::PackedVector2Array>(bucket.uvs);

        mesh->add_surface_from_arrays(godot::Mesh::PRIMITIVE_TRIANGLES, arrays);
        out_surface_pages.append(b < static_cast<size_t>(kMaxTexturePages) ? static_cast<int32_t>(b) : -1);
    }

    return mesh;
}

inline bool read_point_scaled(
    const std::vector<SinglePoint> &points,
    int16_t idx,
    float unit_scale,
    godot::Vector3 &out
) {
    if (idx < 0 || static_cast<size_t>(idx) >= points.size()) {
        return false;
    }
    const SinglePoint &pt = points[static_cast<size_t>(idx)];
    out = godot::Vector3(
        static_cast<float>(pt.x) * unit_scale,
        static_cast<float>(pt.y) * unit_scale,
        static_cast<float>(pt.z) * unit_scale
    );
    return true;
}

template <size_t BucketCount>
inline int emit_single_object_geometry(
    const SingleObject &obj,
    const std::vector<SinglePoint> &points,
    const std::vector<SingleObjectFace3> &faces3,
    const std::vector<SingleObjectFace4> &faces4,
    const std::vector<SingleTexture> &face_textures,
    const std::vector<SingleFloorTexture> &floor_textures,
    float unit_scale,
    std::array<SurfaceBucket, BucketCount> &buckets,
    std::vector<godot::Vector3> *collision_faces,
    int &skipped_faces
) {
    int emitted_tris = 0;

    const size_t f3_start = obj.start_face;
    const size_t f3_end = std::min(f3_start + static_cast<size_t>(obj.numb_faces), faces3.size());
    for (size_t fi = f3_start; fi < f3_end; ++fi) {
        const SingleObjectFace3 &f = faces3[fi];
        godot::Vector3 p0;
        godot::Vector3 p1;
        godot::Vector3 p2;
        if (!read_point_scaled(points, f.point_no[0], unit_scale, p0)
            || !read_point_scaled(points, f.point_no[1], unit_scale, p1)
            || !read_point_scaled(points, f.point_no[2], unit_scale, p2)) {
            ++skipped_faces;
            continue;
        }

        godot::Vector2 uv0(0.0f, 0.0f);
        godot::Vector2 uv1(1.0f, 0.0f);
        godot::Vector2 uv2(0.0f, 1.0f);
        int bucket_idx = kUntexturedBucket;

        if (f.texture < face_textures.size()) {
            const SingleTexture &tx = face_textures[f.texture];
            if (tx.page < kMaxTexturePages) {
                bucket_idx = static_cast<int>(tx.page);
            }
            uv0 = godot::Vector2(static_cast<float>(tx.u[0]) / 256.0f, static_cast<float>(tx.v[0]) / 256.0f);
            uv1 = godot::Vector2(static_cast<float>(tx.u[1]) / 256.0f, static_cast<float>(tx.v[1]) / 256.0f);
            uv2 = godot::Vector2(static_cast<float>(tx.u[2]) / 256.0f, static_cast<float>(tx.v[2]) / 256.0f);
        }

        push_triangle(buckets[static_cast<size_t>(bucket_idx)], collision_faces, p0, p1, p2, uv0, uv1, uv2);
        ++emitted_tris;
    }

    const size_t f4_start = obj.start_face4;
    const size_t f4_end = std::min(f4_start + static_cast<size_t>(obj.numb_faces4), faces4.size());
    for (size_t fi = f4_start; fi < f4_end; ++fi) {
        const SingleObjectFace4 &f = faces4[fi];
        godot::Vector3 p0;
        godot::Vector3 p1;
        godot::Vector3 p2;
        godot::Vector3 p3;
        if (!read_point_scaled(points, f.point_no[0], unit_scale, p0)
            || !read_point_scaled(points, f.point_no[1], unit_scale, p1)
            || !read_point_scaled(points, f.point_no[2], unit_scale, p2)
            || !read_point_scaled(points, f.point_no[3], unit_scale, p3)) {
            ++skipped_faces;
            continue;
        }

        godot::Vector2 uv0(0.0f, 0.0f);
        godot::Vector2 uv1(1.0f, 0.0f);
        godot::Vector2 uv2(0.0f, 1.0f);
        godot::Vector2 uv3(1.0f, 1.0f);
        int bucket_idx = kUntexturedBucket;

        if (f.texture < floor_textures.size()) {
            const SingleFloorTexture &ft = floor_textures[f.texture];
            if (ft.page < kMaxTexturePages) {
                bucket_idx = static_cast<int>(ft.page);
            }
            const godot::Vector2 t0(static_cast<float>(ft.u[0]) / 256.0f, static_cast<float>(ft.v[0]) / 256.0f);
            const godot::Vector2 t1(static_cast<float>(ft.u[1]) / 256.0f, static_cast<float>(ft.v[1]) / 256.0f);
            const godot::Vector2 t2(static_cast<float>(ft.u[2]) / 256.0f, static_cast<float>(ft.v[2]) / 256.0f);
            const godot::Vector2 t3(static_cast<float>(ft.u[3]) / 256.0f, static_cast<float>(ft.v[3]) / 256.0f);

            uv0 = t0;
            uv2 = t1;
            if ((f.g_flags & 0x20u) != 0) {
                uv3 = t2;
                uv1 = t3;
            } else {
                uv1 = t2;
                uv3 = t3;
            }
        }

        SurfaceBucket &bucket = buckets[static_cast<size_t>(bucket_idx)];
        push_triangle(bucket, collision_faces, p0, p1, p2, uv0, uv1, uv2);
        push_triangle(bucket, collision_faces, p2, p1, p3, uv2, uv1, uv3);
        emitted_tris += 2;
    }

    return emitted_tris;
}

} // namespace syndwars

#endif // SYNDWARS_MESH_UTILS_H
