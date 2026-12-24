#pragma once

#include <godot_cpp/classes/physics_collide_shape_result3d.hpp>
#include <godot_cpp/classes/physics_direct_space_state3d.hpp>
#include <godot_cpp/classes/physics_intersect_ray_result3d.hpp>
#include <godot_cpp/classes/physics_intersect_shape_result3d.hpp>
#include <godot_cpp/classes/physics_ray_query_parameters3d.hpp>
#include <godot_cpp/classes/physics_shape_query_parameters3d.hpp>
#include <godot_cpp/classes/sphere_shape3d.hpp>
#include <godot_cpp/classes/ref_counted.hpp>
#include <godot_cpp/classes/skeleton3d.hpp>
#include <godot_cpp/variant/packed_int32_array.hpp>
#include <godot_cpp/variant/packed_vector3_array.hpp>
#include <array>
#include <vector>

namespace viscera {
using namespace godot;

// The broad phase is valid only between the final movement of the root
// and transfer of impulses to props. Occupied cells always use exact Jolt
// queries. A missed cell can only certify empty space, never a contact.
class MotionQueries : public RefCounted {
    GDCLASS(MotionQueries,RefCounted)
    static constexpr int WIDTH=32, LIMIT=256;
    static constexpr float HALF=WIDTH*.5f, SCALE=5.f, RANGE=3.12f;
    static constexpr uint32_t LAYERS=1|2|4|64|128;
    Ref<SphereShape3D> scan_ball;
    Ref<PhysicsShapeQueryParameters3D> scan;
    Ref<PhysicsIntersectShapeResult3D> shapes;
    Ref<PhysicsCollideShapeResult3D> contacts,links;
    Ref<PhysicsIntersectRayResult3D> intersection;
    PhysicsDirectSpaceState3D *snapshot=nullptr;
    Vector3 center;
    uint32_t covered=0;
    // For each cell along one axis remember the objects whose lower
    // endpoints are at or before it and upper endpoints at or after it.
    // Intersect these six bitsets for a probe's conservative world box.
    static constexpr int WORDS=LIMIT/64;
    static constexpr float PAD=.016f;
    struct Edges {
        uint64_t lower[3][WIDTH],upper[3][WIDTH];
        uint64_t layers[8];
    };
    struct Bounds {
        Vector3 lo,hi,origin,half;
        Basis inverse;
    };
    int words=0;
    std::array<Edges,WORDS> edges;
    std::array<Bounds,LIMIT> bounds;
    struct Counts {
        int rays=0,spheres=0,capsules=0,ray_misses=0,sphere_misses=0,link_misses=0,nearby=0,scans=0;
    } count;
    void include(int id,const Transform3D &frame,Vector3 half,uint32_t layers);
    bool clear(Vector3 lo,Vector3 hi,uint32_t mask,float radius=0.f) const;
    bool free_ray(PhysicsDirectSpaceState3D *space,Vector3 a,Vector3 b,uint32_t mask) const;
    bool free_ball(PhysicsDirectSpaceState3D *space,Vector3 p,float radius,uint32_t mask) const;
    static Vector3 deepest(const Ref<PhysicsCollideShapeResult3D> &hit);
protected:
    static void _bind_methods();
public:
    MotionQueries();
    void capture(PhysicsDirectSpaceState3D *space,Vector3 at);
    void close() {snapshot=nullptr;covered=0;}
    PackedInt32Array statistics() const;
    // Results belong to this solver until its next query of the same kind.
    const PhysicsIntersectRayResult3D *ray(PhysicsDirectSpaceState3D *space,
              const Ref<PhysicsRayQueryParameters3D> &query,Vector3 from,Vector3 to);
    const PhysicsCollideShapeResult3D *sphere(PhysicsDirectSpaceState3D *space,
              const Ref<PhysicsShapeQueryParameters3D> &query,const Ref<SphereShape3D> &ball,
              Vector3 p,double radius);
    Vector3 push(PhysicsDirectSpaceState3D *space,const Ref<PhysicsShapeQueryParameters3D> &query,
                 const Ref<SphereShape3D> &ball,Vector3 p,double radius);
    Vector3 capsule(PhysicsDirectSpaceState3D *space,const Ref<PhysicsShapeQueryParameters3D> &query,
                    Vector3 a,Vector3 b,double radius);
    Dictionary trace(PhysicsDirectSpaceState3D *space,const Ref<PhysicsRayQueryParameters3D> &query,
                     Vector3 from,Vector3 to);
};

class RigTransforms : public RefCounted {
    GDCLASS(RigTransforms,RefCounted)
    std::vector<Transform3D> world,previous;
    bool valid=false;
protected:
    static void _bind_methods();
public:
    int submit(Skeleton3D *skeleton,Transform3D root,const Array &frames,const PackedVector3Array &rest,
               const PackedInt32Array &parents);
    void reset() {valid=false;}
};
}
