#pragma once
#include "reach.hpp"
#include <godot_cpp/classes/array_mesh.hpp>
#include <godot_cpp/classes/material.hpp>
#include <godot_cpp/classes/ref_counted.hpp>
#include <godot_cpp/variant/packed_float32_array.hpp>
#include <godot_cpp/variant/packed_int32_array.hpp>
#include <godot_cpp/variant/packed_vector2_array.hpp>
#include <godot_cpp/variant/packed_vector3_array.hpp>
#include <godot_cpp/classes/physics_direct_space_state3d.hpp>
#include <godot_cpp/classes/physics_ray_query_parameters3d.hpp>
#include <godot_cpp/variant/callable.hpp>
#include <vector>

namespace viscera {
using namespace godot;

class SalivaDrop : public RefCounted {
    GDCLASS(SalivaDrop,RefCounted)
    friend class SalivaFilaments;
    Vector3 p,velocity;
    double radius=0.,age=0.;
    bool atomised=false;
protected:
    static void _bind_methods();
public:
    void launch(Vector3 point,Vector3 speed,double size,bool spray);
    Vector3 get_p() const { return p; }
    Vector3 get_velocity() const { return velocity; }
    double get_age() const { return age; }
    double get_radius() const { return radius; }
    bool is_atomised() const { return atomised; }
};

// One batch per mouth. Anchors, breaks and droplet emission stay on the
// gameplay clock. Integrate and draw each batch in its original order.
class SalivaFilaments : public RefCounted {
    GDCLASS(SalivaFilaments,RefCounted)
    Ref<MotionQueries> motion;
    std::vector<Vector3> points,normals;
    std::vector<int32_t> indices;
    std::vector<float> instances;
    void tube(const PackedVector3Array &line,int first,int last,const PackedVector2Array &profile,
              double thickness,double neck,double age);
protected:
    static void _bind_methods();
public:
    void bind_motion(const Ref<MotionQueries> &value) { if (value.is_valid()) motion=value; }
    void advance(Array drops,PhysicsDirectSpaceState3D *space,const Ref<PhysicsRayQueryParameters3D> &ray,
                 double dt,const Callable &landed);
    void spray(const Array &drops,double lag,double thickness);
    Array solve(PackedVector3Array points,PackedVector3Array old,Vector3 start,Vector3 end,
                bool paired,double segment,int passes,Vector3 wind,double drainage,
                double viscosity,double dt,double bend,double tension) const;
    PackedVector3Array strand(const PackedVector3Array &previous,PackedVector3Array line,double alpha,
                              int split,const PackedVector2Array &profile,double thickness,double neck,double age);
    void bead(Vector3 point,Vector3 velocity,double radius,double stretch,bool airborne);
    PackedFloat32Array bead_buffer();
    void publish(const Ref<ArrayMesh> &mesh,const Ref<Material> &material);
};
}
