#pragma once
#include <godot_cpp/classes/mesh.hpp>
#include <godot_cpp/classes/ref_counted.hpp>
#include <godot_cpp/variant/packed_int32_array.hpp>
#include <godot_cpp/variant/packed_float32_array.hpp>
#include <godot_cpp/variant/packed_vector2_array.hpp>
#include <godot_cpp/variant/packed_vector3_array.hpp>
#include <godot_cpp/variant/packed_vector4_array.hpp>
#include <godot_cpp/variant/packed_color_array.hpp>
#include <godot_cpp/variant/packed_byte_array.hpp>
#include <godot_cpp/variant/dictionary.hpp>
#include <godot_cpp/variant/transform3d.hpp>
#include <godot_cpp/variant/aabb.hpp>
#include <godot_cpp/variant/plane.hpp>
#include <godot_cpp/variant/packed_string_array.hpp>
#include <array>
#include <atomic>
#include <vector>
#include <unordered_map>
#include <cstdint>
#include <cmath>

namespace viscera {
using namespace godot;

// Geometry in the original GLB's rest space. Bone numbers refer to the
// mesh's Skin bind order, which can differ from Skeleton3D's bone order.
class WoundMesh : public RefCounted {
    GDCLASS(WoundMesh,RefCounted)
    static constexpr int FLESH=0, EYE=1, LID=2, CAVITY=3;
    struct Vertex {
        Vector3 p,n,t;
        float sign=1;
        Vector2 uv,uv2;
        Color color=Color(1,1,1,1);
        int bone[4]={};
        float weight[4]={};
        int dominant() const;
    };
    struct Face {
        int v[3];
        int zone=0;
        int wound=-1;
    };
    static constexpr int BLOCK=64;
    struct Block {
        Vector3 lo,hi;
        AABB bounds;
    };
    struct Region {
        int end=0;
        int change=0;
        bool dirty=true,split=false;
        std::vector<std::pair<int,int>> points;
        std::vector<std::pair<int,float>> posterior;
    };
    struct Cell {
        int material=0;
        bool dirty=true, recount=true, regroup=true;
        // A tile's internal component labels survive until that tile is cut.
        // Only seam links and split points can connect separate tiles.
        std::vector<int> roots,members;
        // Exact contiguous face spans survive clipping and transfer. A
        // change to one span never invalidates its neighbours' graphs.
        std::vector<Region> regions;
        Region *remove(int i);
        void relocate();
        bool detached=false;
        Vector3 rest_min,rest_max;
        std::vector<std::pair<int,int>> links;
        std::vector<std::pair<uint64_t,int>> splits;
        std::vector<std::pair<int,float>> posterior;
        // Census is independent of whether the renderer collected this tile.
        std::array<int,256> count{},joint{};
        std::array<float,256> score{};
        std::vector<Face> faces;
        std::vector<Block> blocks;
        AABB bounds;
    };
    struct Hit {
        float distance=1.e6f;
        int cell=-1,face=-1;
        Vector3 bary,normal,point;
    };
    struct Pin {
        Vertex node;
        Basis axes;
        int zone=0;
    };
    struct Polygon {
        Vector3 bary[36];
        int count=0;
        void add(Vector3 b) {
            if (count && bary[count-1].distance_squared_to(b)<1.e-13f) return;
            if (count<36) bary[count++]=b;
        }
    };
    // Append-only table for per-stroke vertex lookups. Each caller has a
    // strict upper bound on distinct keys, and only needs the first index.
    struct VertexIndex {
        struct Entry {uint64_t key=0; int index=-1;};
        size_t mask;
        std::vector<Entry> slots;
        explicit VertexIndex(size_t count) {
            size_t n=8;
            while (n<count+count/2) n*=2;
            slots.resize(n);
            mask=n-1;
        }
        int &operator[](uint64_t key) {
            uint64_t hash=key*11400714819323198485ull;
            size_t id=(hash^(hash>>32))&mask;
            while (slots[id].index>=0 && slots[id].key!=key) id=(id+1)&mask;
            slots[id].key=key;
            return slots[id].index;
        }
    };
    struct Lip {
        int a,b;
        bool rear;
    };
    struct Operation {
        int id=-1,zone=0,tooth=0,eye=-1,blade=0,reopen=-1,overlaps=0;
        float rx=0,ry=0,depth=0,back=0,front=0,energy=1.f;
        bool through=false;
        Vector3 origin,path,x,y;
        Pin entry,exit;
        std::vector<Plane> planes;
        std::vector<Lip> lips;
        std::vector<Face> chips,harvest;
        Vector3 contour(Vector3 p) const;
        int removed=0,split=0,lost=0;
        std::vector<Face> floor;
        Vector3 local(Vector3 p) const;
        Vector3 global(Vector3 p) const;
    };
    // Contours refer only to the original exterior and its cut edges. A
    // shot never uses the generated mucosa as a new layer of intact skin.
    struct Contour {
        std::vector<Lip> edges;
        std::vector<Face> floor;
        int id=-1, prior=0;
        float rx=0,ry=0,depth=0;
        Pin front,back;
        bool through=false;
        int stump=-1;
        Vector3 axis;
    };
    std::unordered_map<int,Contour> contours;
    void reopen(Operation &op,const Hit &hit);
    enum Part { DIGIT, ARM, JAW, HEAD, SKULL, SKIN };
    using Loops=std::vector<std::vector<int>>;
    struct Opening {
        Ref<WoundMesh> surface;
        Operation cut;
        std::vector<int> original;
        Part kind=SKIN;
        bool loose=false;
        Opening()=default;
        Opening(const Opening &)=delete;
        Opening &operator=(const Opening &)=delete;
        void finish();
        ~Opening() { finish(); }
        int64_t task=-1;
        std::atomic<bool> replaced{false};
        int offset=0;
    };
    void join(Operation &op,Opening &job);
    void start_opening(Opening &job,Operation &&op,bool cap=false);
    void start_cap(Opening &job,const std::vector<Lip> &rim,Vector3 direction,Part kind,
               const Operation &op,bool loose);
    void publish_opening(Opening &job,std::vector<Face> *target);
    void compact();
    // Structural samples live in the same bind space as the unwounded skin.
    // Bones provide section frames only. Topology and the actual tool planes
    // determine which volume is still connected to the trunk.
    struct Role {
        int arm=-1, digit=-1, link=-1;
        bool palm=false;
        Vector3 joint;
    };
    struct Section {
        int bind=-1;
        Vector3 center,axis,across;
        float station=0,rx=0,ry=0;
        uint64_t cut=0;
        float work=0;
    };
    struct Branch {
        Part kind=SKIN;
        int arm=-1,digit=-1,tip=-1;
        std::vector<Section> sections;
        float length=0,remaining=0;
    };
    struct Fracture {
        Part kind=SKIN;
        int arm=-1,digit=-1;
        float station=0,radius=0;
        Vector3 point,axis,normal;
        int root=-1;
    };
    struct Loss {
        int palms=0;
        std::array<int,6> digits{};
        std::array<float,6> links{};
        bool head=false,jaw=false;
        float crown=0;
    } loss;
    std::vector<Role> roles;
    std::vector<Branch> branches;
    static uint64_t bin(int x,int y,int z) {
        return uint64_t(x+524288)|(uint64_t(y+524288)<<21)|(uint64_t(z+524288)<<42);
    }
    std::unordered_map<uint64_t,std::vector<int>> skin_bins;
    std::vector<int> seam_ids,component;
    std::vector<uint8_t> shared_seam;
    void components(Cell &tile);
    std::vector<float> area_bind,lost_bind;
    PackedByteArray live;
    std::vector<int> incidence;
    std::vector<uint8_t> retired;
    int flesh_count=0;
    float skull_area=0;
    Dictionary summary() const;
    bool crown(const Vertex &v) const;
    bool distal(const Fracture &cut,const Vertex &v) const;
    void support(const Operation &op,std::vector<Fracture> &fractures);
    void islands(std::vector<int> &roots,std::vector<Fracture> &cuts,const Operation &op);
    void bridge(const Operation &op,std::vector<Fracture> &fractures) const;
    void subtract(const std::vector<Face> &removed);
    void separate(Operation &op,Dictionary &result,Opening &job);
    Loops rings(const std::vector<Lip> &rim,const std::vector<int> &original) const;
    void cap(Loops &loops,Vector3 outward,Part kind,int wound,int zone,
             bool loose,std::vector<Face> &faces,const std::atomic<bool> &replaced);
    void retire(const Fracture &cut,PackedInt32Array &ids);
    void refresh_live();
    Dictionary transfer(Operation &op,const Fracture &cut,PackedInt32Array &ids,
                        const std::vector<int> &roots,Opening &job);
    std::vector<Lip> border(const std::vector<Face> &faces,const std::vector<Lip> &flip) const;
    std::vector<Vertex> vertices;
    std::vector<Vector3> world;
    std::vector<Transform3D> transforms;
    std::vector<int> zones,map,remap;
    std::vector<Cell> cells;
    std::vector<Pin> pins;
    // Skin-space atlas. Original triangle IDs remain valid even after
    // exposed parts are split and transferred to a different draw call.
    static constexpr int MAP_SIZE=2048;
    struct Run {
        Vertex node;
        Vector3 velocity,last,base_velocity;
        float life=0, width=0, clock=0, slope=0, drift=0;
        int anchor=-1;
    };
    struct Streamlet : Run {
        float ml=0, stalled=0;
        int lane=0;
    };
    struct Outlet {
        std::vector<Vertex> lip;
        int tick=0;
    };
    struct Texel {Vector3 local; int index;};
    struct Chart {int first=-1,end=0;};
    std::vector<Chart> charts;
    std::vector<Texel> samples;
    std::vector<Streamlet> sheet;
    std::vector<Outlet> outlets;
    std::vector<uint16_t> depth_um;
    std::vector<int> active_texels;
    PackedVector3Array runoff;
    double fed=0.,drained=0.,coat_ml=0.;
    std::vector<Run> runs;
    std::vector<uint8_t> stains;
    std::vector<Face> cortex;
    struct alignas(16) SkinFacets {
        real_t point[3][4]{},low[3][4]{},high[3][4]{};
        int face[4]={-1,-1,-1,-1};
    };
    struct SkinPatch {
        std::vector<SkinFacets> groups;
        int count=0;
        Vector3 low,high;
    };
    std::unordered_map<uint64_t,SkinPatch> patch;
    std::vector<const SkinPatch*> grid;
    int x0=0,y0=0,z0=0,nx=0,ny=0,nz=0;
    PackedByteArray atlas_pixels;
    std::vector<int> atlas_changes,atlas_layer;
    struct Footprint { Vector3 p; float radius,strength,depth; };
    std::vector<Footprint> pending,remainder;
    std::atomic<bool> handoff{false};
    void start_paint();
    const uint8_t *live_mask=nullptr;
    struct Span { int first,last; const Footprint *stamp; };
    struct alignas(64) Stripe {
        std::vector<Span> spans;
        std::vector<int> active,changes;
        int wet=0;
        bool dirty=false;
    };
    static constexpr int STRIPES=3;
    std::array<Stripe,STRIPES> stripes;
    int64_t paint_task=-1,paint_group=-1;
    void partition(const std::vector<Footprint> &stamps);
    void fill_stripe(int slot);
    void finish_stripes();
    void raster(const Footprint &stamp,int first,int end,std::vector<int> &active,
                std::vector<int> &changes,int &wet_total,bool &dirty);
    bool queueing=false,tracking=false;
    void join_paint();
    void deposit(Vector3 p,float radius,float strength,float depth);
    std::vector<int> printing;
    std::vector<uint8_t> clamped;
    bool painted=false;
    int wet_count=0;
    struct Bead {
        Vector3 n;
        float width=0,load=0,age=0,phase=0;
    };
    struct Cornea {
        Vector3 center,source;
        float radius=0,pressure=0,span=0,cooldown=0;
        int contacts=0,spilled=0;
        std::vector<Bead> drops;
    };
    Cornea globe[2];
    static constexpr int IRIS=160;
    std::vector<uint8_t> tearfilm,eye_stain;
    std::vector<int> wet_lens;
    bool orbital_dirty=false;
    float squint=0;
    void orbital_contact(Vector3 p,float radius,float strength,float depth);
    void coat_globe(int side,Vector3 n,float radius,float load);
    void atlas();
    template<bool stamp> bool around(Vector3 p,float radius,Run *route=nullptr);
    void dab(Vector3 p,float radius,float strength,float depth=0.f);
    void chart(int id);
    void advance_sheet(float dt);
    void shed(const Streamlet &parcel,Vector3 p,Vector3 v);
    void seed(const Operation &op);
    bool reroute(Run &run,Vector3 aim,float radius);
    std::unordered_map<int,int> cell_ids;
    std::array<int,256> triangles{};
    std::array<int,256> canonical{};
    std::array<double,256> best_score{};
    int eyes=0,total=0,original=0,operations=0,skin_count=0,revision=0;
    int cavity=-1;
    bool posed=false;
    int64_t pose_task=-1;
    std::vector<Transform3D> staged_bones;
    void finish_pose();
    void skin_pose(const std::vector<Transform3D> &pose);
    bool bones(const Array &pose);
    bool update(const Array &pose);
    Dictionary impact(const Array &pose,Vector3 from,Vector3 direction,float limit,int method,float energy,
                      Vector3 cutting_edge,const Callable &release);
    void bounds();
    int cell_for(int material,Vector3 position,int zone);
    Transform3D blend(const Vertex &v) const;
    Transform3D frame(const Pin &p) const;
    Vector3 normal(const Vertex &v,const Basis &basis) const;
    Vector3 normal(const Vertex &v) const;
    Vertex sample(const Face &face,const Vector3 &bary) const;
    Vertex projected(const Vertex &shape,Vector3 point,Vector3 normal) const;
    int add_vertex(const Vertex &v,Vector3 point);
    Vertex hit_vertex(const Hit &h) const;
    Hit trace(Vector3 origin,Vector3 direction,float limit,float skip=0,bool reverse=false) const;
    Dictionary describe(const Hit &hit) const;
    bool open(Operation &op,const Hit &hit,Vector3 direction,Vector3 edge,float energy);
    void cut(Operation &op);
    void trim(Operation &op,Cell &cell);
    void seal(Operation &op);
    void bed(Operation &op);
    void round_tissue(std::vector<Face> &faces,size_t start,int first,bool loose,
                      const std::atomic<bool> *replaced=nullptr);
    void orbital(Operation &op);
    struct Fragment {
        Ref<WoundMesh> surface;
        std::vector<Face> faces;
        std::vector<int> original;
        Vector3 direction;
        float thickness=0;
        bool rear=false;
        int id=-1;
        Dictionary data;
    };
    struct Batch {
        std::vector<Fragment> fragments;
        int64_t task=-1;
        Batch()=default;
        Batch(const Batch &)=delete;
        Batch &operator=(const Batch &)=delete;
        void finish();
        ~Batch() { finish(); }
    };
    void pieces(const Operation &op,Batch &batch);
    Array collect(Batch &batch);
    Dictionary carve(const Fragment &fragment);
    int peeled=0; double area_removed=0.;
    int place(const Operation &op,const Vector3 &p,const Vector3 &n,float az,float depth,float tissue);
    Array mesh_data(const std::vector<Face> &faces,bool rigid,Vector3 center={},bool rest_points=false);
    Array pack_geometry(const std::vector<Face> &faces,bool rigid,Vector3 center,bool rest_points,
                        std::vector<int> &remap) const;
    Vector3 center_of(int zone) const;
    int primary(int zone) const;
    void census();
protected:
    static void _bind_methods();
public:
    ~WoundMesh() override;
    bool configure(const Array &source,const PackedInt32Array &bindings,const PackedInt32Array &anatomy,const PackedVector4Array &teeth);
    bool set_skeleton(const PackedVector3Array &rest,const PackedStringArray &names);
    int cell_count() const { return (int)cells.size(); }
    int material(int id) const {return id>=0 && id<cell_count()?cells[id].material:-1;}
    PackedInt32Array changed() const;
    Array geometry(int id);
    Array draw_geometry(int id);
    Dictionary census_data();
    Dictionary target(const Array &pose,int zone,Vector3 eye);
    Dictionary sweep_edge(const Array &pose,const PackedVector3Array &rays);
    void prepare_pose(const Array &pose);
    Dictionary probe(const Array &pose,Vector3 from,Vector3 direction,float limit);
    Dictionary strike(const Array &pose,Vector3 from,Vector3 direction,float limit,int method,float energy,Vector3 cutting_edge);
    Dictionary shoot(const Array &pose,Vector3 from,Vector3 direction,float limit,float energy,
                     Vector3 edge,const Callable &release);
    Array follow(const Array &pose);
    PackedVector3Array bleed(const Array &pose,float dt);
    PackedByteArray take_stain();
    void begin_stain_stream();
    PackedByteArray stain_writes();
    PackedByteArray stain_snapshot();
    int map_size() const { return MAP_SIZE; }
    void plug(int id,bool closed);
    bool feed(int id,float ml,float width,Vector3 frame_speed);
    PackedVector3Array take_runoff();
    void set_globes(const PackedVector4Array &spheres);
    PackedByteArray wash_eyes(Vector3 down,float blink,float dt);
    Dictionary eye_stats(int side) const;
};
}

