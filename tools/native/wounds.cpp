#include "wounds.hpp"
#include <godot_cpp/core/class_db.hpp>
#include <algorithm>
#include <limits>
#include <atomic>
#if defined(__SSE2__) && !defined(REAL_T_IS_DOUBLE)
#define WOUND_SIMD
#include <emmintrin.h>
#include <cstring>
#endif
#include <godot_cpp/classes/worker_thread_pool.hpp>

namespace viscera {
void WoundMesh::_bind_methods() {
    ClassDB::bind_method(D_METHOD("set_skeleton","rest","bind_names"),&WoundMesh::set_skeleton);
    ClassDB::bind_method(D_METHOD("configure","surfaces","bindings","anatomy","enamel"),&WoundMesh::configure);
    ClassDB::bind_method(D_METHOD("cell_count"),&WoundMesh::cell_count);
    ClassDB::bind_method(D_METHOD("material","cell"),&WoundMesh::material);
    ClassDB::bind_method(D_METHOD("changed"),&WoundMesh::changed);
    ClassDB::bind_method(D_METHOD("geometry","cell"),&WoundMesh::geometry);
    ClassDB::bind_method(D_METHOD("draw_geometry","cell"),&WoundMesh::draw_geometry);
    ClassDB::bind_method(D_METHOD("census"),&WoundMesh::census_data);
    ClassDB::bind_method(D_METHOD("target","pose","zone","eye"),&WoundMesh::target);
    ClassDB::bind_method(D_METHOD("sweep_edge","pose","segments"),&WoundMesh::sweep_edge);
    ClassDB::bind_method(D_METHOD("prepare_pose","pose"),&WoundMesh::prepare_pose);
    ClassDB::bind_method(D_METHOD("probe","pose","from","direction","limit"),&WoundMesh::probe);
    ClassDB::bind_method(D_METHOD("strike","pose","from","direction","limit","method","energy","edge"),&WoundMesh::strike);
    ClassDB::bind_method(D_METHOD("shoot","pose","from","direction","limit","energy","edge","release"),&WoundMesh::shoot);
    ClassDB::bind_method(D_METHOD("follow","pose"),&WoundMesh::follow);
    ClassDB::bind_method(D_METHOD("bleed","pose","dt"),&WoundMesh::bleed);
    ClassDB::bind_method(D_METHOD("feed","anchor","ml","width","frame_speed"),&WoundMesh::feed);
    ClassDB::bind_method(D_METHOD("take_runoff"),&WoundMesh::take_runoff);
    ClassDB::bind_method(D_METHOD("plug","anchor","closed"),&WoundMesh::plug);
    ClassDB::bind_method(D_METHOD("set_globes","spheres"),&WoundMesh::set_globes);
    ClassDB::bind_method(D_METHOD("wash_eyes","down","blink","dt"),&WoundMesh::wash_eyes);
    ClassDB::bind_method(D_METHOD("eye_stats","side"),&WoundMesh::eye_stats);
    ClassDB::bind_method(D_METHOD("take_stain"),&WoundMesh::take_stain);
    ClassDB::bind_method(D_METHOD("begin_stain_stream"),&WoundMesh::begin_stain_stream);
    ClassDB::bind_method(D_METHOD("stain_writes"),&WoundMesh::stain_writes);
    ClassDB::bind_method(D_METHOD("stain_snapshot"),&WoundMesh::stain_snapshot);
    ClassDB::bind_method(D_METHOD("map_size"),&WoundMesh::map_size);
}

int WoundMesh::Vertex::dominant() const {
    int k=0;
    for (int j=1;j<4;j++) if (weight[j]>weight[k]) k=j;
    return bone[k];
}

int WoundMesh::cell_for(int material,Vector3 position,int zone) {
    // Split only at triangle boundaries. Each material can keep its own UV
    // seams and the renderer only needs the cells that changed on this hit.
    int key=material*10000;
    if (material==FLESH) {
        if (zone>=100) key=601;
        else {
            const int a=std::clamp(int((position.x+2.55f)/.85f),0,5);
            const int b=std::clamp(int((position.y+.01f)/.91f),0,2);
            const int c=std::clamp(int((position.z+2.7f)/1.08f),0,4);
            key=a*100+b*10+c;
        }
    } else if (material==EYE || material==LID) key+=zone;
    auto found=cell_ids.find(key);
    if (found!=cell_ids.end()) return found->second;
    int id=cell_count();
    cell_ids.emplace(key,id);
    cells.emplace_back();
    cells.back().material=material;
    return id;
}

static uint64_t crown_key(int x,int y,int z) {
    return uint64_t(x+65536)|(uint64_t(y+65536)<<21)|(uint64_t(z+65536)<<42);
}

bool WoundMesh::configure(const Array &source,const PackedInt32Array &bindings,const PackedInt32Array &anatomy,const PackedVector4Array &teeth) {
    finish_pose();
    join_paint();
    if (source.size()!=3 || bindings.size()<=0 || anatomy.size()!=bindings.size()) return false;
    cells.clear(); contours.clear(); pins.clear(); vertices.clear(); world.clear(); remap.clear(); cell_ids.clear();
    roles.clear(); branches.clear(); seam_ids.clear(); area_bind.clear(); lost_bind.clear(); retired.clear(); live.clear();
    loss={}; skull_area=0; flesh_count=0;
    total=operations=eyes=revision=peeled=0; area_removed=0.;
    posed=false;
    transforms.resize(bindings.size());
    map.assign(bindings.ptr(),bindings.ptr()+bindings.size());
    zones.assign(anatomy.ptr(),anatomy.ptr()+anatomy.size());
    for (auto k:zones) if (k<0 || k>=100) return false;
    std::unordered_multimap<uint64_t,int> lookup;
    for (int i=0;i<teeth.size();i++) {
        const auto &p=teeth[i];
        if (!p.is_finite() || p.w<100 || p.w>199 || std::abs(p.x)>4.f || std::abs(p.y)>4.f || std::abs(p.z)>4.f) return false;
        lookup.emplace(crown_key(int(p.x*2000),int(p.y*2000),int(p.z*2000)),i);
    }
    for (int material=0;material<3;material++) {
        Array ar=source[material];
        if (ar.size()!=Mesh::ARRAY_MAX) return false;
        PackedVector3Array pos=ar[Mesh::ARRAY_VERTEX], n=ar[Mesh::ARRAY_NORMAL];
        PackedInt32Array ids=ar[Mesh::ARRAY_BONES], idx=ar[Mesh::ARRAY_INDEX];
        PackedFloat32Array w=ar[Mesh::ARRAY_WEIGHTS], tang=ar[Mesh::ARRAY_TANGENT];
        PackedVector2Array uv=ar[Mesh::ARRAY_TEX_UV], uv2=ar[Mesh::ARRAY_TEX_UV2];
        PackedColorArray col=ar[Mesh::ARRAY_COLOR];
        int nv=pos.size(),start=vertices.size();
        if (!nv || n.size()!=nv || ids.size()!=4*nv || w.size()!=4*nv || idx.size()%3 || !idx.size()) return false;
        if (material==FLESH) flesh_count=nv;
        vertices.resize(start+nv);
        for (int i=0;i<nv;i++) {
            Vertex &v=vertices[start+i];
            v.p=pos[i]; v.n=n[i];
            if (tang.size()==4*nv) {
                v.t=Vector3(tang[4*i],tang[4*i+1],tang[4*i+2]); v.sign=tang[4*i+3];
            } else v.t=Vector3(1,0,0);
            if (uv.size()==nv) v.uv=uv[i];
            if (uv2.size()==nv) v.uv2=uv2[i];
            if (col.size()==nv) v.color=col[i];
            float sum=0;
            for (int k=0;k<4;k++) {
                int j=ids[4*i+k];
                if (j<0 || j>=bindings.size() || w[4*i+k]<0) return false;
                v.bone[k]=j; v.weight[k]=w[4*i+k]; sum+=v.weight[k];
            }
            if (sum<.00001f) return false;
            for (float &f:v.weight) f/=sum;
        }
        for (int i=0;i<idx.size();i+=3) {
            Face face;
            Vector3 p;
            int id[3];
            for (int k=0;k<3;k++) {
                if (idx[i+k]<0 || idx[i+k]>=nv) return false;
                int j=face.v[k]=idx[i+k]+start;
                p+=vertices[j].p;
                id[k]=zones[vertices[j].dominant()];
            }
            p/=3.f;
            face.zone=id[1]==id[2]?id[1]:id[0];
            // A patch under each ear blends skull, jowl, glands and loose
            // shoulder tissue. The skinning weights do not define its anatomy.
            if (material==FLESH && face.zone<=4 && face.zone!=3) {
                float side=std::abs(p.x-.021f);
                float forward=std::clamp(.839f-p.y,.0f,.5f);
                bool lateral=side>.345f && p.y<1.135f && p.z<.985f+forward*.42f;
                bool ventral=p.y<.686f && p.z<1.066f+forward*.239f;
                if (side<.768f && p.y>.425f && p.z>.307f && (lateral || ventral)) face.zone=4;
            }
            if (material==FLESH && p.y>.78f && p.y<1.46f && p.z>.96f && std::abs(p.x)<.531f) {
                float best=.00027f*.00027f;
                for (int x=-1;x<=1;x++) for (int y=-1;y<=1;y++) for (int z=-1;z<=1;z++) {
                    auto r=lookup.equal_range(crown_key(int(p.x*2000)+x,int(p.y*2000)+y,int(p.z*2000)+z));
                    for (auto it=r.first;it!=r.second;++it) {
                        auto v=teeth[it->second];
                        float d=Vector3(v.x,v.y,v.z).distance_squared_to(p);
                        if (d<best) { best=d; face.zone=(int)v.w; }
                    }
                }
            }
            int group=cell_for(material,p,face.zone);
            cells[group].faces.push_back(face);
            total++;
        }
    }
    cavity=cell_for(CAVITY,{},0);
    // A cut temporarily holds both contact sheets and fragments. Avoid
    // relocating the complete bind pose on the first newly split edge.
    const size_t room=vertices.size()+98304;
    vertices.reserve(room);
    world.reserve(room);
    remap.reserve(room);
    world.resize(vertices.size());
    remap.assign(vertices.size(),-1);
    incidence.assign(flesh_count,0);
    for (const auto &tile:cells) if (tile.material==FLESH)
        for (const auto &f:tile.faces) for (int k:f.v) ++incidence[k];
    original=total;
    skin_count=vertices.size();
    atlas();
    census();
    return true;
}

void WoundMesh::census() {
    triangles.fill(0); canonical.fill(-1); best_score.fill(-1.);
    total=0;
    for (auto &c:cells) {
        total+=int(c.faces.size());
        if (c.material==CAVITY) continue;
        if (c.recount) {
            c.count.fill(0); c.score.fill(-1.f); c.joint.fill(-1);
            for (const Face &f:c.faces) {
                c.count[f.zone]++;
                for (int j:f.v) {
                    const auto &v=vertices[j];
                    if (v.weight[0]>c.score[f.zone]) {
                        c.score[f.zone]=v.weight[0];
                        c.joint[f.zone]=v.dominant();
                    }
                }
            }
            c.recount=false;
        }
        for (int j=0;j<256;j++) {
            triangles[j]+=c.count[j];
            if (c.score[j]>best_score[j]) {
                best_score[j]=c.score[j]; canonical[j]=c.joint[j];
            }
        }
    }
}

Dictionary WoundMesh::census_data() {
    join_paint();
    Dictionary d;
    PackedInt32Array histogram;
    for (int cnt:triangles) histogram.push_back(cnt);
    d["loss"]=summary();
    d["zones"]=histogram; d["eyes"]=eyes; d["faces"]=total;
    d["vertices"]=(int)vertices.size(); d["original_faces"]=original; d["original_vertices"]=skin_count;
    d["chunks"]=peeled; d["skin_area"]=area_removed;
    d["wounds"]=operations; d["anchors"]=(int)pins.size();
    d["interior"]=cavity<0?0:(int)cells[cavity].faces.size();
    d["cells"]=cell_count();
    d["wet_pixels"]=wet_count;
    d["fluid_pixels"]=int(active_texels.size());
    d["attached"]=int(sheet.size());
    d["feed_ml"]=fed; d["runoff_ml"]=drained; d["retained_ml"]=coat_ml;
    double running=0.;
    for (auto &p:sheet) running+=p.ml;
    d["sheet_ml"]=running;
    d["runners"]=int(runs.size()); d["openings"]=int(contours.size());
    return d;
}

PackedInt32Array WoundMesh::changed() const {
    PackedInt32Array list;
    for (int i=0;i<cell_count();i++) if (cells[i].dirty) list.push_back(i);
    return list;
}

Array WoundMesh::geometry(int id) {
    if (id<0 || id>=cell_count()) return {};
    auto &tile=cells[id];
    tile.dirty=false;
    // The skin, eyes and lids use the undeformed coordinates after
    // joint skinning. Write them alongside the other vertex attributes.
    return mesh_data(tile.faces,false,{},tile.material!=CAVITY);
}


bool WoundMesh::bones(const Array &pose) {
    if (map.empty() || pose.is_empty()) return false;
    const int count=int(pose.size());
    for (size_t i=0;i<map.size();++i) {
        int k=map[i];
        if (k<0 || k>=count) return false;
        const Variant &bone=pose[k];
        if (bone.get_type()!=Variant::TRANSFORM3D) return false;
        transforms[i]=bone;
        if (!transforms[i].is_finite()) return false;
    }
    return true;
}

Transform3D WoundMesh::blend(const Vertex &v) const {
    Transform3D mix;
    mix.basis=Basis(0,0,0,0,0,0,0,0,0);
    for (int j=0;j<4;++j) {
        float w=v.weight[j];
        if (w<=0) continue;
        const auto &xf=transforms[v.bone[j]];
        mix.origin+=xf.origin*w;
        for (int k=0;k<3;++k) mix.basis[k]+=xf.basis[k]*w;
    }
    return mix;
}

Transform3D WoundMesh::frame(const Pin &p) const {
    Transform3D t=blend(p.node);
    Basis b=t.basis;
    if (b.determinant()<.0001f) b=transforms[p.node.dominant()].basis;
    return Transform3D(b.orthonormalized()*p.axes,t.xform(p.node.p));
}

Vector3 WoundMesh::normal(const Vertex &v) const {
    return normal(v,blend(v).basis);
}

Vector3 WoundMesh::normal(const Vertex &v,const Basis &basis) const {
    Vector3 n=basis.xform(v.n);
    return n.length_squared()>.00001f?n.normalized():transforms[v.dominant()].basis.xform(v.n);
}

namespace {
// The caller does part of the work too. Each phase ends before any mesh,
// Godot object or transform can change. The serial path covers small models.
template<typename F>
void parallel_slices(int count,int step,F process) {
    int jobs=(count+step-1)/step;
    auto *pool=WorkerThreadPool::get_singleton();
    if (jobs<4 || !pool) {
        for (int i=0;i<count;i++) process(i);
        return;
    }
    std::atomic<int> next{0};
    auto task=[&] {
        for (;;) {
            int begin=next.fetch_add(step,std::memory_order_relaxed);
            if (begin>=count) break;
            int end=std::min(count,begin+step);
            for (int i=begin;i<end;i++) process(i);
        }
    };
    auto group=pool->add_native_group_task([](void *data,uint32_t) {
        (*static_cast<decltype(task) *>(data))();
    },&task,3,3,true);
    task();
    if (group>=0) pool->wait_for_group_task_completion(group);
}
}

#ifdef WOUND_SIMD
static inline Vector3 position3(__m128 point) {
    alignas(16) float p[4];
    _mm_store_ps(p,point);
    return {p[0],p[1],p[2]};
}
#endif

// Blood and contact processing already have the final rig for this tick.
// Keep a private copy so follow() can still update the bleeding anchors.
void WoundMesh::prepare_pose(const Array &pose) {
    finish_pose();
    auto *pool=WorkerThreadPool::get_singleton();
    if (!pool || vertices.empty() || !bones(pose)) return;
    staged_bones=transforms;
    pose_task=pool->add_native_task([](void *data) {
        auto *mesh=static_cast<WoundMesh*>(data);
        mesh->skin_pose(mesh->staged_bones);
    },this,true);
}

void WoundMesh::finish_pose() {
    if (pose_task<0) return;
    WorkerThreadPool::get_singleton()->wait_for_task_completion(pose_task);
    pose_task=-1;
}

bool WoundMesh::update(const Array &pose) {
    const bool staged=pose_task>=0;
    finish_pose();
    if (!bones(pose)) return false;
    // Missed windows, overrides and any changed matrix use the normal path.
    if (!staged || staged_bones!=transforms) skin_pose(transforms);
    return true;
}

void WoundMesh::skin_pose(const std::vector<Transform3D> &pose) {
    // Store columns side by side so the three coordinates can be
    // computed in parallel while preserving scalar dot-product order.
#ifdef WOUND_SIMD
    struct Columns {__m128 x,y,z,t;};
    auto column=[](Vector3 p) {return _mm_set_ps(0.f,p.z,p.y,p.x);};
#else
    struct alignas(16) Columns {Vector4 x,y,z,t;};
    auto column=[](Vector3 p) {return Vector4(p.x,p.y,p.z,0.f);};
#endif
    std::vector<Columns> xf(pose.size());
    for (size_t j=0;j<pose.size();++j) {
        const auto &t=pose[j];
        xf[j]={column(t.basis.get_column(0)),column(t.basis.get_column(1)),
               column(t.basis.get_column(2)),column(t.origin)};
    }
    parallel_slices(int(vertices.size()),4096,[&](int i) {
        const auto &v=vertices[i];
#ifdef WOUND_SIMD
        __m128 p=_mm_setzero_ps();
        const auto x=_mm_set1_ps(v.p.x), y=_mm_set1_ps(v.p.y), z=_mm_set1_ps(v.p.z);
        for (int k=0;k<4;k++) if (v.weight[k]>0) {
            const auto &m=xf[v.bone[k]];
            auto xy=_mm_add_ps(_mm_mul_ps(m.x,x),_mm_mul_ps(m.y,y));
            auto pos=_mm_add_ps(_mm_add_ps(xy,_mm_mul_ps(m.z,z)),m.t);
            p=_mm_add_ps(p,_mm_mul_ps(pos,_mm_set1_ps(v.weight[k])));
        }
        world[i]=position3(p);
#else
        Vector4 p;
        for (int k=0;k<4;k++) if (v.weight[k]>0) {
            const auto &m=xf[v.bone[k]];
            p+=(m.x*v.p.x+m.y*v.p.y+m.z*v.p.z+m.t)*v.weight[k];
        }
        world[i]={p.x,p.y,p.z};
#endif
    });
    bounds();
    posed=true;
}

void WoundMesh::bounds() {
    // Additional bounds are conservative and use contiguous face ranges.
    // Equal-distance hits therefore resolve in original draw order.
    constexpr int stride=32;
    std::vector<std::pair<int,int>> jobs;
    for (int i=0;i<cell_count();++i) {
        auto &tile=cells[i];
        tile.blocks.resize((tile.faces.size()+BLOCK-1)/BLOCK);
        for (int j=0;j<int(tile.blocks.size());j+=stride) jobs.emplace_back(i,j);
    }
#ifdef WOUND_SIMD
    // A trailing element keeps four-lane loads within the buffer even
    // at its last point. The extra lane never contributes to a bound.
    world.emplace_back();
    auto load=[&](int i) {
        __m128 p;
        std::memcpy(&p,world.data()+i,sizeof(p));
        return p;
    };
#endif
    parallel_slices(int(jobs.size()),1,[&](int k) {
        auto &tile=cells[jobs[k].first];
        int begin=jobs[k].second, end=std::min(begin+stride,int(tile.blocks.size()));
        for (int i=begin;i<end;++i) {
            auto &b=tile.blocks[i];
            int stop=std::min((i+1)*BLOCK,int(tile.faces.size()));
#ifdef WOUND_SIMD
            auto lo=load(tile.faces[i*BLOCK].v[0]), hi=lo;
            for (int j=i*BLOCK;j<stop;++j) for (int v:tile.faces[j].v) {
                auto p=load(v);
                lo=_mm_min_ps(lo,p);
                hi=_mm_max_ps(hi,p);
            }
            b.lo=position3(lo); b.hi=position3(hi);
#else
            Vector3 lo=world[tile.faces[i*BLOCK].v[0]], hi=lo;
            for (int j=i*BLOCK;j<stop;++j) for (int v:tile.faces[j].v) {
                lo=lo.min(world[v]);
                hi=hi.max(world[v]);
            }
            b.lo=lo; b.hi=hi;
#endif
            b.bounds=AABB(b.lo,b.hi-b.lo).grow(.0002f);
        }
    });
#ifdef WOUND_SIMD
    world.pop_back();
#endif
    for (auto &tile:cells) if (!tile.blocks.empty()) {
        Vector3 lo=tile.blocks.front().lo,hi=tile.blocks.front().hi;
        for (const auto &block:tile.blocks) {
            lo=lo.min(block.lo);
            hi=hi.max(block.hi);
        }
        tile.bounds=AABB(lo,hi-lo).grow(.0002f);
    }
}

WoundMesh::Vertex WoundMesh::sample(const Face &face,const Vector3 &bary) const {
    for (int k=0;k<3;k++) if (bary[k]>.999999f) return vertices[face.v[k]];
    Vertex v;
    int ids[12]={};
    float weights[12]={};
    int used=0;
    v.color=Color(0,0,0,0);
    v.sign=0;
    for (int j=0;j<3;j++) {
        float a=bary[j];
        if (a<=0) continue;
        const auto &s=vertices[face.v[j]];
        v.p+=s.p*a;
        v.n+=s.n*a;
        v.t+=s.t*a;
        v.sign+=s.sign*a;
        v.uv+=s.uv*a;
        v.uv2+=s.uv2*a;
        v.color+=s.color*a;
        for (int k=0;k<4;k++) {
            if (s.weight[k]<=0) continue;
            int id=s.bone[k],m=0;
            while (m<used && ids[m]!=id) ++m;
            if (m==used) ids[used++]=id;
            weights[m]+=s.weight[k]*a;
        }
    }
    float total=0;
    for (int j=0;j<std::min(used,4);j++) {
        int m=int(std::max_element(weights,weights+used)-weights);
        v.bone[j]=ids[m];
        v.weight[j]=weights[m];
        total+=weights[m];
        weights[m]=0;
    }
    if (total<.00001f) return vertices[face.v[0]];
    for (float &f:v.weight) f/=total;
    v.n.normalize();
    v.t=v.t.slide(v.n).normalized();
    v.sign=v.sign<0?-1.f:1.f;
    return v;
}

WoundMesh::Vertex WoundMesh::projected(const Vertex &shape,Vector3 point,Vector3 n) const {
    auto v=shape;
    auto t=blend(v);
    if (std::abs(t.basis.determinant())<.005f) {
        v.bone[0]=v.dominant();
        v.weight[0]=1.f;
        for (int k=1;k<4;k++) v.weight[k]=.0f;
        t=transforms[v.bone[0]];
    }
    auto inv=t.affine_inverse();
    v.p=inv.xform(point);
    if (n.length_squared()>.000001f) {
        v.n=inv.basis.xform(n).normalized();
        Vector3 axis=std::abs(v.n.y)<.9f?Vector3(0,1,0):Vector3(1,0,0);
        v.t=axis.cross(v.n).normalized();
        v.sign=1.f;
    }
    return v;
}

WoundMesh::Vertex WoundMesh::hit_vertex(const Hit &h) const {
    auto v=sample(cells[h.cell].faces[h.face],h.bary);
    return projected(v,h.point,{});
}

int WoundMesh::add_vertex(const Vertex &v,Vector3 point) {
    int index=int(vertices.size());
    vertices.push_back(v);
    world.push_back(point);
    remap.push_back(-1);
    return index;
}

Array WoundMesh::mesh_data(const std::vector<Face> &faces,bool rigid,Vector3 center,bool rest_points) {
    return pack_geometry(faces,rigid,center,rest_points,remap);
}

// Each worker owns a different tile and a private index table. The bind
// vertices remain immutable until the next strike waits for this batch.
Array WoundMesh::draw_geometry(int id) {
    if (id<0 || id>=cell_count()) return {};
    auto &tile=cells[id];
    tile.dirty=false;
    if (tile.faces.empty()) return {};
    std::vector<int> lookup(vertices.size(),-1);
    return pack_geometry(tile.faces,false,{},tile.material!=CAVITY,lookup);
}

Array WoundMesh::pack_geometry(const std::vector<Face> &faces,bool rigid,Vector3 center,bool rest_points,
                               std::vector<int> &remap) const {
    Array ar;
    if (faces.empty()) return ar;
    std::vector<int> used;
    used.reserve(std::min(vertices.size(),faces.size()+32));
    PackedInt32Array ids,idx;
    idx.resize(faces.size()*3);
    int *out=idx.ptrw();
    for (const auto &face:faces) for (int k:face.v) {
        if (remap[k]<0) {
            remap[k]=int(used.size());
            used.push_back(k);
        }
        *(out++)=remap[k];
    }
    PackedFloat32Array weights,tangents,rest;
    PackedVector3Array positions,normals;
    PackedVector2Array uv,uv2;
    PackedColorArray colors;
    int n=int(used.size());
    positions.resize(n); normals.resize(n); uv.resize(n); uv2.resize(n); colors.resize(n);
    tangents.resize(4*n);
    if (rest_points) rest.resize(3*n);
    auto *custom=rest.ptrw();
    if (!rigid) { ids.resize(4*n); weights.resize(4*n); }
    auto *p=positions.ptrw(); auto *sn=normals.ptrw();
    auto *st=uv.ptrw(); auto *st2=uv2.ptrw(); auto *col=colors.ptrw();
    auto *tan=tangents.ptrw();
    auto *bones=ids.ptrw(); auto *w=weights.ptrw();
    for (int j=0;j<n;++j) {
        int k=used[j];
        remap[k]=-1;
        const auto &v=vertices[k];
        p[j]=rigid?world[k]-center:v.p;
        if (rest_points) for (int a=0;a<3;++a) custom[3*j+a]=v.p[a];
        Vector3 t=v.t;
        if (rigid) {
            const auto basis=blend(v).basis;
            sn[j]=normal(v,basis);
            t=basis.xform(v.t).normalized();
        } else sn[j]=v.n;
        for (int a=0;a<3;++a) tan[4*j+a]=t[a];
        tan[4*j+3]=v.sign;
        if (!rigid) for (int a=0;a<4;a++) {
            bones[4*j+a]=v.bone[a];
            w[4*j+a]=v.weight[a];
        }
        st[j]=v.uv; st2[j]=v.uv2; col[j]=v.color;
    }
    ar.resize(Mesh::ARRAY_MAX);
    ar[Mesh::ARRAY_VERTEX]=positions; ar[Mesh::ARRAY_NORMAL]=normals;
    ar[Mesh::ARRAY_TANGENT]=tangents; ar[Mesh::ARRAY_TEX_UV]=uv;
    ar[Mesh::ARRAY_TEX_UV2]=uv2; ar[Mesh::ARRAY_COLOR]=colors;
    if (!rigid) { ar[Mesh::ARRAY_BONES]=ids; ar[Mesh::ARRAY_WEIGHTS]=weights; }
    ar[Mesh::ARRAY_INDEX]=idx;
    if (rest_points) ar[Mesh::ARRAY_CUSTOM0]=rest;
    return ar;
}


WoundMesh::Hit WoundMesh::trace(Vector3 origin,Vector3 direction,float limit,float skip,bool reverse) const {
    Hit best;
    best.distance=limit;
    if (!posed || !direction.is_finite() || !origin.is_finite() || direction.length_squared()<.0001f) return best;
    direction.normalize();
    for (int c=0;c<cell_count();++c) {
        const auto &tile=cells[c];
        if (tile.faces.empty() || !tile.bounds.intersects_segment(origin,origin+direction*best.distance)) continue;
        for (int j=0;j<int(tile.blocks.size());++j) {
            if (!tile.blocks[j].bounds.intersects_segment(origin,origin+direction*best.distance)) continue;
            const int end=std::min((j+1)*BLOCK,int(tile.faces.size()));
            for (int i=j*BLOCK;i<end;++i) {
                const auto &face=tile.faces[i];
                auto p=world[face.v[0]];
                auto a=world[face.v[1]]-p;
                auto b=world[face.v[2]]-p;
                auto cross=direction.cross(b);
                float det=a.dot(cross);
                if (std::abs(det)<1.e-11f) continue;
                float one=1.f/det;
                auto x=origin-p;
                float u=x.dot(cross)*one;
                if (u<-.00001f || u>1.00001f) continue;
                auto y=x.cross(a);
                float v=direction.dot(y)*one;
                if (v<-.00001f || u+v>1.00001f) continue;
                float t=b.dot(y)*one;
                if (t<=skip || t>=best.distance) continue;
                Vector3 bary(1.f-u-v,u,v);
                Vector3 n;
                for (int k=0;k<3;++k) n+=normal(vertices[face.v[k]])*bary[k];
                n.normalize();
                if (n.length_squared()<.99f) n=b.cross(a).normalized();
                if (reverse && (direction.dot(n)<.07f || face.wound>=0)) continue;
                best.cell=c; best.face=i; best.bary=bary;
                best.point=origin+direction*t;
                best.normal=n;
                best.distance=t;
            }
        }
    }
    return best;
}

Dictionary WoundMesh::describe(const Hit &h) const {
    Dictionary data;
    if (h.cell<0) return data;
    const auto &face=cells[h.cell].faces[h.face];
    auto v=hit_vertex(h);
    data["zone"]=face.zone;
    data["point"]=h.point;
    data["distance"]=h.distance;
    data["normal"]=h.normal;
    data["material"]=cells[h.cell].material;
    data["bone"]=map[v.dominant()];
    data["rest"]=v.p; data["rest_normal"]=v.n.normalized();
    data["uv"]=v.uv;
    data["wound"]=face.wound;
    return data;
}

// Each pair tracks one sample of the cutting edge between physics ticks.
// One skinning pass for all the rails, earliest contact wins. The final
// segment runs along the new edge and catches a target closing on the hand.
Dictionary WoundMesh::sweep_edge(const Array &pose,const PackedVector3Array &rays) {
    if (rays.size()<2 || rays.size()%2 || !update(pose)) return {};
    Hit best;
    float first=1.0001f;
    int rail=-1;
    for (int i=0;i<rays.size();i+=2) {
        auto delta=rays[i+1]-rays[i];
        float length=delta.length();
        if (length<.0001f || !std::isfinite(length)) continue;
        auto hit=trace(rays[i],delta/length,length);
        if (hit.cell<0) continue;
        float t=(i+2==rays.size())?1.f:hit.distance/length;
        if (t>=first) continue;
        best=hit; first=t; rail=i/2;
    }
    if (rail<0) return {};
    auto result=describe(best);
    result["rail"]=rail;
    result["fraction"]=first;
    return result;
}

Dictionary WoundMesh::probe(const Array &pose,Vector3 from,Vector3 direction,float limit) {
    if (!update(pose)) return {};
    return describe(trace(from,direction,limit));
}

Vector3 WoundMesh::center_of(int zone) const {
    int count=0;
    Vector3 center;
    for (const auto &tile:cells) if (tile.material!=CAVITY) {
        for (const auto &f:tile.faces) if (f.zone==zone) for (int i:f.v) {
            center+=world[i];
            count++;
        }
    }
    return count?center/float(count):Vector3();
}

int WoundMesh::primary(int zone) const {
    for (int k=0;k<int(zones.size());++k)
        if (zones[k]==zone) return k;
    return zone>=0 && zone<256?canonical[zone]:-1;
}

// Sampling helper for instrumentation and repeatable camera tests. Gameplay
// uses the pre-recoil bore direction or the swept blade edge.
Dictionary WoundMesh::target(const Array &pose,int zone,Vector3 eye) {
    if (zone<0 || zone>=256 || !triangles[zone] || !update(pose)) return {};
    Vector3 center=center_of(zone);
    struct Candidate { float cost; Vector3 p; };
    std::vector<Candidate> options;
    for (const auto &tile:cells) if (tile.material!=CAVITY) {
        for (const auto &f:tile.faces) if (f.zone==zone) {
            Vector3 p=(world[f.v[0]]+world[f.v[1]]+world[f.v[2]])/3.f;
            Vector3 n=normal(vertices[f.v[0]]);
            float visibility=std::max(.0f,n.dot((eye-p).normalized()));
            float cost=p.distance_squared_to(center)+(.012f+.09f*float(zone<40))*(1.f-visibility);
            options.push_back({cost,p});
        }
    }
    std::sort(options.begin(),options.end(),[](const auto &a,const auto &b){return a.cost<b.cost;});
    for (int i=0;i<std::min(24,int(options.size()));++i) {
        int k=i<6?i:std::max(i,int((i-5)*options.size()/20));
        Vector3 delta=options[k].p-eye;
        Hit h=trace(eye,delta,delta.length()+.01f);
        if (h.cell<0) continue;
        const auto &f=cells[h.cell].faces[h.face];
        if (f.zone==zone && f.wound<0) {
            Dictionary d=describe(h);
            d["center"]=center;
            return d;
        }
    }
    return {};
}

Array WoundMesh::follow(const Array &pose) {
    Array result;
    if (pins.empty() || !bones(pose)) return result;
    result.resize(pins.size());
    for (int i=0;i<(int)pins.size();++i) result[i]=frame(pins[i]);
    return result;
}
}

