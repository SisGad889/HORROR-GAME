#pragma once
#include "film.hpp"
#include <godot_cpp/classes/ref_counted.hpp>
#include <godot_cpp/classes/ref.hpp>
#include <godot_cpp/variant/packed_vector3_array.hpp>
#include <godot_cpp/variant/packed_vector4_array.hpp>
#include <godot_cpp/variant/packed_float32_array.hpp>

namespace viscera {
using namespace godot;

// Permanent yielding of a thin rolled shell. Each buckle is stored in
// material coordinates, so a second impact can deepen an earlier crease.
class DrumShell : public RefCounted {
    GDCLASS(DrumShell, RefCounted)
    static constexpr int LIMIT=10;
    static constexpr float R=.2905f,H=.4405f;
    struct Fold {
        Vector3 p,n,across;
        float depth=0,width=0,length=0;
        bool lid=false;
    };
    std::array<Fold,LIMIT> folds;
    PackedVector3Array hull;
    int count=0;
    float damage=0;
    float compression=0;
    Vector3 axis=Vector3(0,1,0);
    float profile(float u, Vector3 transverse) const;
    Vector3 lean(float u) const;
    Vector3 fold(Vector3 q) const;
    float inset(const Vector3 &p,bool lid) const;
    void recalculate();
protected:
    static void _bind_methods();
public:
    float crush(Vector3 at,Vector3 normal,float joules);
    bool press(Vector3 direction, float fraction);
    float reduction() const { return compression; }
    Vector3 chart_position(Vector3 p) const;
    Vector3 bounds() const;
    Vector3 load_axis() const { return axis; }
    Vector3 material(Vector3 q) const;
    Vector3 support(Vector3 dir) const;
    Array reshape(const PackedVector3Array &points,const PackedVector3Array &normals,
                  const PackedFloat32Array &tangents) const;
    PackedVector3Array envelope() const { return hull; }
    PackedVector4Array description() const;
    float distance(Vector3 p) const;
    // Exact where distance <= limit, conservative rejection elsewhere.
    float distance_within(Vector3 p,float limit) const;
    Vector3 gradient(Vector3 p) const;
    bool yielded() const {return count!=0 || compression>0;}
    float depth() const {return damage;}
};
}
