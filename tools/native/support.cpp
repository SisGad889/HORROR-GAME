#include "wounds.hpp"
#include <algorithm>
#include <limits>

namespace viscera {
namespace {
constexpr float TAU_F=6.28318530718f;
Vector3 tangent(const Vector3 &axis) {
    return (std::abs(axis.y)<.82f?Vector3(0,1,0):Vector3(1,0,0)).cross(axis).normalized();
}
uint64_t welded(Vector3 p) {
    auto q=[](float f){return uint64_t(int(std::round(f*50000.f))+524288);};
    return q(p.x)|(q(p.y)<<21)|(q(p.z)<<42);
}
int load(uint64_t w) {
    int n=0;
    while (w) { w&=(w-1); ++n; }
    return n;
}
}

bool WoundMesh::crown(const Vertex &v) const {
    int b=v.dominant();
    return roles[b].arm<0 && v.p.y>1.47f && v.p.z+.9f*(v.p.y-1.20f)>.53f &&
            std::abs(v.p.x-.02f)<.87f && zones[b]!=2 && zones[b]!=3;
}

bool WoundMesh::set_skeleton(const PackedVector3Array &rest,const PackedStringArray &names) {
    if (names.size()!=int(map.size()) || !flesh_count || operations) return false;
    for (int k:map) if (k<0 || k>=rest.size() || !rest[k].is_finite()) return false;
    roles.assign(map.size(),{});
    branches.clear();
    seam_ids.resize(flesh_count);
    area_bind.assign(map.size(),0);
    lost_bind.assign(map.size(),0);
    skull_area=0;
    loss={};
    std::array<std::array<std::vector<int>,8>,6> chains;
    std::array<int,6> palms{};
    int neck=-1,jaw=-1;
    for (int b=0;b<names.size();++b) {
        auto &r=roles[b];
        r.joint=rest[map[b]];
        String name=names[b];
        if (name=="Neck") neck=b;
        if (name=="Jaw") jaw=b;
        if (!name.begins_with("A") || name.length()<4 || name[2]!='_') continue;
        int a=int(name[1])-'0';
        if (a<0 || a>=6) continue;
        r.arm=a;
        if (name.ends_with("Palm")) { palms[a]=b; r.palm=true; continue; }
        if (name.ends_with("Roll")) continue;
        if (name[3]=='D' && name.length()>=7) {
            r.digit=int(name[4])-'0';
            if (r.digit<0 || r.digit>=7) return false;
        }
        r.link=int(name[name.length()-1])-'0';
        if (r.link<0 || r.link>7) return false;
        chains[a][r.digit+1].push_back(b);
    }
    std::unordered_map<uint64_t,int> unique;
    unique.reserve(flesh_count);
    skin_bins.clear();
    std::array<std::array<std::vector<int>,8>,6> cloud;
    for (int i=0;i<flesh_count;i++) {
        const auto &v=vertices[i];
        seam_ids[i]=unique.emplace(welded(v.p),i).first->second;
        auto p=(v.p*8.f).floor();
        skin_bins[bin(int(p.x),int(p.y),int(p.z))].push_back(i);
        const auto &r=roles[v.dominant()];
        if (r.arm>=0 && seam_ids[i]==i) cloud[r.arm][r.digit+1].push_back(i);
    }
    // Every newly split face stays in its original tile. Shared rest
    // positions across tiles can therefore be identified once, at bind.
    shared_seam.assign(flesh_count,0);
    component.assign(vertices.size(),-1);
    std::vector<int> owner(flesh_count,-1);
    for (int c=0;c<cell_count();++c) {
        auto &tile=cells[c];
        if (tile.material!=FLESH) continue;
        if (tile.faces.empty()) continue;
        tile.rest_min=tile.rest_max=vertices[tile.faces.front().v[0]].p;
        for (const auto &f:tile.faces) for (int k:f.v) {
            tile.rest_min=tile.rest_min.min(vertices[k].p);
            tile.rest_max=tile.rest_max.max(vertices[k].p);
            int id=seam_ids[k];
            if (owner[id]!=-1 && owner[id]!=c) shared_seam[id]=1;
            owner[id]=c;
        }
    }
    for (auto &tile:cells) if (tile.material==FLESH) components(tile);
    for (const auto &f:cortex) {
        Vector3 p=vertices[f.v[0]].p;
        float area=(vertices[f.v[1]].p-p).cross(vertices[f.v[2]].p-p).length()/6.f;
        for (int j:f.v) {
            const Vertex &v=vertices[j];
            area_bind[v.dominant()]+=area;
            if (crown(v)) skull_area+=area;
        }
    }
    for (int a=0;a<6;a++) for (int d=-1;d<7;d++) {
        auto &bones=chains[a][d+1];
        if (bones.empty()) continue;
        std::sort(bones.begin(),bones.end(),[&](int i,int j){return roles[i].link<roles[j].link;});
        if (d<0) {
            if (!palms[a]) return false;
            loss.links[a]=float(bones.size());
            roles[palms[a]].link=int(bones.size());
            bones.push_back(palms[a]);
            for (auto &r:roles) if (r.arm==a && r.link<0) r.link=int(bones.size())-2;
        }
        Branch br;
        br.kind=d<0?ARM:DIGIT;
        br.arm=a;
        br.digit=d;
        br.tip=bones.back();
        br.length=br.remaining=float(bones.size()-1);
        // Estimate the local radius from the actual skin. A digit crossing
        // a neighbour or folding back cannot enlarge the neighbour's core.
        for (int j=0;j+1<int(bones.size());++j) {
            Vector3 p=roles[bones[j]].joint,q=roles[bones[j+1]].joint;
            float length=p.distance_to(q);
            if (length<.001f) continue;
            Vector3 axis=(q-p)/length;
            int steps=std::max(3,int(std::ceil(length/(d>=0?.019f:.032f))));
            for (int t=0;t<steps;t++) {
                float u=float(t)/steps;
                if (j==0 && u<(d>=0?.07f:.176f)) continue;
                Section s;
                s.bind=bones[j];
                s.center=p.lerp(q,u);
                s.axis=axis;
                s.station=j+u;
                s.across=tangent(axis);
                std::vector<float> sample;
                float nominal=d>=0?(a<2?.089f:a<4?.061f:.051f):
                    (a<2?(j?.203f:.265f):a<4?(j>=2?.09f:.134f):(j?.094f:.126f));
                for (int k:cloud[a][d+1]) {
                    Vector3 delta=vertices[k].p-s.center;
                    if (std::abs(delta.dot(axis))>(d<0?.024f:.015f)) continue;
                    float r=delta.slide(axis).length();
                    if (r<nominal*1.94f) sample.push_back(r);
                }
                float radius=nominal;
                if (sample.size()>4) {
                    auto mid=sample.begin()+sample.size()*57/100;
                    std::nth_element(sample.begin(),mid,sample.end());
                    radius=std::clamp(*mid,nominal*.61f,nominal*1.52f);
                }
                s.rx=s.ry=radius;
                br.sections.push_back(s);
            }
        }
        branches.push_back(std::move(br));
    }
    if (jaw>=0) {
        // The two mandibular rami support the lower arcade independently.
        Branch br;
        br.kind=JAW;
        for (int side:{-1,1}) {
            Section s;
            s.bind=jaw; s.axis=Vector3(0,-.203f,.979f).normalized();
            s.center=Vector3(.067f+side*.248f,.844f,1.083f);
            s.across=Vector3(1,0,0); s.rx=.188f; s.ry=.211f;
            br.sections.push_back(s);
        }
        branches.push_back(std::move(br));
    }
    if (neck>=0) {
        Branch br;
        br.kind=HEAD;
        Section s;
        s.bind=neck; s.axis=Vector3(0,.9f,1).normalized();
        s.center=Vector3(.02f,1.15f,.575f);
        s.across=Vector3(1,0,0); s.rx=.556f; s.ry=.536f;
        br.sections.push_back(s);
        branches.push_back(std::move(br));
    }
    refresh_live();
    return true;
}

Dictionary WoundMesh::summary() const {
    Dictionary data;
    PackedInt32Array digits;
    PackedFloat32Array length;
    for (int a=0;a<6;++a) { digits.push_back(loss.digits[a]); length.push_back(loss.links[a]); }
    data["digits"]=digits;
    data["palms"]=loss.palms;
    data["links"]=length;
    data["head"]=loss.head;
    data["jaw"]=loss.jaw;
    data["eyes"]=eyes;
    data["skull"]=loss.head?1.f:loss.crown;
    return data;
}

bool WoundMesh::distal(const Fracture &cut,const Vertex &v) const {
    if (cut.kind==SKULL || cut.kind==SKIN) {
        Vector3 d=v.p-cut.point;
        return d.length_squared()<cut.radius*cut.radius && std::abs(d.dot(cut.axis))<cut.radius*.63f &&
                (cut.kind!=SKULL || crown(v));
    }
    int b=v.dominant();
    const auto &r=roles[b];
    if (cut.kind==HEAD) return r.arm<0 && std::abs(v.p.x-.02f)<.87f && v.p.z+.9f*(v.p.y-1.2f)>.53f;
    if (cut.kind==JAW) return zones[b]==2 || zones[b]==3;
    if (r.arm!=cut.arm) return false;
    if (cut.kind==DIGIT && r.digit!=cut.digit) return false;
    if (cut.kind==ARM && r.digit>=0) return true;
    if (r.link>cut.station+1.013f) return true;
    if (r.link<cut.station-1.013f) return false;
    return (v.p-cut.point).dot(cut.axis)>0.f;
}

void WoundMesh::support(const Operation &op,std::vector<Fracture> &fractures) {
    if (op.tooth || op.eye>=0 || roles.empty()) return;
    // Equal-area annuli, with a central medullary point. Mark a point at
    // most once, even when a bullet passes down an already empty channel.
    constexpr int N=61;
    static const std::array<Vector2,N> disk=[]{
        std::array<Vector2,N> s{};
        for (int i=1;i<N;i++) {
            float a=float(i)*2.39996323f;
            s[i]=Vector2(std::cos(a),std::sin(a))*std::sqrt((i+.12f)/N);
        }
        return s;
    }();
    int touched[6]={};
    for (auto &f:op.harvest) for (int i:f.v) {
        const auto &r=roles[vertices[i].dominant()];
        if (r.arm>=0) touched[r.arm]|=1<<(r.digit+1);
    }
    const auto &injured=roles[op.entry.node.dominant()];
    if (injured.arm>=0) touched[injured.arm]|=1<<(injured.digit+1);
    int severing=0;
    for (auto &br:branches) {
        if (br.arm>=0 && !(touched[br.arm]&(1<<(br.digit+1)))) continue;
        if (br.digit>=0 && severing&(1<<br.arm)) continue;
        if (br.kind==JAW && loss.jaw) continue;
        if (br.kind==HEAD && loss.head) continue;
        int best=-1,n=0;
        bool fresh=false;
        for (int j=0;j<int(br.sections.size());j++) {
            auto &s=br.sections[j];
            if (br.arm>=0 && s.station+.09f>br.remaining) continue;
            const auto &t=transforms[s.bind];
            Vector3 center=t.xform(s.center);
            Vector3 delta=op.local(center);
            // A heavy round propagates a short fracture beyond the open
            // channel in the deep neck ring. The cutting blade has no
            // comparable pressure wave.
            float shock=br.kind==HEAD && !op.blade?.081f*std::sqrt(op.energy):0.f;
            float margin=std::max(s.rx,s.ry)*1.07f+shock;
            if (delta.z>op.back+margin || delta.z<op.front-margin ||
                std::abs(delta.x)>op.rx*1.59f+margin || std::abs(delta.y)>op.ry*1.59f+margin) continue;
            Vector3 x=t.basis.xform(s.across)*s.rx,y=t.basis.xform(s.axis.cross(s.across))*s.ry;
            uint64_t was=s.cut;
            bool intersects=false;
            for (int k=0;k<N;k++) {
                if (br.kind!=HEAD && (was&(uint64_t(1)<<k))) continue;
                Vector3 p=op.contour(op.local(center+x*disk[k].x+y*disk[k].y));
                bool inside=true;
                int index=0;
                for (const Plane &plane:op.planes) {
                    float reach=index==1?shock:index>=2?shock*.211f:.0f;
                    if (plane.distance_to(p)>reach+.00001f) { inside=false;break; }
                    ++index;
                }
                if (inside) {s.cut|=uint64_t(1)<<k;intersects=true;}
            }
            if (br.kind==HEAD) {
                // Both the residual section and the energy absorbed by the
                // vertebral ligaments matter. A graze without a torn surface
                // or an untouched passage through air pays no fracture work.
                bool ligament=op.zone==4 && std::abs((op.entry.node.p-s.center).dot(s.axis))<.32f;
                if ((!intersects && !ligament) || (op.harvest.empty() && op.reopen<0)) continue;
                // Residual secondary tracks still cut flesh but cannot
                // apply the primary projectile's impulse a second time.
                float stress=op.blade==1?.31f:op.blade==2?.744f:op.energy<.66f?0.f:1.f;
                s.work+=stress*std::sqrt(op.energy);
                if (s.work<19.7f || !intersects) continue;
            } else if (was==s.cut) continue;
            fresh=true;
            int amount=load(s.cut);
            if (amount>n && load(s.cut&0x1fff)>=10) { best=j; n=amount; }
        }
        if (!fresh) continue;
        if (br.kind==JAW) {
            int a=load(br.sections[0].cut),b=load(br.sections[1].cut);
            if (std::min(a,b)<30 || a+b<84) continue;
            best=0;
        } else if (n<(br.kind==HEAD?43:br.kind==ARM?46:49)) continue;
        const auto &s=br.sections[best];
        Fracture cut;
        cut.kind=br.kind;
        cut.arm=br.arm; cut.digit=br.digit;
        cut.point=s.center; cut.axis=s.axis;
        cut.radius=s.rx; cut.station=s.station;
        cut.normal=transforms[s.bind].basis.xform(s.axis).normalized();
        if (cut.kind==ARM) severing|=1<<cut.arm;
        if (cut.kind==HEAD) {
            fractures.erase(std::remove_if(fractures.begin(),fractures.end(),[](auto &f){return f.kind==JAW;}),fractures.end());
        }
        fractures.push_back(cut);
    }
}
}

namespace viscera {
void WoundMesh::subtract(const std::vector<Face> &removed) {
    double crown_loss=0;
    for (const auto &f:removed) {
        const auto &p=vertices[f.v[0]].p;
        float area=(vertices[f.v[1]].p-p).cross(vertices[f.v[2]].p-p).length()/6.f;
        for (int k:f.v) {
            const Vertex &v=vertices[k];
            lost_bind[v.dominant()]+=area;
            if (crown(v)) crown_loss+=area;
        }
    }
    if (skull_area>.0001f) loss.crown=std::min(1.f,loss.crown+float(crown_loss/skull_area));
    // A broad gouge can destroy the entire terminal pad without leaving a
    // large enough tip to turn into a rigid object. Withdraw its contact too.
    for (auto &b:branches) if (b.kind==DIGIT && area_bind[b.tip]>.0001f &&
                                    lost_bind[b.tip]>.81f*area_bind[b.tip]) {
        loss.digits[b.arm]|=1<<b.digit;
    }
    for (const auto &arm:branches) if (arm.kind==ARM && area_bind[arm.tip]>.0001f &&
                                            lost_bind[arm.tip]>.81f*area_bind[arm.tip]) {
        bool fingers=false;
        for (const auto &b:branches) if (b.kind==DIGIT && b.arm==arm.arm &&
                                            !(loss.digits[b.arm]&(1<<b.digit))) fingers=true;
        if (!fingers) loss.palms|=1<<arm.arm;
    }
}

void WoundMesh::bridge(const Operation &op,std::vector<Fracture> &breaks) const {
    // When two neighbouring craters meet on the vault, their unsupported
    // outer table breaks away along its remaining lip. A single scalp hit
    // and a second pass entirely through empty space cannot lift a plate.
    if (loss.head || op.tooth || op.eye>=0 || op.blade==1 || op.harvest.empty() ||
        op.lips.empty() || !crown(op.entry.node) || !op.overlaps) return;
    for (const auto &cut:breaks) if (cut.kind==HEAD || cut.kind==SKULL) return;
    Vector3 p=op.entry.node.p;
    float best=op.rx+.241f;
    int previous=-1,nearby=0;
    for (int j=0;j<int(pins.size());j++) {
        const auto &v=pins[j].node;
        if ((j<int(retired.size()) && retired[j]) || !crown(v)) continue;
        float d=v.p.distance_to(p);
        if (d<op.rx+.235f) nearby++;
        if (d>.027f && d<best) {previous=j;best=d;}
    }
    if (previous<0 || (op.energy<1.38f && nearby<2)) return;
    Vector3 middle=p.lerp(pins[previous].node.p,.53f);
    int peak=-1;
    float distance=.317f;
    for (const auto &e:op.lips) {
        const auto &v=vertices[e.a];
        if (!crown(v) || v.p.y<1.637f || normal(v).dot(op.path)>.026f) continue;
        if (v.p.distance_to(globe[0].center)<.196f || v.p.distance_to(globe[1].center)<.196f) continue;
        float d=v.p.distance_to(middle);
        if (d<distance) {distance=d; peak=e.a;}
    }
    if (peak<0) return;
    const auto &v=vertices[peak];
    Fracture cut;
    cut.kind=SKULL;
    cut.axis=v.n;
    cut.point=v.p;
    cut.normal=normal(v);
    cut.radius=std::clamp(.065f+.371f*op.rx+.243f*best,.085f,.218f);
    breaks.push_back(cut);
}
}
