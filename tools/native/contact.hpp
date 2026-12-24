#pragma once
#include "timing.hpp"
#include "film.hpp"
#include "drum.hpp"
#include <array>
#include <atomic>
#include <godot_cpp/classes/ref_counted.hpp>
#include <godot_cpp/variant/packed_vector3_array.hpp>
#include <godot_cpp/variant/packed_byte_array.hpp>
#include <godot_cpp/variant/packed_int32_array.hpp>
#include <godot_cpp/variant/packed_float32_array.hpp>
#if defined(__SSE2__) && !defined(REAL_T_IS_DOUBLE)
#include <xmmintrin.h>
#endif

namespace viscera {
using namespace godot;

// A material-space sampling of the skinned mesh. Contacts use the displacement
// of these exact weighted points, including articulation about a stationary root.
class ContactSkin : public RefCounted {
    Timing<5> timer;
    GDCLASS(ContactSkin, RefCounted)
    struct Sample {
        Vector3 p;
        int source;
        int bone[4];
        float w[4];
    };
    struct SurfacePoint {
        Vector3 p, prior;
    };
    struct Nearby {
        Vector3 q;
        uint32_t id;
    };
    struct Solid {
        Basis basis;
        Vector3 half, shift;
        unsigned int start, end;
        bool round, low, fixed=false;
        Ref<DrumShell> shell;
    };
    std::vector<Solid> surfaces;
    std::vector<Nearby> nearby;
    std::vector<float> compliance_norm;
    std::vector<Vector3> correction;
    std::vector<float> yield;
    std::vector<Sample> sample;
    std::vector<SurfacePoint> world;
    // Consecutive GLB samples are spatially coherent. Refit the leaf
    // bounds once per pose and keep the original contact summation order.
    static constexpr unsigned BLOCK=48;
    struct Group {
        Vector3 lo,hi;
        int first,end;
    };
    std::vector<Group> groups,branches;
    void refit_branches();
    struct Barrier {
        Transform3D frame, inverse;
        Vector3 half;
    };
    std::vector<Barrier> walls;
    std::vector<size_t> visible_walls;
    std::vector<std::vector<Nearby>> wall_patches;
    Vector3 wall_center;
    bool prefetched=false;
    void collect_wall(const Transform3D &frame,Vector3 half,std::vector<Nearby> &points) const;
    void prepare_walls(Vector3 center);
    void skin_groups(size_t begin,size_t end,float dt,bool reset);
    int source_count=0;
    void rebuild_groups();
#if defined(__SSE2__) && !defined(REAL_T_IS_DOUBLE)
    struct alignas(16) WideVector { float v[4]; };
    std::vector<WideVector> wide_correction;
    struct alignas(16) Quad { float x[4],y[4],z[4]; };
    std::vector<Quad> coords;
    void refit_quads(int begin,int end);
#endif
    template<typename Visit>
    inline void candidates(Vector3 center,Vector3 padding,const Basis &inv,Vector3 box,Visit visitor) const {
        Vector3 lo=center-padding,hi=center+padding;
#if defined(__SSE2__) && !defined(REAL_T_IS_DOUBLE)
        // Reject four samples against an expanded local box. The scalar
        // narrow phase still evaluates the original inequalities in order.
        const auto cx=_mm_set1_ps(center.x),cy=_mm_set1_ps(center.y),cz=_mm_set1_ps(center.z);
        const auto sign=_mm_set1_ps(-0.f);
        const auto bx=_mm_set1_ps(box.x+.0001f),by=_mm_set1_ps(box.y+.0001f),bz=_mm_set1_ps(box.z+.0001f);
#endif
        const auto misses=[lo,hi](const Group &g) {
            return g.hi.y<lo.y || g.lo.y>hi.y || g.hi.z<lo.z || g.lo.z>hi.z ||
                g.hi.x<lo.x || g.lo.x>hi.x;
        };
        for (const Group &b:branches) {
            if (misses(b)) continue;
            for (int k=b.first;k<b.end;++k) {
                const Group &g=groups[k];
                if (misses(g)) continue;
                int j=g.first;
#if defined(__SSE2__) && !defined(REAL_T_IS_DOUBLE)
                for (;j+4<=g.end;j+=4) {
                    const Quad &q=coords[j/4];
                    auto x=_mm_sub_ps(_mm_load_ps(q.x),cx);
                    auto y=_mm_sub_ps(_mm_load_ps(q.y),cy);
                    auto z=_mm_sub_ps(_mm_load_ps(q.z),cz);
                    auto outside=[&](Vector3 axis,__m128 edge){
                        auto dot=_mm_add_ps(_mm_mul_ps(_mm_set1_ps(axis.x),x),_mm_mul_ps(_mm_set1_ps(axis.y),y));
                        dot=_mm_add_ps(dot,_mm_mul_ps(_mm_set1_ps(axis.z),z));
                        return _mm_cmpgt_ps(_mm_andnot_ps(sign,dot),edge);
                    };
                    auto reject=_mm_or_ps(outside(inv.rows[0],bx),outside(inv.rows[1],by));
                    reject=_mm_or_ps(reject,outside(inv.rows[2],bz));
                    int mask=_mm_movemask_ps(reject);
                    if (mask==15) continue;
                    // Consume the passing lanes in the original sample order.
                    for (unsigned lanes=unsigned(mask)^15;lanes;lanes&=lanes-1) {
                        static constexpr int first[]={0,0,1,0,2,0,1,0,3,0,1,0,2,0,1,0};
                        visitor(world[j+first[lanes]]);
                    }
                }
#endif
                for (;j<g.end;++j) visitor(world[j]);
            }
        }
    }
    std::vector<Transform3D> transforms;
#if defined(__SSE2__) && !defined(REAL_T_IS_DOUBLE)
    struct alignas(16) Matrix { float col[4][4]; };
    std::vector<Matrix> columns;
#endif
    std::vector<Nearby> patch;
    struct Inputs {
        Transform3D frame;
        Vector3 half,forward,lateral,velocity,angular;
        float gap;
        bool drum, need_exit;
        Ref<DrumShell> shell;
    };
    struct Output {
        std::vector<Nearby> patch;
        // Four measurements followed by up to eleven separation directions.
        std::array<Vector3,15> points;
        int n=0;
        bool touching=false;
        void push_back(Vector3 p) { points[n++]=p; }
    };
    struct Request {
        Inputs input;
        Output output;
    };
    std::vector<Request> requests;
    Output immediate;
    size_t queued=0,consumed=0,ready=0;
    int64_t skin_job=-1,probe_job=-1;
    size_t span=0;
    bool reset_frame=false;
    // One producer gathers requests while the other producers skin disjoint
    // ranges of samples. The last producer launches the independent queries.
    std::atomic<int> producers{0};
    bool submitted=false;
    void finish_skin();
    void release_producer();
    void schedule_probes();
    void append_patch(const Transform3D &frame,Vector3 half,bool drum,const Ref<DrumShell> &shell,Output &result);
    void evaluate(const Inputs &input,Output &result) const;
    bool initial=true;
    int count=0;
    float interval=0;
    // Intersection with the expanded proxy along one possible separation
    // direction. The final movement must clear all material points.
    float separate(const std::vector<Nearby> &patch,const Vector3 &direction,const Vector3 &half,bool drum,float limit) const;
protected:
    static void _bind_methods();
public:
    PackedFloat32Array budget() {return timer.read();}
    int bind_surface(const PackedVector3Array &points,const PackedInt32Array &joints,
                     const PackedFloat32Array &weights,const PackedInt32Array &index,float cell);
    int retain_surface(const PackedByteArray &live);
    void compliance(const PackedFloat32Array &weights);
    void displaced(Vector3 motion);
    float conflict(Vector3 displacement) const;
    PackedFloat32Array conflicts(const PackedVector3Array &motions) const;
    void configure_barriers(const Array &frames,const PackedVector3Array &sizes);
    void barriers(Vector3 center);
    void barrier(Transform3D frame,Vector3 half);
    PackedVector3Array project(const PackedInt32Array &parents, float dt);
    ~ContactSkin() override;
    void start_update(const Array &bones,float dt,bool reset);
    void queue_probe(Transform3D frame,Vector3 half,bool drum,Vector3 forward,Vector3 lateral,Vector3 velocity,Vector3 angular,float gap,const Ref<DrumShell> &shell,bool need_exit);
    void dispatch(Vector3 center);
    int next_probe(int limit);
    void finish();
    void update(const Array &bones,float dt,bool reset);
    PackedVector3Array probe(Transform3D frame,Vector3 half,bool drum,Vector3 forward,Vector3 lateral,Vector3 velocity,Vector3 angular,float gap,const Ref<DrumShell> &shell,bool need_exit=true);
};
}
