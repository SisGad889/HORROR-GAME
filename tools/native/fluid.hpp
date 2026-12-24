#pragma once
#include "timing.hpp"
#include "drum.hpp"

#include "film.hpp"
#include "stream.hpp"
#include "coating.hpp"
#include <godot_cpp/classes/ref_counted.hpp>
#include <godot_cpp/variant/packed_float32_array.hpp>
#include <godot_cpp/variant/packed_vector3_array.hpp>
#include <godot_cpp/variant/vector3i.hpp>
#include <godot_cpp/variant/packed_vector4_array.hpp>
#include <random>
#include <thread>
#include <mutex>
#include <condition_variable>

namespace viscera {
using namespace godot;

// Position-based particles with a short-range pressure and viscosity solve.
// Collision proxies are read from the same shapes used by Jolt in Godot.
// Quantities are in metres, seconds and millilitres.
class BloodField : public RefCounted {
    Timing<8> timer;
    GDCLASS(BloodField, RefCounted)
    static constexpr int HASH_SIZE = 16384;
    static constexpr float KERNEL = .051f;
    static constexpr int FINE = 1<<20;
    struct Particle {
        Vector3 p, old, v, predicted, correction, shear;
        float life=0, ml=0, radius=0, tint=0;
        int split=0;
        int next=-1;
        int strand=0;
        bool core=false;
        int serial=0;
        bool free_drop() const { return strand==0 || strand>=FINE; }
        // Bitwise union gives the sheet priority over isolated drops.
        int phase() const { return core ? -1 : int(free_drop()); }
    };
    struct Collider {
        Vector3 origin, half, bounds, velocity;
        Vector3 angular, previous, sweep_origin, sweep_bounds, from, to;
        Basis previous_rotation, start_inverse, end_inverse;
        std::unique_ptr<Coating> coat;
        std::vector<Coating::Release> runoff;
        Ref<DrumShell> shell;
        Basis rotation, inverse;
        bool cylinder=false;
        bool active=true;
        bool moving=false;
    };
    struct Hit {
        float t=1.f;
        int surface=-1;
        Vector3 point, normal, local, axis;
    };
    std::vector<Hit> contacts;
    std::vector<Collider> solids;
    std::vector<int> nearby, dynamic;
    struct CollisionGrid {
        static constexpr float CELLS_PER_METRE=1.5f;
        std::vector<std::vector<int>> bins;
        Vector3 lower;
        Vector3i size;
        bool active=false;
        int index(int x,int y,int z) const {return x+size.x*(y+size.y*z);}
        Vector3i cell(Vector3 p) const;
    } sweep_grid;
    void bin_colliders(const Vector3 &lower,const Vector3 &upper,float pad);
    struct Deposit {
        int surface;
        Vector3 point,axis,relative;
        float ml;
    };
    std::vector<Deposit> deposits;
    std::vector<int> coated;
    float coat_clock=0;
    int drips=0, in_motion=0;
    std::vector<Particle> drops, fragments;
    std::vector<int> buckets;
#if defined(__SSE2__) && !defined(REAL_T_IS_DOUBLE)
    struct alignas(16) Sample4 {
        float x[4],y[4],z[4],radius[4];
        float vx[4],vy[4],vz[4],volume[4];
        int32_t index[4],phase[4];
    };
    struct alignas(16) Delta {float compression[4],shear[4];};
    struct Bucket {int begin,end;};
    std::vector<Bucket> ranges;
    std::vector<Sample4> packed;
    std::vector<Delta> change;
    void packed_pairs(float dt,std::vector<Particle> &samples,int &tests,int &couplings);
#endif
    std::mt19937 rng{71121};
    PackedVector3Array impacts,prints;
    bool record_prints=false;
    Film film;
    FilmView view;
    struct FilmTask {
        std::thread worker;
        std::condition_variable changed;
        std::mutex mutex;
        float dt=0.f;
        int steps=0;
        bool busy=false, stop=false, computing=false, prepared=false;
    } spreading;
    // The main thread can feed the next tick's jets during a collision pass.
    // They must reach the RNG after any splashes produced by this pass.
    struct Jet {
        Vector3 from,to,v;
        float ml,spread;
        int strand;
        bool core;
    };
    bool pending=false;
    std::vector<Jet> queued;
    void run_step(float dt,int substeps,float alpha,bool overlap);
    void simulate(float dt,int substeps,bool prepared);
    void queue_film(float dt,int steps=0,bool prepared=false);
    void join_film();
    StreamMesh skin;
    struct SurfaceTask {
        int64_t id=-1;
        float alpha=-1.f;
        const Vector4 *rings=nullptr,*previous=nullptr;
        int n=0,last=0;
        Timing<8> timer;
        std::vector<float> instances;
        bool meshed=false,packed=false;
        int count=0;
    } surface;
    PackedFloat32Array presented;
    Vector2i draw_counts;
    int pack_drops(float *out,float alpha,bool meshed) const;
    void queue_surface(float alpha);
    void extract(float alpha);
    void join_surface();
    PackedVector4Array throat, previous_throat;
    int breadth=1;
    bool throat_changed=false;
    double injected=0, deposited=0, lost=0, deferred=0, adhered=0;
    int merges=0;
    float viscosity=.22f, cohesion=.54f;
    int max_count=3200;
    int next_id=1;
    int hits=0, secondaries=0, peak=0, links=0, checks=0;
    float uniform(float a,float b);
    static int hash(int x,int y,int z);
    Particle particle(Vector3 point,Vector3 velocity,float ml,int split,int strand);
    struct Prediction {
        std::vector<Particle> samples;
        int64_t id=-1;
        float dt=0;
        int tests=0,couplings=0;
        bool valid=false;
        Timing<8> timer;
    } forecast;
    void predict(float dt,std::vector<Particle> &samples);
    void pairs(float dt,std::vector<Particle> &samples,int &tests,int &couplings);
    void join_prediction();
    Hit sweep(const Vector3 &start,const Vector3 &end,float radius) const;
    void splash(Particle &p,const Hit &hit);
    void substep(float dt,float a,float b,bool prepared);
    void advance_coatings(float dt);
    static void pack(float *data,const Vector3 &position,const Vector3 &dir,float radius,float half_length,float tint,float slender);
protected:
    static void _bind_methods();
public:
    PackedFloat32Array budget() {finish_step();return timer.read();}
    BloodField();
    ~BloodField() override;
    void flush_jobs();
    void clear();
    void configure(int max_particles,float stickiness,float drag,int seed);
    int add_shape(Transform3D transform,Vector3 size,bool cylinder);
    void enable_shape(int index,bool active);
    void attach_shell(int index,const Ref<DrumShell> &shell);
    void move_shape(int index,Transform3D transform,Vector3 velocity);
    void move_rigid(int index,Transform3D transform,Vector3 velocity,Vector3 angular);
    void emit_stream(Vector3 from,Vector3 to,Vector3 velocity,float ml,float spread,int strand,bool core=false);
    void set_throat(const PackedVector4Array &sections,int columns);
    void prepare_step(float dt,int substeps);
    void step(float dt,int substeps,float alpha=-1.f) {run_step(dt,substeps,alpha,false);}
    void start_step(float dt,int substeps) {run_step(dt,substeps,-1.f,true);}
    void finish_step();
    void prepare_surface(float alpha);
    PackedFloat32Array draw_buffer(float alpha,bool meshed=false);
    PackedFloat32Array visible_buffer(float alpha,bool meshed);
    Vector2i instance_counts() const { return draw_counts; }
    Array draw_stream(float alpha);
    PackedVector3Array take_impacts();
    void record_contact(bool active) { finish_step(); record_prints=active; if(!active) prints.clear(); }
    PackedVector3Array take_prints();
    int page_limit() const { return Film::limit(); }
    int page_size() const { return Film::resolution(); }
    void set_scatter(bool on) { flush_jobs(); film.enable_scatter(on); }
    PackedByteArray stream_pages(godot::RID patches) { join_film(); return film.dispatch(view,patches); }
    int present_film(godot::RID layers,godot::RID patches);
    void bind_coating(int index,godot::RID texture);
    Array take_film();
    void set_view(const Array &planes,Vector3 inside);
    Array take_coatings();
    Dictionary metrics(bool measure_storage);
};
} // namespace viscera
