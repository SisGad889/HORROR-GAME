#pragma once
#include "reach.hpp"
#include <godot_cpp/classes/ref_counted.hpp>
#include <godot_cpp/classes/physics_direct_space_state3d.hpp>
#include <godot_cpp/classes/physics_ray_query_parameters3d.hpp>
#include <godot_cpp/classes/physics_shape_query_parameters3d.hpp>
#include <godot_cpp/classes/sphere_shape3d.hpp>
#include <godot_cpp/variant/packed_float32_array.hpp>
#include <godot_cpp/variant/packed_int32_array.hpp>
#include <godot_cpp/variant/packed_vector3_array.hpp>

namespace viscera {
using namespace godot;

// FABRIK and angular limits for one digit. Finite edges still require the
// live scene query at each iteration, in the same order as the other claws.
class DigitChains : public RefCounted {
    GDCLASS(DigitChains,RefCounted)
    Ref<MotionQueries> motion;
    Ref<PhysicsRayQueryParameters3D> ray;
    Ref<PhysicsShapeQueryParameters3D> ball;
    Ref<SphereShape3D> sphere;
    enum Kind { HAUL, PAD, HOOK };
    struct Wrist {
        Transform3D hand;
        Vector3 palm;
        int kind=0,id=0,passes=0;
        bool snatch=false;
        double arch=0,spread=0,clench=0,curl=0;
        double clock=0,tremor=0,tendon=0,turn=0;
        double release=0,reach=0,bend=0,travel=0,twist=0,step=0;
    } wrist;
    void swing(PackedVector3Array &chain,const PackedVector3Array &last,PackedVector3Array &relaxed,
               const PackedVector3Array &departure,const PackedVector3Array &arrival,const PackedFloat32Array &lengths,
               Basis prior,double step,double travel,double tip,double shaft,PhysicsDirectSpaceState3D *space) const;
protected:
    static void _bind_methods();
public:
    void bind_motion(const Ref<MotionQueries> &value) { if (value.is_valid()) motion=value; }
    void bind_queries(const Ref<PhysicsRayQueryParameters3D> &sweep_ray,const Ref<PhysicsShapeQueryParameters3D> &query,
                      const Ref<SphereShape3D> &shape);
    Vector3 sweep(PhysicsDirectSpaceState3D *space,Vector3 start,Vector3 next,double margin,double length) const;
    static Basis unwind(Basis prior,Vector3 axis,Basis wanted,double step);
    static void arm_frames(Array frames,const PackedInt32Array &joints,const PackedVector3Array &rest,
                           const PackedVector3Array &points,int roll,Vector3 roll_rest,
                           Basis root,Basis palm,double limit,double dt,bool seeded);
    void pose(Array frames,const PackedInt32Array &joints,const PackedVector3Array &bones,
              const PackedVector3Array &chain,Basis wrist,Basis terminal,double step) const;
    enum Support { FREE, PLANE, PIPE, EDGE };
    PackedVector3Array fit(Transform3D hand,Vector3 palm,Vector3 start,Vector3 goal,
                           const PackedVector3Array &neutral,const PackedFloat32Array &lengths,
                           Vector3 inward,double bend,Vector3 reflex,double clench,double lift,
                           int passes,double turn,int mode,Vector3 pivot,Vector3 axis,
                           double pipe_radius,double margin,PhysicsDirectSpaceState3D *space) const;
    PackedVector3Array free_fit(Transform3D hand,Vector3 palm,Vector3 base,Vector3 end,
                           const PackedVector3Array &neutral,const PackedFloat32Array &lengths,
                           double length,int kind,int digit,double arch,double spread,double clench,
                           double curl,double flex,double pulse,double tendon,bool snatch,int passes,double turn) const;
    PackedVector3Array settle(PhysicsDirectSpaceState3D *space,PackedVector3Array chain,const PackedFloat32Array &lengths,
                             double shaft,double tip,Vector3 normal,Vector3 point,bool deck,bool wall) const;
    Vector3 pad_edge(PhysicsDirectSpaceState3D *space,Vector3 prior,Vector3 end,Basis orientation,
                    const PackedVector3Array &hull,double length) const;
    static Basis terminal(Basis wrist,Vector3 neutral,Vector3 segment,bool pad,Vector3 face,Vector3 normal);
    void prepare_hand(Transform3D hand,Vector3 palm,int kind,int id,double arch,double spread,
                      double clench,double curl,bool snatch,double clock,double tremor,double tendon,
                      int passes,double turn,double release,double reach,double bend,double travel);
    Array move_finger(PhysicsDirectSpaceState3D *space,Array frames,int digit,double flex,
                      const PackedInt32Array &joints,const PackedVector3Array &neutral,const PackedFloat32Array &lengths,
                      Vector3 base,Vector3 tip,double length,double radius,double shaft,
                      const PackedVector3Array &hull,const PackedVector3Array &last,Basis prior,Basis terminal,
                      PackedVector3Array relaxed,PackedVector3Array departure,Basis away,
                      const PackedVector3Array &arrival,Basis toward,bool unseeded,bool continuing) const;
};
}
VARIANT_ENUM_CAST(viscera::DigitChains::Support)
