#pragma once
#include "reach.hpp"
#include <godot_cpp/classes/capsule_shape3d.hpp>
#include <godot_cpp/variant/packed_float32_array.hpp>

namespace viscera {
// Solve one entire thick arm in order. Script owns the changing wrist target,
// grip and reflexes. All old joint positions are read before any new writes.
class ArmKinematics : public RefCounted {
    GDCLASS(ArmKinematics, RefCounted)
    Ref<MotionQueries> zone;
    Ref<SphereShape3D> ball;
    Ref<CapsuleShape3D> link;
    Ref<PhysicsShapeQueryParameters3D> ball_query,link_query;
    struct ShapePose { uint64_t id; Transform3D frame; };
    std::vector<ShapePose> volumes;
    Transform3D root;
    double dt=.0,compression=.0,flex=0.,lag=0.;
    int iterations=0,projections=0;
    float penetration=0.f;
    Vector3 push(PhysicsDirectSpaceState3D *space,Vector3 position,double radius);
    Vector3 hinge(PhysicsDirectSpaceState3D *space,Vector3 start,Vector3 end,double r,double s,
                  Vector3 pole,double thickness,Vector3 previous);
    void double_hinge(PhysicsDirectSpaceState3D *space,Vector3 *q,const double *length,
                      const float *radius,double reach,Vector3 pole,Vector3 side,Vector3 previous,Vector3 hint);
    void clear_elbow(PhysicsDirectSpaceState3D *space,Vector3 *q,const double *length,
                     const float *radius,Vector3 hint);
    void load_bearing(PhysicsDirectSpaceState3D *space,Vector3 *q,const double *length,double hand,
                      Vector3 pole,Vector3 previous,Vector3 cuff,bool snatch,double advance);
protected:
    static void _bind_methods();
public:
    ArmKinematics();
    void begin(const Ref<MotionQueries> &motion,Transform3D frame,double step,double squeeze,
               double max_bend,double hinge_lag,int collision_iterations);
    PackedVector3Array solve(PhysicsDirectSpaceState3D *space,int kind,double side,PackedVector3Array points,
                     const PackedFloat32Array &lengths,const PackedFloat32Array &radii,double reach,
                     Vector3 pole,Vector3 previous,Vector3 hint,Vector3 cuff,bool snatch,double advance);
    int align(const Array &capsules,int first,const PackedVector3Array &points,double retained,Vector3 palm,bool stage);
    bool staged() const { return !volumes.empty(); }
    void publish();
    Vector2 projection_status() const { return Vector2(projections,penetration); }
};
}
