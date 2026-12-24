#pragma once
#include "hinges.hpp"
#include <godot_cpp/classes/ref_counted.hpp>
#include <godot_cpp/classes/physics_direct_space_state3d.hpp>
#include <godot_cpp/classes/physics_shape_query_parameters3d.hpp>
#include <godot_cpp/classes/sphere_shape3d.hpp>
#include <godot_cpp/variant/packed_int32_array.hpp>
#include <godot_cpp/variant/packed_float32_array.hpp>
#include <godot_cpp/variant/packed_vector3_array.hpp>
#include <godot_cpp/variant/array.hpp>
#include <godot_cpp/variant/dictionary.hpp>
#include <godot_cpp/variant/packed_byte_array.hpp>
#include <godot_cpp/variant/packed_vector2_array.hpp>
#include <godot_cpp/variant/transform3d.hpp>
#include <vector>

namespace viscera {
using namespace godot;

// The scene queries Jolt once per tick. The lattice projects the exact
// returned planes, weighted skin samples and moving arm constraints after
// every material pass, including the final volume and velocity corrections.
class TissueLattice : public RefCounted {
    GDCLASS(TissueLattice,RefCounted)
    Ref<MotionQueries> motion;
    enum Zone { CORE, SOLE, FOLD, BACK, ZYGOMA, CHEEK };
    Ref<PhysicsShapeQueryParameters3D> ball;
    Ref<SphereShape3D> probe;
    struct Node { double weight,spring; int zone; Vector3 lambda; };
    struct Link { int a,b; double rest; float lambda; };
    struct Tet { int a,b,c,d; double rest,scale; float lambda; };
    struct RigPoint { int joint,parent; Vector3 rest; };
    std::vector<RigPoint> rig;
    int frame_count=0;
    struct Attachment { int node,frame; Vector3 offset; float influence; };
    struct Shoulder {
        Attachment links[4];
        int count=0;
        double denominator=0;
    };
    struct Constraint { int index; Vector3 normal; double lower; };
    struct Barrier {
        Vector3 normal[2];
        Vector2 share;
        double lower[2],radius,lateral;
    };
    struct Step {
        Vector3 *x=nullptr;
        uint8_t *flags=nullptr,*reacting=nullptr;
        float *lambda=nullptr;
        int arms=0,forearms=0;
        double peak=0,total=0,low=0,high=0;
        Vector3 pressure;
    };
    std::vector<Barrier> walls;
    std::vector<int> soles,touching;
    std::vector<Constraint> shoulders_hit,compressed,squeezed;
    std::vector<Shoulder> shoulders;
    std::vector<int> frame_ids;
    std::vector<Transform3D> frame_cache;
    std::vector<Node> nodes;
    std::vector<Link> links;
    std::vector<Tet> cells;
    double fascia=1,malar=1,slack=.091,tension=.736,shear=0,bulk=0;
    void material_pass(Vector3 *x,const Vector3 *old,const Vector3 *now,double h,double alpha,
                       int order,bool reset);
    void constrain(Step &s,const Vector3 *old,const Vector3 *now,double h,double alpha,double compliance) const;
    void finish_volumes(Step &s,double max_move) const;
protected:
    static void _bind_methods();
public:
    void bind_motion(const Ref<MotionQueries> &value) { if (value.is_valid()) motion=value; }
    bool prepare(const PackedFloat32Array &weights,const PackedFloat32Array &springs,
                 const PackedInt32Array &zones,const PackedInt32Array &edges,
                 const PackedFloat32Array &lengths,const PackedInt32Array &tets,
                 const PackedFloat32Array &volumes,const PackedFloat32Array &gradients);
    bool bind_pose(const PackedInt32Array &joints,const PackedInt32Array &parents,const PackedVector3Array &rest);
    PackedVector3Array anchors(const Array &frames,double breath,double expansion) const;
    Dictionary publish(Array frames,Transform3D inverse,const PackedVector3Array &points,
                       const PackedVector3Array &anchor,const PackedByteArray &flags) const;
    bool bind_shoulder(const PackedInt32Array &indices,const PackedInt32Array &frames,
                       const PackedVector3Array &offsets,const PackedFloat32Array &weights,double denominator);
    bool bind_queries(const Ref<PhysicsShapeQueryParameters3D> &query,const Ref<SphereShape3D> &sphere,
                      const PackedFloat32Array &radius,const PackedFloat32Array &lateral);
    Dictionary contacts(PhysicsDirectSpaceState3D *space,const PackedVector3Array &points,
                        const PackedVector3Array &anchor,int obstacles,int prop_layer,double margin);
    Array shoulder_contacts(PhysicsDirectSpaceState3D *space,const Array &frames,const PackedVector3Array &points,
                            const PackedVector3Array &velocity,double dt,double margin,double clearance);
    Dictionary forearm(const PackedVector3Array &points,const PackedVector3Array &anchor,
                       Basis root,double side,const PackedVector3Array &joints,Vector3 palm,
                       const PackedVector3Array &thumb,bool snatch,double dt,double pressure,
                       PackedFloat32Array dent,PackedFloat32Array planes,PackedVector3Array axes) const;
    bool arms(const PackedInt32Array &pressed,const PackedVector3Array &axes,
              const PackedFloat32Array &planes,const PackedInt32Array &narrow,
              const PackedFloat32Array &joint_planes,Vector3 inward);
    Dictionary integrate(PackedVector3Array position,PackedVector3Array velocity,
                         const PackedVector3Array &previous,const PackedVector3Array &anchor,
                         double dt,int substeps,int passes,int direction,
                         double damping,double body_damping,double drag,double compliance,double max_speed,
                         const Ref<ArmKinematics> &volumes);
    Dictionary measure(PackedVector3Array position) const;
    void material(double body,double face,double cheek_slack,double fold_tension,
                  double shear_compliance,double bulk_compliance);
    PackedVector3Array project(PackedVector3Array position,const PackedVector3Array &previous,
                               const PackedVector3Array &anchor,double h,double alpha,
                               int order,bool reset);
};
}
