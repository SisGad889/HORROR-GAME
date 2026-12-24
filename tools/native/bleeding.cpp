#include "wounds.hpp"
#include <godot_cpp/classes/worker_thread_pool.hpp>
#include <algorithm>
#include <cstring>
#if defined(__SSE2__) && !defined(REAL_T_IS_DOUBLE)
#include <emmintrin.h>
#endif

namespace viscera {
namespace {
// Only the final batch can publish work to the UV stripes.
constexpr size_t EARLY_STAMPS=56;
constexpr size_t PARALLEL_STAMPS=100;
static_assert(EARLY_STAMPS<PARALLEL_STAMPS);
constexpr int FIRST_LANE[16]={-1,0,1,0,2,0,1,0,3,0,1,0,2,0,1,0};
constexpr float RES=15.625f; // 64 mm per cell
uint64_t address(int x,int y,int z) {
    return uint64_t(x+128)|(uint64_t(y+128)<<16)|(uint64_t(z+128)<<32);
}

float variation(int id) {
    uint32_t v=uint32_t(id)*747796405u+2891336453u;
    v=((v>>((v>>28u)+4u))^v)*277803737u;
    return float((v>>22u)^v)/4294967296.f;
}

// Nearest point on a triangle in barycentric coordinates, including
// the edge Voronoi regions. Avoids jumping between cheek and teeth.
Vector3 nearest(Vector3 p,Vector3 a,Vector3 b,Vector3 c) {
    Vector3 ab=b-a,ac=c-a;
    float d1=ab.dot(p-a),d2=ac.dot(p-a);
    if (d1<=0.f && d2<=0.f) return {1,0,0};
    float d3=ab.dot(p-b),d4=ac.dot(p-b);
    if (d3>=0.f && d4<=d3) return {0,1,0};
    float u=d1*d4-d3*d2;
    if (u<=0 && d1>=0 && d3<=0) {
        float s=d1/std::max(1.e-16f,d1-d3); return {1.f-s,s,0};
    }
    float d5=ab.dot(p-c),d6=ac.dot(p-c);
    if (d6>=0.f && d5<=d6) return {0,0,1};
    float v=d5*d2-d1*d6;
    if (v<=0 && d2>=0 && d6<=0) {
        float s=d2/std::max(1.e-16f,d2-d6); return {1.f-s,0,s};
    }
    float w=d3*d6-d5*d4;
    if (w<=0 && d4>=d3 && d5>=d6) {
        float s=(d4-d3)/std::max(1.e-16f,d4-d3+d5-d6); return {0,1.f-s,s};
    }
    return Vector3(w,v,u)/std::max(1.e-20f,w+v+u);
}
}

WoundMesh::~WoundMesh() {
    finish_pose();
    join_paint();
}

void WoundMesh::start_paint() {
    handoff.store(false,std::memory_order_relaxed);
    paint_task=WorkerThreadPool::get_singleton()->add_native_task([](void *object) {
        auto *self=static_cast<WoundMesh*>(object);
        self->partition(self->pending);
        if (self->handoff.exchange(true,std::memory_order_acq_rel)) self->partition(self->remainder);
    },this,true);
}

void WoundMesh::join_paint() {
    if (paint_task<0) return;
    WorkerThreadPool::get_singleton()->wait_for_task_completion(paint_task);
    paint_task=-1;
    if (paint_group>=0) {
        WorkerThreadPool::get_singleton()->wait_for_group_task_completion(paint_group);
        paint_group=-1;
        finish_stripes();
    }
}

void WoundMesh::atlas() {
    pending.clear(); remainder.clear();
    tracking=false;
    live_mask=nullptr;
    samples.clear(); charts.clear(); sheet.clear(); outlets.clear();
    active_texels.clear(); depth_um.clear(); runoff.clear();
    fed=drained=coat_ml=0.;
    grid.clear();
    patch.clear();
    stains.clear(); atlas_pixels.clear(); atlas_changes.clear(); atlas_layer.clear();
    set_globes({});
    runs.clear();
    clamped.clear();
    cortex.clear();
    wet_count=0; painted=false;
    for (const auto &tile:cells) if (tile.material==FLESH) {
        for (const auto &f:tile.faces) {
            Vector3 p;
            for (int i:f.v) p+=vertices[i].p;
            auto cell=(p*(RES/3.f)).floor();
            // The original exterior stays in bind space. Cache its positions
            // once per cell, preserving the face order used for tied edges.
            auto &group=patch[address(int(cell.x),int(cell.y),int(cell.z))];
            auto a=vertices[f.v[0]].p,b=vertices[f.v[1]].p,c=vertices[f.v[2]].p;
            auto low=a.min(b).min(c),high=a.max(b).max(c);
            if (!group.count) { group.low=low; group.high=high; }
            else { group.low=group.low.min(low); group.high=group.high.max(high); }
            int lane=group.count++ & 3;
            if (!lane) group.groups.emplace_back();
            auto &block=group.groups.back();
            block.face[lane]=int(cortex.size());
            for (int j=0;j<3;j++) {
                block.point[j][lane]=a[j];
                block.low[j][lane]=low[j];
                block.high[j][lane]=high[j];
            }
            cortex.push_back(f);
        }
    }
    charts.resize(cortex.size());
    if (patch.empty()) return;
    // The usual hunter fits a small, dense table. Keep the sparse fallback
    // for imported anatomy with widely separated pieces.
    int x1=-128,y1=-128,z1=-128;
    x0=y0=z0=65535;
    for (const auto &[id,bucket]:patch) {
        if (id>>48) return;
        int x=int(id&65535)-128,y=int((id>>16)&65535)-128,z=int((id>>32)&65535)-128;
        x0=std::min(x,x0);x1=std::max(x,x1);
        y0=std::min(y,y0);y1=std::max(y,y1);
        z0=std::min(z,z0);z1=std::max(z,z1);
    }
    nx=x1-x0+1;ny=y1-y0+1;nz=z1-z0+1;
    int64_t count=int64_t(nx)*ny*nz;
    if (count<=0 || count>1024*1024) return;
    grid.resize(count);
    for (const auto &[id,bucket]:patch) {
        int x=int(id&65535)-128,y=int((id>>16)&65535)-128,z=int((id>>32)&65535)-128;
        grid[(z-z0)*ny*nx+(y-y0)*nx+x-x0]=&bucket;
    }
}

template<bool stamp>
bool WoundMesh::around(Vector3 p,float radius,Run *route) {
    if constexpr (stamp) printing.clear();
    int selected=-1;
    Vector3 weights;
    const uint8_t *mask=live_mask;
    float span=radius+.032f;
    // A barycentric point must be inside the face bounds. Include a small
    // tolerance for rounding when the closest edge lies on the boundary.
    const float narrow=stamp?radius:radius+.0001f;
    float best=radius*radius,bound=narrow*narrow;
    const float guard=bound-best;
    Vector3 margin(span,span,span);
    Vector3 a=((p-margin)*RES).floor();
    Vector3 b=((p+margin)*RES).floor();
#if defined(__SSE2__) && !defined(REAL_T_IS_DOUBLE)
    const __m128 pt[]={_mm_set1_ps(p.x),_mm_set1_ps(p.y),_mm_set1_ps(p.z)};
    const auto outer=_mm_set1_ps(span*span);
#endif
    if (!grid.empty()) {
        a=a.max(Vector3(x0,y0,z0));
        b=b.min(Vector3(x0+nx-1,y0+ny-1,z0+nz-1));
    }
    for (int z=int(a.z);z<=int(b.z);++z) for (int y=int(a.y);y<=int(b.y);++y) {
        auto row=grid.empty()?nullptr:grid.data()+((z-z0)*ny+y-y0)*nx;
        for (int x=int(a.x);x<=int(b.x);++x) {
            const SkinPatch *group;
            if (row) {
                group=row[x-x0];
                if (!group) continue;
            } else {
                auto i=patch.find(address(x,y,z));
                if (i==patch.end()) continue;
                group=&i->second;
            }
            const auto &cell=*group;
            if (p.max(cell.low).min(cell.high).distance_squared_to(p)>bound) continue;
            for (const auto &block:cell.groups) {
                unsigned candidates=0;
#if defined(__SSE2__) && !defined(REAL_T_IS_DOUBLE)
                auto bounds=_mm_setzero_ps(),first=_mm_setzero_ps();
                for (int axis=0;axis<3;++axis) {
                    const auto v=pt[axis];
                    auto delta=_mm_sub_ps(_mm_load_ps(block.point[axis]),v);
                    auto d=_mm_sub_ps(_mm_min_ps(_mm_max_ps(v,_mm_load_ps(block.low[axis])),
                                                  _mm_load_ps(block.high[axis])),v);
                    first=_mm_add_ps(first,_mm_mul_ps(delta,delta));
                    bounds=_mm_add_ps(bounds,_mm_mul_ps(d,d));
                }
                candidates=_mm_movemask_ps(_mm_and_ps(_mm_cmple_ps(first,outer),_mm_cmple_ps(bounds,_mm_set1_ps(bound))));
#else
                for (int i=0;i<4;i++) {
                    Vector3 a,b,c;
                    for (int j=0;j<3;j++) {
                        a[j]=block.point[j][i]; b[j]=block.low[j][i]; c[j]=block.high[j][i];
                    }
                    if (a.distance_squared_to(p)<=span*span && p.clamp(b,c).distance_squared_to(p)<=bound)
                        candidates|=1u<<i;
                }
#endif
                while (candidates) {
                    int lane=FIRST_LANE[candidates];
                    candidates&=candidates-1;
                    int face=block.face[lane];
                    if (face<0) break;
                    const auto &f=cortex[face];
                    if (mask && !mask[f.v[0]] && !mask[f.v[1]] && !mask[f.v[2]]) continue;
                    if (f.zone>=100 && !triangles[f.zone]) continue;
                    if constexpr (stamp) {
                        printing.push_back(face);
                    } else {
                        const auto &v=vertices[f.v[0]];
                        if (route->node.n.dot(v.n)<-.13f) continue;
                        const auto &q=vertices[f.v[1]].p,&r=vertices[f.v[2]].p;
                        Vector3 local=nearest(p,v.p,q,r);
                        float metric=(v.p*local.x+q*local.y+r*local.z).distance_squared_to(p);
                        if (metric>=best) continue;
                        selected=face;
                        weights=local;
                        best=metric;
                        bound=metric+guard;
                    }
                }
            }
        }
    }
    if constexpr (!stamp) {
        if (selected<0) return false;
        route->node=sample(cortex[selected],weights);
    }
    return true;
}

// The intersection of a 3D footprint with each texture island is evaluated
// in the rest pose. Cache barycentric texel samples only on first contact.
void WoundMesh::chart(int id) {
    auto &cache=charts[id];
    cache.first=cache.end=int(samples.size());
    const auto &f=cortex[id];
    const auto &a=vertices[f.v[0]], &b=vertices[f.v[1]], &c=vertices[f.v[2]];
    const Vector2 offset(.5f,.5f);
    Vector2 st=a.uv*MAP_SIZE-offset, sb=b.uv*MAP_SIZE-offset, sc=c.uv*MAP_SIZE-offset;
    auto low=st.min(sb).min(sc),high=st.max(sb).max(sc);
    if (high.x-low.x>272 || high.y-low.y>272) return;
    Vector2 db=sb-st,dc=sc-st;
    float area=db.cross(dc);
    if (std::abs(area)<1.e-6f) return;
    int x0=std::max(0,int(std::floor(low.x))),x1=std::min(MAP_SIZE-1,int(std::ceil(high.x)));
    int y0=std::max(0,int(std::floor(low.y))),y1=std::min(MAP_SIZE-1,int(std::ceil(high.y)));
    float inv=1.f/area;
    for (int j=y0;j<=y1;++j) for (int i=x0;i<=x1;++i) {
        Vector2 rel=Vector2(i,j)-st;
        float m=rel.cross(dc)*inv,n=db.cross(rel)*inv;
        if (m<-.137f || n<-.137f || m+n>1.137f) continue;
        int index=j*MAP_SIZE+i;
        // A negative entry is the narrow gutter beyond the edge. Paint it
        // for texture filtering but never accumulate its volume twice.
        if (m<0.f || n<0.f || m+n>1.f) index=-1-index;
        samples.push_back({a.p+(b.p-a.p)*m+(c.p-a.p)*n,index});
    }
    cache.end=int(samples.size());
}

void WoundMesh::dab(Vector3 p,float radius,float strength,float depth) {
    orbital_contact(p,radius,strength,depth);
    if (!queueing) deposit(p,radius,strength,depth);
    else if (paint_task>=0) remainder.push_back({p,radius,strength,depth});
    else {
        pending.push_back({p,radius,strength,depth});
        if (pending.size()==EARLY_STAMPS) start_paint();
    }
}

void WoundMesh::deposit(Vector3 p,float radius,float strength,float depth) {
    if (stains.empty()) stains.resize(MAP_SIZE*MAP_SIZE);
    if (depth>0.f && depth_um.empty()) depth_um.resize(MAP_SIZE*MAP_SIZE);
    around<true>(p,radius);
    Footprint stamp{p,radius,strength,depth};
    for (int k:printing) {
        const auto &cache=charts[k];
        if (cache.first==-1) chart(k);
        raster(stamp,cache.first,cache.end,active_texels,atlas_changes,wet_count,painted);
    }
}

void WoundMesh::raster(const Footprint &stamp,int j,int end,std::vector<int> &active,
                        std::vector<int> &changes,int &wet_total,bool &dirty) {
    const auto &[p,radius,strength,depth]=stamp;
    float r2=radius*radius;
    auto consume=[&](int sample,int next,int wet) {
        int index=sample>=0?sample:-1-sample;
        if (next>0) {
            auto &h=depth_um[index];
            if (!h) active.push_back(index);
            int value=sample>=0?int(h)+next:std::max(int(h),next);
            h=uint16_t(std::min(65535,value));
            dirty=true;
        }
        auto &pix=stains[index];
        if (wet<=pix) return;
        if (pix==0) ++wet_total;
        pix=uint8_t(std::min(255,wet));
        if (tracking) changes.push_back(index);
        dirty=true;
    };
#if defined(__SSE2__) && !defined(REAL_T_IS_DOUBLE)
    static_assert(sizeof(Texel)==sizeof(__m128));
    for (;j+4<=end;j+=4) {
        __m128 x,y,z,index;
        std::memcpy(&x,&samples[j],16); std::memcpy(&y,&samples[j+1],16);
        std::memcpy(&z,&samples[j+2],16); std::memcpy(&index,&samples[j+3],16);
        _MM_TRANSPOSE4_PS(x,y,z,index);
        auto dx=_mm_sub_ps(x,_mm_set1_ps(p.x)),dy=_mm_sub_ps(y,_mm_set1_ps(p.y)),dz=_mm_sub_ps(z,_mm_set1_ps(p.z));
        auto dist=_mm_add_ps(_mm_add_ps(_mm_mul_ps(dx,dx),_mm_mul_ps(dy,dy)),_mm_mul_ps(dz,dz));
        auto w=_mm_sub_ps(_mm_set1_ps(1.f),_mm_div_ps(dist,_mm_set1_ps(r2)));
        unsigned mask=_mm_movemask_ps(_mm_cmpgt_ps(w,_mm_setzero_ps()));
        if (!mask) continue;
        auto hit=_mm_mul_ps(_mm_mul_ps(w,w),_mm_set1_ps(depth));
        auto fill=_mm_mul_ps(_mm_set1_ps(strength*255.f),_mm_min_ps(_mm_set1_ps(1.f),_mm_mul_ps(w,_mm_set1_ps(1.56f))));
        alignas(16) int next[4],wet[4],ids[4];
        _mm_store_si128(reinterpret_cast<__m128i*>(next),_mm_cvttps_epi32(hit));
        _mm_store_si128(reinterpret_cast<__m128i*>(wet),_mm_cvttps_epi32(fill));
        _mm_store_si128(reinterpret_cast<__m128i*>(ids),_mm_castps_si128(index));
        while (mask) {
            int lane=FIRST_LANE[mask];
            consume(ids[lane],next[lane],wet[lane]);
            mask&=mask-1;
        }
    }
#endif
    for (;j<end;++j) {
        const auto &spot=samples[j];
        float w=1.f-spot.local.distance_squared_to(p)/r2;
        if (w<=0.f) continue;
        consume(spot.index,int(w*w*depth),int(strength*255.f*std::min(1.f,w*1.56f)));
    }
}

// Rows are assigned once in atlas space. Every update of a texel, including
// the gutter outside a UV island, is committed by the same thread in order.
void WoundMesh::partition(const std::vector<Footprint> &stamps) {
    if (stamps.size()<PARALLEL_STAMPS) {
        for (const auto &f:stamps) deposit(f.p,f.radius,f.strength,f.depth);
        return;
    }
    if (stains.empty()) stains.resize(MAP_SIZE*MAP_SIZE);
    auto band=[&](int i) {
        int s=samples[i].index;
        return (s>=0?s:-1-s)/(MAP_SIZE*8);
    };
    for (const auto &f:stamps) {
        if (f.depth>0.f && depth_um.empty()) depth_um.resize(MAP_SIZE*MAP_SIZE);
        around<true>(f.p,f.radius);
        for (int k:printing) {
            const auto &cache=charts[k];
            if (cache.first<0) chart(k);
            int i=cache.first;
            if (i==cache.end) continue;
            int last=band(cache.end-1);
            while (i<cache.end) {
                int row=band(i),end=cache.end;
                if (row!=last) {
                    end=i+1;
                    while (end<cache.end && band(end)==row) ++end;
                }
                stripes[row%STRIPES].spans.push_back({i,end,&f});
                i=end;
            }
        }
    }
    // The scheduling task never waits for a member of its own pool.
    paint_group=WorkerThreadPool::get_singleton()->add_native_group_task([](void *object,uint32_t slot) {
        static_cast<WoundMesh*>(object)->fill_stripe(int(slot));
    },this,STRIPES-1,STRIPES-1,true);
    if (paint_group<0) {
        for (int i=0;i<STRIPES;++i) fill_stripe(i);
        finish_stripes();
    } else fill_stripe(STRIPES-1);
}

void WoundMesh::fill_stripe(int slot) {
    auto &s=stripes[slot];
    for (const auto &span:s.spans)
        raster(*span.stamp,span.first,span.last,s.active,s.changes,s.wet,s.dirty);
}

void WoundMesh::finish_stripes() {
    for (auto &s:stripes) {
        active_texels.insert(active_texels.end(),s.active.begin(),s.active.end());
        atlas_changes.insert(atlas_changes.end(),s.changes.begin(),s.changes.end());
        wet_count+=s.wet;
        painted|=s.dirty;
        s.wet=0;
        s.dirty=false;
        s.spans.clear();
        s.active.clear();
        s.changes.clear();
    }
}

bool WoundMesh::reroute(Run &run,Vector3 aim,float radius) {
    return around<false>(aim,radius,&run);
}

void WoundMesh::seed(const Operation &op) {
    live_mask=live.is_empty()?nullptr:live.ptr();
    outlets.resize(pins.size());
    for (int end=0;end<=(op.through?1:0);++end) {
        const Pin &pin=end?op.exit:op.entry;
        auto at=frame(pin);
        std::vector<int> rim;
        int j=0;
        for (const auto &lip:op.lips) {
            if (int(lip.rear)!=end) continue;
            int k=lip.a;
            if (world[k].distance_squared_to(at.origin)>.38f*.38f) continue;
            rim.push_back(k);
            if (++j%std::max(1,int(op.lips.size()/42))==0) {
                bool bullet=!op.tooth && op.blade==0;
                float width=op.tooth?.023f:(bullet?.011f:.029f)+(bullet?.019f:.037f)*variation(j+op.id*23);
                dab(vertices[k].p,width,(bullet?.358f:.74f)+variation(j+33)*(bullet?.389f:.26f));
            }
        }
        // Uneven radial splits taper across the actual cheek/forehead UV
        // charts. Their width falls to less than a single texel at the tip.
        if (op.blade==0 && !op.tooth && !rim.empty()) {
            int stems=op.energy>1.63f?9:5;
            for (int s=0;s<stems;++s) {
                int salt=s+391*op.id+end*17;
                float a=6.283185f*(s+variation(salt+711)*.77f)/stems;
                auto radial=op.x*std::cos(a)+op.y*std::sin(a);
                Vector3 goal=at.origin+radial*std::max(op.rx,op.ry);
                int k=rim.front();
                float d=1.e7f;
                for (int j:rim) {
                    float test=world[j].distance_squared_to(goal);
                    if (test<d) {k=j;d=test;}
                }
                auto tangent=radial.slide(normal(vertices[k])).normalized();
                auto side=normal(vertices[k]).cross(tangent);
                auto inv=blend(vertices[k]).basis;
                if (std::abs(inv.determinant())<.05f) continue;
                inv=inv.inverse();
                float span=.04f+.107f*variation(salt+113);
                Vector3 start=vertices[k].p;
                for (int j=0;j<20;++j) {
                    float t=j*.05f;
                    auto p=start+inv.xform(tangent*(t*span)+side*(.014f*t*std::sin(12.1f*t+salt)));
                    dab(p,(.0193f-.0143f*t)*(.68f+.64f*variation(salt+41*j)),.72f-t*.53f);
                }
            }
        }
        auto &out=outlets[op.id+end];
        // Store skin samples, not generated vertex indices. The remesher
        // is free to compact its index buffers while this wound still flows.
        const auto existing=contours.find(op.id);
        if (rim.empty() && existing!=contours.end()) {
            for (const auto &lip:existing->second.edges)
                if (int(lip.rear)==end) rim.push_back(lip.a);
        }
        if (rim.empty()) continue;
        for (size_t j=0;j<rim.size();j+=1+rim.size()/94)
            out.lip.push_back(vertices[rim[j]]);
        std::sort(rim.begin(),rim.end(),[&](int a,int b){return world[a].y<world[b].y;});
        // Surface splash fans out onto the nearby cheek or palm. Samples
        // are attached to the exterior in rest space, even across UV islands.
        bool neck=op.zone==4;
        int seeds=op.tooth?11:(op.eye>=0?72:(op.blade==1?19:44));
        for (int i=0;i<seeds;++i) {
            int salt=i+179*op.id+103*end;
            int k=rim[int(float(rim.size()-1)*variation(salt*7+43))];
            float span=op.tooth?.053f:(op.eye>=0?.212f:.137f);
            float a=6.283185f*variation(salt+1031);
            float reach=variation(salt+311);
            Vector3 p=vertices[k].p+Vector3(std::cos(a),std::sin(a),variation(salt+63)-.5f)*span*reach;
            Run splash;
            if (!reroute(splash,p,.037f)) continue;
            float size=variation(salt*11+57);
            dab(splash.node.p,.0033f+size*size*.0137f,.73f+.261f*size);
        }
        const int count=op.tooth?3:(op.eye>=0?10:neck?13:op.blade==2?8:5);
        for (int i=0;i<count;++i) {
            int id=op.id*166+end*611+i;
            float value=variation(id+377);
            int k=rim[i==0?0:int(float(rim.size()-1)*variation(id*5+19)*.64f)];
            if (op.eye>=0 && i<6) {
                // Pick distinct points along the lower rim in the current
                // pose. Liquid often collects on the upturned outer fold.
                Vector3 target=op.origin+op.x*(op.rx*(i-2.5f)*.412f)-Vector3(0,op.ry+.023f,0);
                float best=9999.f;
                for (int t:rim) {
                    float d=world[t].distance_squared_to(target);
                    if (d<best) {k=t;best=d;}
                }
            }
            Run run;
            run.anchor=op.id+end;
            run.node=vertices[k];
            run.life=.428f+value*2.114f+(i==2?.81f:.0f);
            run.width=(op.tooth?.008f:.0128f)*(i==2?1.66f:.21f+.93f*value);
            run.clock=i==0?.0f:-.449f*variation(id+78);
            run.drift=variation(id+8)*2.f-1.f;
            run.slope=.14f+.476f*variation(id+103);
            run.velocity=Vector3(run.drift*.24f,-.21f,value*.08f);
            if (op.eye>=0 && i<6) {
                run.velocity+=op.x*((i-2.5f)*.112f);
                auto down=blend(run.node).basis.inverse().xform(Vector3(0,-.026f,0));
                if (reroute(run,run.node.p+down,.042f)) run.last=blend(run.node).xform(run.node.p);
            }
            run.last=world[k];
            if (neck && i>=5) {
                // Fine satellite runs on either bank, fed when the blade
                // leaves. Start each at a point on the skin, never in air.
                auto t=blend(run.node);
                Vector3 n=normal(run.node);
                Vector3 bank=Vector3(0,1,0).cross(n).normalized();
                float side=i%2==1?-1.f:1.f;
                float reach=.062f+.096f*variation(id+36);
                if (t.basis.determinant()<.02f) continue;
                auto offset=bank*(side*reach)+Vector3(0,-.013f-.054f*value,0);
                if (!reroute(run,run.node.p+t.basis.inverse().xform(offset),.051f)) continue;
                run.last=blend(run.node).xform(run.node.p);
                run.slope=.24f+.677f*value;
                run.velocity=bank*side*.339f+Vector3(0,-.39f,0);
                run.clock=-.063f-.233f*variation(id+57);
                run.drift=side*(.427f+.41f*value);
                run.width=.0048f+.0062f*value;
            }
            if (op.tooth && !reroute(run,run.node.p,.039f)) continue;
            if (!neck || i<5) dab(run.node.p,run.width*1.5f,.96f);
            runs.push_back(run);
        }
    }
    if (runs.size()>62) runs.erase(runs.begin(),runs.end()-62);
}

void WoundMesh::plug(int id,bool closed) {
    if (id>=0 && id<int(clamped.size()) && (id>=int(retired.size()) || !retired[id])) clamped[id]=closed;
}


PackedVector3Array WoundMesh::bleed(const Array &pose,float dt) {
    join_paint();
    PackedVector3Array falls;
    if ((runs.empty() && sheet.empty() && active_texels.empty()) || !bones(pose) || !std::isfinite(dt) || dt<=0) return falls;
    dt=std::min(dt,.0334f);
    live_mask=live.is_empty()?nullptr:live.ptr();
    pending.clear(); remainder.clear();
    queueing=sheet.size()+runs.size()>=24 || (!sheet.empty() && depth_um.empty());
    advance_sheet(dt);
    const Vector3 g(0,-9.81f,0);
    for (int i=int(runs.size())-1;i>=0;--i) {
        auto &r=runs[i];
        Transform3D t=blend(r.node);
        auto p=t.xform(r.node.p);
        if (clamped[r.anchor]) { r.last=p; continue; }
        r.clock+=dt;
        if (r.clock<0.f) {r.last=p;continue;}
        Vector3 u=normal(r.node,t.basis);
        Vector3 base=(p-r.last)/dt;
        auto dv=(base-r.base_velocity).limit_length(.328f);
        r.base_velocity=r.base_velocity.lerp(base,.65f);
        Vector3 tangent=g.slide(u);
        r.velocity+=tangent*dt*.524f-dv.slide(u)*.199f;
        r.velocity+=u.cross(tangent)*(.093f*r.drift*dt);
        r.velocity=(r.velocity.slide(u)*std::exp(-dt*5.48f)).limit_length(r.slope);
        auto old=r.node.p;
        bool detached=t.basis.determinant()<.013f || r.clock>r.life || (r.clock>.137f && u.y<-.61f);
        if (!detached) {
            Vector3 step=t.basis.inverse().xform(r.velocity*dt);
            detached=!reroute(r,old+step,.009f);
        }
        if (detached) {
            falls.push_back(p+u*.012f);
            falls.push_back(base.limit_length(4.62f)+r.velocity+u*.36f);
            runs[i]=runs.back(); runs.pop_back();
            continue;
        }
        float width=r.width*(1.f-.54f*std::min(1.f,r.clock/r.life))*(1.f+.173f*std::sin(r.clock*24.f+r.drift));
        if (r.node.p.distance_squared_to(old)>width*width*1.41f)
            dab(old.lerp(r.node.p,.5f),width,.91f);
        dab(r.node.p,width,.977f);
        r.last=blend(r.node).xform(r.node.p);
    }
    queueing=false;
    // The serial prefix must precede all striped writes. The first side
    // to reach the handoff moves on. The second side either paints the
    // tail in the same worker or schedules it after the first has finished.
    if (paint_task<0) {
        if (!pending.empty()) start_paint();
    } else if (!remainder.empty() && handoff.exchange(true,std::memory_order_acq_rel)) {
        join_paint();
        pending.swap(remainder);
        remainder.clear();
        start_paint();
    }
    return falls;
}

// Start a zero-filled GPU mirror. This also handles a device restart
// after some permanent residue has already been painted.
void WoundMesh::begin_stain_stream() {
    join_paint();
    tracking=true;
    atlas_changes.clear();
    if (stains.empty()) {
        stains.resize(MAP_SIZE*MAP_SIZE);
    } else {
        for (int k=0;k<int(stains.size());++k)
            if (stains[k]) atlas_changes.push_back(k);
    }
    atlas_layer.clear();
    atlas_pixels.resize(int(stains.size()));
    std::memset(atlas_pixels.ptrw(),0,stains.size());
    painted=!atlas_changes.empty() || !active_texels.empty();
}

static uint8_t wet_value(uint8_t stain,uint16_t depth) {
    float h=float(depth);
    float mask=h/(h+1110.f);
    return uint8_t(float(stain)+(255.f-stain)*mask);
}

PackedByteArray WoundMesh::stain_writes() {
    static_assert(MAP_SIZE*MAP_SIZE<=(1<<24));
    join_paint();
    if (!painted || stains.empty()) return {};
    if (!tracking) begin_stain_stream();
    // Exactly one store per changed texel, even if several dabs and
    // catch-up ticks touched it. Wet texels are resolved only at the end.
    auto *dst=atlas_pixels.ptrw();
    const auto *depth=depth_um.empty()?nullptr:depth_um.data();
    PackedByteArray data;
    data.resize(4*(1+atlas_layer.size()+atlas_changes.size()+active_texels.size()));
    auto *words=reinterpret_cast<uint32_t *>(data.ptrw());
    uint32_t count=0;
    auto write=[&](int k,uint8_t v) {
        if (dst[k]==v) return;
        dst[k]=v;
        words[++count]=uint32_t(k)|(uint32_t(v)<<24);
    };
    for (int k:atlas_layer) if (!depth[k]) write(k,stains[k]);
    for (int k:atlas_changes) if (!depth || !depth[k]) write(k,stains[k]);
    for (int k:active_texels) write(k,wet_value(stains[k],depth[k]));
    atlas_layer=active_texels;
    atlas_changes.clear();
    painted=false;
    if (!count) return {};
    words[0]=count;
    data.resize(4*(1+count));
    return data;
}

PackedByteArray WoundMesh::stain_snapshot() {
    // GPU upload failed or was cancelled. The CPU mirror includes even
    // the last in-flight packet. Never read the texture back to recover.
    take_stain();
    return atlas_pixels;
}

PackedByteArray WoundMesh::take_stain() {
    join_paint();
    if (!painted || stains.empty()) return {};
    // Restore only the last *displayed* layer. Several physics ticks may
    // have elapsed since then, accumulating permanent residue under it.
    if (atlas_pixels.is_empty()) {
        tracking=true;
        atlas_pixels.resize(int(stains.size()));
        std::memcpy(atlas_pixels.ptrw(),stains.data(),stains.size());
    }
    auto *dst=atlas_pixels.ptrw();
    for (int k:atlas_layer) dst[k]=stains[k];
    for (int k:atlas_changes) dst[k]=stains[k];
    atlas_changes.clear();
    for (int k:active_texels) dst[k]=wet_value(stains[k],depth_um[k]);
    atlas_layer=active_texels;
    painted=false;
    return atlas_pixels;
}
}
