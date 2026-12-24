#pragma once
#include <godot_cpp/classes/ref_counted.hpp>
#include <godot_cpp/classes/mesh_instance3d.hpp>
#include <godot_cpp/variant/packed_int32_array.hpp>
#include <godot_cpp/variant/packed_vector4_array.hpp>
#include <vector>

namespace viscera {
using namespace godot;

// Light-space wall silhouettes, baked from exactly the same solid
// rectangles as static shadow batches. Only fully covered boxes qualify.
class LampReach : public RefCounted {
    GDCLASS(LampReach,RefCounted)
    struct Edge { Vector3 n; float distance; };
    struct Blocker {
        Edge edge[5];
        bool covers(Vector3 center,Vector3 half) const;
    };
    struct Lamp {
        Vector3 position;
        float range2;
        int channel;
        std::vector<Blocker> walls;
    };
    struct Joint {
        int id;
        Vector3 center,half;
    };
    struct Section {
        std::vector<Joint> joints;
        AABB previous;
        bool has_previous=false;
    };
    struct MovingMesh {
        uint64_t id;
        AABB previous;
        uint32_t mask=0;
    };
    std::vector<MovingMesh> moving_meshes;
    std::vector<Lamp> sources;
    std::vector<Section> sections;
    std::vector<Transform3D> frames;
    PackedInt32Array skin_masks;
    int mobile=0,all=0;
protected:
    static void _bind_methods();
public:
    bool setup(const PackedVector4Array &data,int moving);
    int layers(AABB bounds) const;
    void watch(MeshInstance3D *surface);
    void forget(MeshInstance3D *surface);
    void update_moving();
    void bind_section(int index,const Array &data,const PackedInt32Array &binding);
    PackedInt32Array pose(const Array &current);
};
} // namespace viscera
