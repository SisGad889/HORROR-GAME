#include "wounds.hpp"
#include <algorithm>
#include <godot_cpp/classes/worker_thread_pool.hpp>
#include <unordered_map>

namespace viscera {
namespace {
constexpr float TAU_F=6.28318530718f;
constexpr float EPS=.000001f;

// The split skin keeps exactly the exterior bone weights. Inside the
// wound, successive layers recoil by different distances along the grain.
float cross_grain(float a,int seed) {
    return std::sin(a*11.f-seed*1.16f)*.38f+std::sin(a*17.f+seed*2.35f)*.31f+
           std::cos(a*7.f-seed*.45f)*.31f;
}

float phase(float a,int i) {
    return std::sin(a*5.f+i*.913f)*.41f+std::sin(a*9.f-i*2.39f)*.29f+
           std::cos(a*3.f+i*1.72f)*.3f;
}

Vector3 across(Vector3 axis,Vector3 direction) {
    Vector3 right=axis.slide(direction);
    if (right.length_squared()<.0001f) {
        right=Vector3(0,1,0).cross(direction);
        if (right.length_squared()<.0001f) right=Vector3(1,0,0).cross(direction);
    }
    return right.normalized();
}

struct Seam {
    int a,b;
    bool operator==(const Seam &s) const {return a==s.a && b==s.b;}
};
struct SeamHash {
    size_t operator()(const Seam &s) const {return (uint64_t(uint32_t(s.a))<<32) ^ uint32_t(s.b);}
};
}

Vector3 WoundMesh::Operation::local(Vector3 p) const {
    Vector3 v=p-origin;
    return {x.dot(v),y.dot(v),path.dot(v)};
}
Vector3 WoundMesh::Operation::global(Vector3 p) const {return origin+x*p.x+y*p.y+path*p.z;}

// Clip in a perturbed cross section. The same function is used for
// both ends of a shared edge, including where two shots meet.
Vector3 WoundMesh::Operation::contour(Vector3 p) const {
    if (blade || tooth || eye>=0) return p;
    float u=p.x/rx, v=p.y/ry;
    float r2=u*u+v*v;
    if (r2<.079f || r2>4.f) return p;
    float angle=std::atan2(v,u);
    float shard=cross_grain(angle,id+1)*.52f+.794f*phase(angle,id+17);
    float shear=.044f*std::sin(p.z*39.f+3.f*angle+id*.43f);
    float notch=std::clamp(.126f*shard+shear,-.145f,.158f);
    float t=std::min(1.f,(4.f-r2)*.581f);
    return {p.x*(1.f-t*notch),p.y*(1.f-t*notch),p.z};
}

bool WoundMesh::open(Operation &op,const Hit &hit,Vector3 direction,Vector3 edge,float energy) {
    op.entry.node=hit_vertex(hit);
    op.zone=cells[hit.cell].faces[hit.face].zone;
    if (cells[hit.cell].material==CAVITY && op.zone!=4) op.zone=zones[op.entry.node.dominant()];
    // An orbital socket or an empty root can still be hit, but the
    // removed eye and crown cannot be destroyed twice.
    if (cells[hit.cell].material==CAVITY && op.zone>=50) op.zone=1;
    if (op.zone>=100) op.tooth=op.zone;
    if (op.zone==50 || op.zone==51) op.eye=op.zone-50;
    op.origin=hit.point;
    op.path=direction.normalized();
    op.id=int(pins.size());
    op.energy=std::clamp(energy,.32f,op.blade?2.f:4.15f);
    const float energy_factor=std::sqrt(op.energy);
    op.front=-.082f*energy_factor;
    op.rx=.075f*energy_factor;
    op.ry=.067f*energy_factor;
    op.depth=.208f*energy_factor;
    if (!op.blade && op.energy>1.63f) {
        op.rx*=1.108f;
        op.ry*=1.072f;
    }
    op.entry.zone=op.zone;
    if (op.eye>=0) {
        int skull=primary(1);
        if (skull<0) return false;
        Vector3 forward=transforms[skull].basis.get_column(2).normalized();
        edge=transforms[skull].basis.get_column(0);
        op.path=-forward;
        Vector3 center=center_of(op.zone);
        op.origin=center+forward*.097f;
        float orbital=op.energy>1.63f?1.39f:1.f;
        op.rx=.106f*orbital; op.ry=.083f*orbital; op.depth=.184f*orbital; op.front=-.054f;
        // Anchor the orbit on the skull. The ocular transform keeps
        // rotating at the time of the hit and must never carry the wound.
        Vertex v;
        v.bone[0]=skull;
        v.weight[0]=1.f;
        op.entry.node=projected(v,op.origin-transforms[skull].basis.get_column(1)*.039f,forward);
    } else if (op.tooth) {
        Vector3 center=center_of(op.zone);
        auto &base=transforms[op.entry.node.dominant()].basis;
        float sign=op.zone<117?1.f:-1.f;
        op.path=base.xform(Vector3(0,sign,-.56f)).normalized();
        edge=base.get_column(0);
        op.origin=center+op.path*.013f;
        op.rx=.025f; op.ry=.019f; op.depth=.038f;
        op.entry.node=projected(op.entry.node,op.origin,-op.path);
    } else {
        const float cosine=-op.path.dot(hit.normal);
        if (op.blade==1) {
            op.rx=.063f*energy_factor; op.ry=.022f; op.front=-.058f;
            op.depth=.147f*energy_factor;
        } else if (op.blade==2) {
            op.rx=.183f*energy_factor; op.ry=.033f*energy_factor;
            op.path=(-hit.normal*.89f+op.path*.11f).normalized();
            op.depth=.082f*energy_factor;
            op.front=-.081f;
        }
        // Measure the far side along the actual line before shortening
        // the cut. If only empty space follows, the shot ends in a blind pit.
        auto rear=trace(hit.point,op.path,.86f,.004f,true);
        const float chord=rear.distance;
        const float reach=(op.blade==1?.132f:.353f)*energy_factor;
        if (rear.cell>=0 && op.blade!=2 && chord<reach && cosine>.075f &&
                cells[rear.cell].material==FLESH && cells[rear.cell].faces[rear.face].zone<100) {
            op.through=true;
            op.depth=chord;
            op.exit.node=hit_vertex(rear);
            op.exit.zone=cells[rear.cell].faces[rear.face].zone;
            op.front=-std::min(.062f,chord*.43f);
        } else {
            if (rear.cell>=0) op.depth=std::min(op.depth,chord*.71f);
            if (cosine<.44f && op.blade!=2 && cosine>=0.f)
                op.path=(op.path-hit.normal*(.49f-cosine)).normalized();
        }
        if (op.zone>=30 && op.zone<=35 && !op.blade) {
            op.rx*=.68f; op.ry*=.637f;
        }
    }
    if (cells[hit.cell].material==CAVITY) reopen(op,hit);
    op.x=across(edge,op.path);
    op.y=op.path.cross(op.x).normalized();
    op.back=op.through?op.depth-op.front:std::max(.015f,op.depth*.85f);
    auto orient=[&](Pin &p,Vector3 outward) {
        Basis basis=blend(p.node).basis;
        if (basis.determinant()<.0001f) basis=transforms[p.node.dominant()].basis;
        Vector3 x=across(op.x,outward);
        p.axes=basis.orthonormalized().transposed()*Basis(x,outward.cross(x),outward);
    };
    orient(op.entry,-op.path);
    if (op.through) orient(op.exit,op.path);
    op.planes.emplace_back(Vector3(0,0,-1),-op.front);
    op.planes.emplace_back(Vector3(0,0,1),op.back);
    for (int i=0;i<16;++i) {
        float a=float(i)*TAU_F/16.f;
        float broken=op.eye>=0?.195f:(.146f+.021f*op.blade);
        float radius=.978f+broken*phase(a,op.id+1);
        Vector3 n(std::cos(a)/op.rx,std::sin(a)/op.ry,0);
        op.planes.emplace_back(n.normalized(),radius/n.length());
    }
    return true;
}

void WoundMesh::trim(Operation &op,Cell &tile) {
    if (tile.faces.empty() || tile.material==CAVITY) return;
    if (tile.material==EYE || (tile.material==LID && op.lost)) {
        int which=tile.faces.front().zone%10;
        if (op.lost&(1<<which)) {
            op.removed+=int(tile.faces.size());
            tile.faces.clear(); tile.dirty=tile.recount=tile.regroup=true;
        }
        return;
    }
    if (op.tooth && tile.faces.front().zone<100) return;
    if (tile.material==LID && op.eye>=0 && tile.faces.front().zone!=60+op.eye) return;
    float support=std::max(op.rx,op.ry)*1.61f;
    auto lo=op.global(Vector3(0,0,op.front));
    auto hi=op.global(Vector3(0,0,op.back));
    if (!op.tooth && !tile.bounds.intersects(AABB(lo.min(hi),(hi-lo).abs()).grow(support))) return;
    std::vector<Face> retained;
    const int prior=op.removed;
    Polygon outside[18];
    // Adjacent faces reuse the same perturbed position and signed plane
    // distances. Keep split vertex order and all epsilon tests unchanged.
    struct Point { int vertex; Vector3 shape; float distance[18]; };
    std::vector<Point> samples;
    size_t unchanged=0;
    Region *changed=nullptr;
    auto remove=[&](size_t i) {
        if (unchanged==0) retained.reserve(tile.faces.size()+64);
        retained.insert(retained.end(),tile.faces.begin()+unchanged,tile.faces.begin()+i);
        changed=tile.remove(int(i));
        unchanged=i+1;
    };
    const auto padding=(op.x.abs()*op.rx+op.y.abs()*op.ry)*1.61f;
    const AABB reach(lo.min(hi)-padding,(hi-lo).abs()+padding*2.f);
    for (size_t i=0;i<tile.faces.size();++i) {
        if (!op.tooth && i%BLOCK==0 && !tile.blocks[i/BLOCK].bounds.intersects(reach)) {
            i+=BLOCK-1;
            continue;
        }
        const Face &f=tile.faces[i];
        if (op.tooth) {
            if (f.zone==op.zone) {
                remove(i);
                op.chips.push_back(f);
                for (int k:f.v) if (k<flesh_count) --incidence[k];
                op.removed++;
            }
            continue;
        }
        if (f.zone>=100 && f.wound<0) continue;
        Vector3 points[3];
        for (int j=0;j<3;++j) points[j]=op.local(world[f.v[j]]);
        Vector3 low=points[0].min(points[1]).min(points[2]);
        Vector3 high=points[0].max(points[1]).max(points[2]);
        if (low.x>op.rx*1.61f || high.x<-op.rx*1.61f ||
            low.y>op.ry*1.61f || high.y<-op.ry*1.61f ||
            low.z>op.back || high.z<op.front) {
            continue;
        }
        // Split a triangle in its own barycentric space. Each discarded
        // half plane contributes a convex polygon of the original surface.
        // Wait until we know the cut intersects before emitting anything.
        int ids[3];
        for (int j=0;j<3;++j) {
            int k=f.v[j];
            if (remap[k]<0) {
                if (samples.empty()) samples.reserve(256);
                remap[k]=int(samples.size());
                auto &v=samples.emplace_back();
                v.vertex=k;
                v.shape=op.contour(points[j]);
                int i=0;
                for (const auto &plane:op.planes) v.distance[i++]=plane.distance_to(v.shape);
            }
            ids[j]=remap[k];
            points[j]=samples[ids[j]].shape;
        }
        Polygon inside;
        inside.add({1,0,0}); inside.add({0,1,0}); inside.add({0,0,1});
        int exterior=0;
        for (int n=0;n<int(op.planes.size());++n) {
            Vector3 dist(samples[ids[0]].distance[n],samples[ids[1]].distance[n],samples[ids[2]].distance[n]);
            if (dist[dist.max_axis_index()]<=EPS) continue;
            if (dist[dist.min_axis_index()]>=-EPS) { inside.count=0; break; }
            Polygon keep,discard;
            Vector3 a=inside.bary[inside.count-1];
            float da=dist.dot(a);
            for (int k=0;k<inside.count;++k) {
                Vector3 b=inside.bary[k];
                float db=dist.dot(b);
                if ((da<-EPS && db>EPS) || (da>EPS && db<-EPS)) {
                    Vector3 middle=a.lerp(b,da/(da-db));
                    keep.add(middle); discard.add(middle);
                }
                if (db<=EPS) keep.add(b);
                if (db>=-EPS) discard.add(b);
                a=b; da=db;
            }
            inside=keep;
            if (inside.count<3) break;
            if (discard.count>=3) outside[exterior++]=discard;
        }
        if (inside.count<3) {
            continue;
        }
        remove(i);
        ++op.removed;
        if (tile.material==FLESH) for (int k:f.v) if (k<flesh_count) --incidence[k];
        if (exterior>0) ++op.split;
        // Vertices on both sides of the cut share bone weights and UV.
        // Re-use each split point within a triangle, even on a UV seam.
        Vector3 weights[56];
        int cache[56],used=0;
        auto get=[&](Vector3 b) {
            for (int i=0;i<3;i++) if (b[i]>.999999f) return f.v[i];
            for (int i=0;i<used;i++) if (b.distance_squared_to(weights[i])<1.e-12f) return cache[i];
            auto p=world[f.v[0]]*b.x+world[f.v[1]]*b.y+world[f.v[2]]*b.z;
            int id=add_vertex(projected(sample(f,b),p,{}),p);
            tile.rest_min=tile.rest_min.min(vertices[id].p);
            tile.rest_max=tile.rest_max.max(vertices[id].p);
            if (used<56) {weights[used]=b; cache[used++]=id;}
            return id;
        };
        for (int j=0;j<exterior;++j) {
            const auto &poly=outside[j];
            int a=get(poly.bary[0]), b=get(poly.bary[1]);
            for (int i=2;i<poly.count;i++) {
                int c=get(poly.bary[i]);
                if ((world[b]-world[a]).cross(world[c]-world[a]).length_squared()>1.e-21f) {
                    retained.push_back({{a,b,c},f.zone,f.wound});
                    if (changed) ++changed->change;
                    if (tile.material==FLESH) for (int k:{a,b,c}) if (k<flesh_count) ++incidence[k];
                }
                b=c;
            }
        }
        // Keep the cut-away side of the very same polygon. Its skin is
        // later peeled into rigid pieces, retaining the original UV islands.
        if (tile.material==FLESH && !op.tooth) {
            int a=get(inside.bary[0]),b=get(inside.bary[1]);
            for (int j=2;j<inside.count;++j) {
                int c=get(inside.bary[j]);
                if ((world[b]-world[a]).cross(world[c]-world[a]).length_squared()>1.e-19f)
                    op.harvest.push_back({{a,b,c},f.zone,-1});
                b=c;
            }
        }
        // Only a boundary on the swept tool volume belongs to the new
        // hole. Old open wounds or the free edge of a lid must stay open.
        if (tile.material==LID && op.eye>=0) continue;
        for (int j=0;j<inside.count;++j) {
            int k=(j+1)%inside.count;
            Vector3 a=inside.bary[j], b=inside.bary[k];
            Vector3 u=points[0]*a.x+points[1]*a.y+points[2]*a.z;
            Vector3 v=points[0]*b.x+points[1]*b.y+points[2]*b.z;
            if (u.distance_squared_to(v)<1.e-12f) continue;
            for (const auto &plane:op.planes) {
                if (std::abs(plane.distance_to(u))<3.e-6f && std::abs(plane.distance_to(v))<3.e-6f) {
                    op.lips.push_back({get(a),get(b),op.through && u.z+v.z>op.depth});
                    break;
                }
            }
        }
    }
    for (const auto &v:samples) remap[v.vertex]=-1;
    if (op.removed>prior) {
        retained.insert(retained.end(),tile.faces.begin()+unchanged,tile.faces.end());
        tile.faces=std::move(retained);
        tile.relocate();
        tile.dirty=tile.recount=tile.regroup=true;
    }
}


void WoundMesh::cut(Operation &op) {
    orbital(op);
    for (auto &tile:cells) trim(op,tile);
    if (!op.tooth) return;
    // UVs split a few of the crowns across multiple islands. Pair edges
    // using welded rest positions so only the gum line forms a socket.
    std::unordered_map<uint64_t,int> welded;
    std::unordered_map<Seam,Lip,SeamHash> border;
    auto match=[&](int k) {
        const auto &p=vertices[k].p;
        auto quant=[](float f){return uint64_t(int(std::round(f*100000.f))+524288);};
        uint64_t key=quant(p.x)|(quant(p.y)<<21)|(quant(p.z)<<42);
        return welded.emplace(key,k).first->second;
    };
    for (const auto &f:op.chips) for (int k=0;k<3;++k) {
        int a=f.v[k],b=f.v[(k+1)%3];
        int i=match(a),j=match(b);
        if (i==j) continue;
        Seam key{std::min(i,j),std::max(i,j)};
        if (!border.erase(key)) border.emplace(key,Lip{a,b,false});
    }
    Vector3 start;
    for (const auto &pair:border) {
        const auto &e=pair.second;
        op.lips.push_back(e);
        start+=world[e.a]+world[e.b];
    }
    if (!border.empty()) {
        op.origin=start/(2.f*float(border.size()));
        op.entry.node=projected(op.entry.node,op.origin,-op.path);
    }
}

int WoundMesh::place(const Operation &op,const Vector3 &p,const Vector3 &n,float az,float depth,float tissue) {
    Vector3 q=op.local(p);
    const auto &base=(op.through && q.z>op.depth*.5005f)?op.exit:op.entry;
    Vertex v=projected(base.node,p,n);
    v.uv={std::cos(az),std::sin(az)};
    v.uv2=Vector2(q.x,q.y);
    v.color=Color(depth,tissue,.5f+phase(az,op.id+1)*.49f,1);
    return add_vertex(v,p);
}

void WoundMesh::seal(Operation &op) {
    if (op.lips.empty()) return;
    auto &tile=cells[cavity];
    tile.dirty=true;
    const int N=32;
    int seam[N]={};
    int bottom=-1;
    auto triangle=[&](int a,int b,int c) {
        if (a==b || b==c || c==a) return;
        auto n=(world[c]-world[a]).cross(world[b]-world[a]);
        if (n.length_squared()<=1.e-19f) return;
        if (n.dot(normal(vertices[a])+normal(vertices[b])+normal(vertices[c]))<0.f) std::swap(b,c);
        tile.faces.push_back({{a,b,c},op.zone,op.id});
    };
    if (op.through) {
        // Both apertures terminate on one open ring, including when the
        // skin meshes on opposite sides have different tessellation.
        for (int i=0;i<N;i++) {
            float a=TAU_F*float(i)/N;
            float radius=.378f+.061f*phase(a,op.id+1);
            Vector3 p=op.global({op.rx*std::cos(a)*radius,op.ry*std::sin(a)*radius,op.depth*.5f});
            Vector3 n=(-op.x*std::cos(a)*op.ry-op.y*std::sin(a)*op.rx).normalized();
            seam[i]=place(op,p,n,a,.91f,.33f);
        }
    } else {
        bottom=place(op,op.global({.168f*op.rx,-.109f*op.ry,op.depth}),-op.path,0,1,.03f);
    }
    struct Row {int outer,split,stratum,deep,mid,flap;float opening;};
    std::unordered_map<int,Row> rows;
    auto make=[&](int rim,bool rear)->Row {
        auto it=rows.find(rim);
        if (it!=rows.end()) return it->second;
        auto p=world[rim];
        Vector3 u=op.local(p);
        float a=std::atan2(u.y/op.ry,u.x/op.rx);
        int spoke=(int(std::round(a*N/TAU_F))+N)%N;
        float tear=phase(a,op.id+1);
        Vector3 inward=(-op.x*std::cos(a)*op.ry-op.y*std::sin(a)*op.rx).normalized();
        Vector3 forward=rear?-op.path:op.path;
        Vector3 n=(inward*.51f-forward).normalized();
        // Copy the exact four exterior weights at the edge for a watertight
        // join in motion. The cavity underneath moves with the deep tissue.
        Vertex v=projected(vertices[rim],p,n);
        v.uv={std::cos(a),std::sin(a)}; v.uv2={u.x,u.y};
        v.color=Color(.0,.63f+.31f*tear,.5f+.49f*tear,1);
        int outer=add_vertex(v,p);
        float end=op.through?.5f*op.depth:op.depth;
        float span=end-u.z;
        float rip=cross_grain(a,op.id+7);
        float fibre=cross_grain(a+.073f,op.id+1);
        Vector3 lateral=op.path.cross(inward);
        float spread=op.eye>=0?1.f:(op.tooth?.34f:(op.blade?.44f:(op.energy>1.63f?1.56f:1.04f)));
        float thickness=std::min(.027f*spread,.236f*std::abs(span));
        float radius=.893f+.129f*tear+.121f*rip;
        float lift=thickness*(.25f+tear*.46f+rip*.66f);
        auto lip=op.global({u.x*radius,u.y*radius,u.z+span*.053f})-forward*lift+
                 lateral*(rip*.36f*thickness);
        int split=place(op,lip,(inward-forward*(.24f+.73f*fibre)+lateral*(.67f*rip)).normalized(),
                        a,.088f+.062f*fibre,.55f+.31f*tear);
        float undercut=.817f+.141f*rip-.113f*tear;
        auto raw=op.global({u.x*undercut,u.y*undercut,u.z+span*(.228f+.116f*fibre)})+
                 lateral*thickness*(.28f+.47f*fibre);
        int stratum=place(op,raw,(inward-forward*(.274f+rip)+lateral*(.58f*fibre)).normalized(),
                          a,.271f+.12f*rip,.71f+.26f*fibre);
        float waist=(op.through?.663f:.524f)+tear*.158f+.128f*fibre;
        Vector3 deep=op.global({u.x*waist+.071f*op.rx,u.y*waist,u.z+span*(.551f+.179f*tear+.097f*fibre)});
        int inner=place(op,deep,(inward-forward*.453f+lateral*(.727f*fibre)).normalized(),
                        a,.639f+.18f*fibre,.348f+.207f*tear);
        // Interpolate skinning down the cavity wall. A crease can lie
        // between a moving cheek and a shoulder. If the entire wall follows
        // its centre, a dry triangle emerges as the head turns.
        if (op.eye<0 && !op.tooth) {
            int core=op.through?seam[spoke]:bottom;
            Face guide{{rim,core,core},op.zone,op.id};
            auto bind_wall=[&](int index,float fraction) {
                auto &w=vertices[index];
                auto shape=sample(guide,Vector3(1.f-fraction,fraction,0));
                auto aligned=projected(shape,world[index],normal(w));
                aligned.color=w.color;
                aligned.uv=w.uv; aligned.uv2=w.uv2;
                w=aligned;
            };
            bind_wall(split,.028f);
            bind_wall(stratum,.206f);
            bind_wall(inner,.638f);
        }
        int flap=-1;
        float opening=0;
        if (op.eye>=0 && u.z<op.depth*.76f) {
            // Short, broken shreds of the outer coat lie against the inside
            // of the orbit. Only the torn edge is pale under the blood.
            opening=.35f*std::cos(a*3.f+.79f*op.id)+.38f*tear+.27f*rip;
            if (opening>-.254f) {
                Vector3 curled=lip+inward*(.019f+opening*.041f)+forward*(.017f-.022f*fibre)
                              +lateral*(.009f*rip)+Vector3(0,-.011f-.01f*rip,0);
                flap=place(op,curled,(inward*.4f-forward+lateral*.74f*rip).normalized(),
                           a,.13f+.19f*fibre,.58f+.39f*tear);
                vertices[flap].color.a=.176f+std::min(.81f,std::abs(fibre+.18f)*1.14f);
            }
        }
        if (op.eye<0 && !op.tooth && op.blade!=1 && std::abs(span)>.024f) {
            // Fibres tear in groups, leaving irregular free tips raised over
            // the lip. The back is weighted along with the surrounding skin.
            opening=.51f*std::cos(a*7.f+.79f*op.id)+.39f*tear+.22f*rip;
            if (opening>-.068f) {
                Vector3 curled=lip+inward*(thickness*(.17f+opening*.61f))-
                      forward*(thickness*(.37f+.53f*rip+.2f*tear))+lateral*(thickness*.46f*fibre);
                Vertex fringe=projected(vertices[split],curled,(inward*.4f-forward+lateral*.74f*rip).normalized());
                fringe.color=Color(.088f+.062f*fibre,.74f+.22f*tear,.64f+.31f*rip,.697f+.189f*tear);
                flap=add_vertex(fringe,curled);
            }
        }
        Row row{outer,split,stratum,inner,spoke,flap,opening};
        rows[rim]=row;
        return row;
    };
    for (const auto &lip:op.lips) {
        auto a=make(lip.a,lip.rear);
        auto b=make(lip.b,lip.rear);
        triangle(a.outer,b.outer,a.split);
        triangle(b.outer,b.split,a.split);
        triangle(a.split,b.split,a.stratum);
        triangle(b.split,b.stratum,a.stratum);
        triangle(a.stratum,b.stratum,a.deep);
        triangle(b.stratum,b.deep,a.deep);
        if (a.flap>=0 && b.flap>=0 && world[a.flap].distance_squared_to(world[b.flap])<.00178f) {
            triangle(a.split,b.split,a.flap);
            triangle(b.split,b.flap,a.flap);
        } else if (a.flap>=0 && a.opening>.17f) triangle(a.split,b.split,a.flap);
        else if (b.flap>=0 && b.opening>.17f) triangle(a.split,b.split,b.flap);
        if (op.through) {
            triangle(a.deep,b.deep,seam[b.mid]);
            int step=(b.mid-a.mid+N)%N<N/2?1:-1;
            for (int s=a.mid;s!=b.mid;s=(s+step+N)%N)
                triangle(a.deep,seam[s],seam[(s+step+N)%N]);
        } else triangle(a.deep,b.deep,bottom);
    }
}

Dictionary WoundMesh::strike(const Array &pose,Vector3 from,Vector3 direction,float limit,int method,float energy,Vector3 cutting_edge) {
    return impact(pose,from,direction,limit,method,energy,cutting_edge,{});
}

Dictionary WoundMesh::shoot(const Array &pose,Vector3 from,Vector3 direction,float limit,float energy,
                           Vector3 edge,const Callable &release) {
    return impact(pose,from,direction,limit,0,energy,edge,release);
}

Dictionary WoundMesh::impact(const Array &pose,Vector3 from,Vector3 direction,float limit,int method,float energy,
                             Vector3 cutting_edge,const Callable &release) {
    if (method<0 || method>2 || !std::isfinite(energy) || energy<=0 ||
        !std::isfinite(limit) || limit<=0 || !cutting_edge.is_finite() || !update(pose)) return {};
    Hit hit=trace(from,direction,limit);
    if (hit.cell<0) return {};
    join_paint();
    auto result=describe(hit);
    Operation op;
    op.blade=method;
    op.path=direction.normalized();
    if (!open(op,hit,direction,cutting_edge,energy)) return {};
    result["zone"]=op.zone;
    int before=total;
    cut(op);
    if (op.removed==0 && op.reopen<0) return {};
    int old_eyes=eyes;
    eyes|=op.lost;
    Batch batch;
    pieces(op,batch);
    Opening job;
    join(op,job);
    if (op.through) result["exit_pose"]=frame(op.exit);
    separate(op,result,job);
    result["chunks"]=Array();
    double surface=0;
    for (const auto &f:op.harvest) {
        const auto &a=world[f.v[0]], &b=world[f.v[1]], &c=world[f.v[2]];
        surface+=(b-a).cross(c-a).length()*.5f;
    }
    result["torn_area"]=surface;
    result["bone_hit"]=(op.zone==1 || op.zone==2 || op.zone==4 || op.tooth) && op.depth>.091f;
    pins.push_back(op.entry);
    if (op.through) pins.push_back(op.exit);
    clamped.resize(pins.size(),0);
    result["entry"]=frame(op.entry);
    result["anchor"]=op.id;
    result["exit"]=op.through?op.id+1:-1;
    result["through"]=op.through;
    result["channel"]=op.depth;
    result["method"]=method;
    result["eyes"]=eyes&~old_eyes;
    result["eye"]=op.eye>=0?op.eye:((op.lost&2)?1:((op.lost&1)?0:-1));
    result["tooth"]=op.tooth;
    result["removed"]=op.removed; result["joined"]=op.overlaps;
    result["split"]=op.split;
    result["border"]=int(op.lips.size());
    result["total"]=total;
    result["before"]=before;
    result["radius"]=Vector2(op.rx,op.ry);
    result["direction"]=op.path;

    // Wound paint and the socket use independent data. Launch the rigid
    // fragments in the same physics tick while the surface is being built.
    // The final report is published only after both jobs have completed.
    const bool early=release.is_valid() && op.chips.empty();
    if (early) {
        auto anchors=follow(pose);
        auto *pool=WorkerThreadPool::get_singleton();
        auto run=[&]{seed(op);};
        auto task=pool?pool->add_native_task([](void *data){
            (*static_cast<decltype(run)*>(data))();
        },&run,true):-1;
        if (task<0) run();
        result["chunks"]=collect(batch);
        release.call(result,anchors);
        if (task>=0) pool->wait_for_task_completion(task);
    } else seed(op);
    publish_opening(job,&cells[cavity].faces);
    operations++;
    revision++;
    census();
    result["total"]=total;
    if (!op.chips.empty()) {
        Vector3 center;
        for (const auto &f:op.chips) for (int k:f.v) center+=world[k];
        center/=float(3*op.chips.size());
        result["center"]=center;
        // Seal the detached root before its rigid body starts tumbling.
        int root=add_vertex(projected(op.entry.node,op.origin+op.path*.017f,op.path),op.origin+op.path*.017f);
        for (const auto &e:op.lips) op.chips.push_back({{e.b,e.a,root},op.zone,-1});
        result["fragment"]=mesh_data(op.chips,true,center);
    }
    if ((operations&7)==0 || vertices.size()>size_t(skin_count)+64000U) compact();
    if (!early) {
        result["chunks"]=collect(batch);
        if (release.is_valid()) release.call(result,follow(pose));
    }
    return result;
}
}

