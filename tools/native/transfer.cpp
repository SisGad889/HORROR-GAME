#include "wounds.hpp"
#include <godot_cpp/classes/worker_thread_pool.hpp>
#include <algorithm>
#include <numeric>

namespace viscera {
void WoundMesh::refresh_live() {
    live.resize(flesh_count);
    auto *mask=live.ptrw();
    // Split and transferred triangles update reference counts at mutation.
    for (int k=0;k<flesh_count;k++) mask[k]=uint8_t(incidence[k]>0);
}

void WoundMesh::retire(const Fracture &cut,PackedInt32Array &ids) {
    retired.resize(pins.size(),0);
    for (int i=0;i<int(pins.size());i++) {
        if (retired[i]) continue;
        auto &lip=outlets[i].lip;
        bool lost=distal(cut,pins[i].node);
        bool had=!lip.empty();
        lip.erase(std::remove_if(lip.begin(),lip.end(),[&](const Vertex &v){return distal(cut,v);}),lip.end());
        if (!lost && (!had || !lip.empty())) continue;
        lip.clear();
        retired[i]=clamped[i]=1;
        ids.push_back(i);
    }
    auto displaced=[&](const Run &r) {
        return (r.anchor>=0 && r.anchor<int(retired.size()) && retired[r.anchor]) || distal(cut,r.node);
    };
    runs.erase(std::remove_if(runs.begin(),runs.end(),displaced),runs.end());
    for (int k=int(sheet.size())-1;k>=0;k--) if (displaced(sheet[k])) {
        const auto &r=sheet[k];
        shed(r,blend(r.node).xform(r.node.p),r.velocity+r.base_velocity);
        sheet[k]=sheet.back();
        sheet.pop_back();
    }
}

namespace {
struct Forest {
    std::vector<int> parent;
    explicit Forest(int n):parent(n) { std::iota(parent.begin(),parent.end(),0); }
    int root(int i) {
        while (parent[i]!=i) {parent[i]=parent[parent[i]]; i=parent[i];}
        return i;
    }
    void unite(int i,int j) {
        int a=root(i),b=root(j);
        if (a!=b) parent[std::max(a,b)]=std::min(a,b);
    }
};
}

Dictionary WoundMesh::transfer(Operation &op,const Fracture &cut,PackedInt32Array &ended,
                               const std::vector<int> &roots,Opening &job) {
    std::array<std::vector<Face>,4> moved;
    std::vector<uint8_t> selected;
    std::vector<std::vector<uint8_t>> flags(cells.size());
    const bool local=cut.root<0 && (cut.kind==SKULL || cut.kind==SKIN);
    if (cut.root<0) selected.resize(vertices.size());
    if (local) {
        // Original skin never moves in bind space. Query a sparse grid
        // once per fracture, then add all vertices split since binding.
        auto a=((cut.point-Vector3(1,1,1)*cut.radius)*8.f).floor();
        auto b=((cut.point+Vector3(1,1,1)*cut.radius)*8.f).floor();
        for (int z=int(a.z);z<=int(b.z);++z) for (int y=int(a.y);y<=int(b.y);++y)
            for (int x=int(a.x);x<=int(b.x);++x) {
                auto p=skin_bins.find(bin(x,y,z));
                if (p!=skin_bins.end()) for (int k:p->second) selected[k]=distal(cut,vertices[k]);
            }
        for (auto &tile:cells) if (!tile.splits.empty())
            for (int k:tile.members) if (k>=flesh_count) selected[k]=distal(cut,vertices[k]);
    }
    auto chosen_vertex=[&](int k) {
        auto &s=selected[k];
        if (!s) s=1+int(distal(cut,vertices[k]));
        return s;
    };
    auto weld_id=[&](int k) {return k<flesh_count?seam_ids[k]:k;};
    Forest region(int(vertices.size()));
    auto &skin=moved[FLESH];
    for (int i=0;i<int(cells.size());i++) {
        const auto &tile=cells[i];
        if (tile.material!=FLESH || (cut.root>=0 && !tile.detached)) continue;
        if (cut.root<0 && (cut.kind==SKIN || cut.kind==SKULL)) {
            Vector3 near=cut.point.clamp(tile.rest_min,tile.rest_max);
            if (cut.point.distance_squared_to(near)>cut.radius*cut.radius) continue;
        }
        auto &mask=flags[i];
        mask.resize(tile.faces.size());
        for (int k=0;k<int(tile.faces.size());++k) {
            const auto &f=tile.faces[k];
            // All corners of a face share a component by construction.
            bool chosen=cut.root>=0 ? roots[f.v[0]]==cut.root :
                        local ? selected[f.v[0]]+selected[f.v[1]]+selected[f.v[2]]>=2 :
                        chosen_vertex(f.v[0])+chosen_vertex(f.v[1])+chosen_vertex(f.v[2])>=5;
            if (cut.kind==JAW && f.zone>=100) chosen=f.zone>=117;
            if (cut.kind==HEAD && f.zone>=100) chosen=true;
            if (!chosen) continue;
            mask[k]=1;
            skin.push_back(f);
            if (cut.root<0) {
                for (int l=1;l<3;l++) region.unite(weld_id(f.v[0]),weld_id(f.v[l]));
            }
        }
    }
    if (skin.empty()) return {};
    auto weight=[&](const Face &f){
        auto a=world[f.v[0]];
        return (world[f.v[1]]-a).cross(world[f.v[2]]-a).length()*.5f;
    };
    // A shoulder can have a small isolated patch where a neighbouring
    // gland inherits the same dominant joint. Keep only the real member.
    std::unordered_map<int,float> areas;
    int primary=-1;
    float largest=0;
    for (const auto &f:skin) {
        int root=cut.root<0?region.root(weld_id(f.v[0])):cut.root;
        float area=areas[root]+=weight(f);
        if (area>largest) {largest=area; primary=root;}
    }
    if (largest<(cut.kind==SKULL?.004f:.000195f)) return {};
    // The previous interior will be discarded, even if the new stump is empty.
    job.replaced.store(true,std::memory_order_relaxed);
    auto keep=[&](const Face &f) {
        if (cut.kind==JAW && f.zone>=117) return true;
        if (cut.kind==HEAD && f.zone>=100) return true;
        return cut.root>=0 || areas.size()==1 || region.root(weld_id(f.v[0]))==primary;
    };
    skin.erase(std::remove_if(skin.begin(),skin.end(),[&](const Face &f){return !keep(f);}),skin.end());
    std::vector<uint8_t> state(vertices.size());
    for (int i=0;i<int(cells.size());i++) {
        auto &tile=cells[i];
        if (tile.material==EYE || tile.material==LID) {
            if (cut.kind==HEAD && !tile.faces.empty()) {
                auto &target=moved[tile.material];
                target.insert(target.end(),tile.faces.begin(),tile.faces.end());
                tile.faces.clear();
                tile.dirty=tile.recount=tile.regroup=true;
            }
            continue;
        }
        if (tile.material!=FLESH) continue;
        auto &shell=tile.faces;
        if (flags[i].empty()) {
            if (tile.regroup) {
                for (const auto &f:shell) for (int k:f.v) state[weld_id(k)]|=1;
            } else {
                for (int k:tile.members) state[k]|=1;
            }
            continue;
        }
        int n=0;
        for (int j=0;j<int(shell.size());++j) {
            auto &f=shell[j];
            bool take=flags[i][j] && keep(f);
            for (int k:f.v) state[weld_id(k)]|=take?2:1;
            if (take) {
                tile.remove(j);
                tile.dirty=tile.recount=tile.regroup=true;
                for (int k:f.v) if (k<flesh_count) --incidence[k];
                continue;
            }
            if (n!=j) shell[n]=f;
            ++n;
        }
        shell.resize(n);
        tile.relocate();
    }
    // Move complete older sockets and wounds with their original material.
    // Only the openings touched by this fracture are replaced with new caps.
    auto &cav=cells[cavity];
    std::unordered_map<int,bool> replace;
    std::vector<Lip> apertures,portable;
    for (const auto &kv:contours) {
        const auto &c=kv.second;
        int where=0;
        for (const auto &e:c.edges) for (int k:{e.a,e.b}) where|=state[weld_id(k)];
        if (kv.first!=op.id && !(where&2) && !distal(cut,c.front.node)) continue;
        bool whole=kv.first!=op.id && where!=3 && (where==2 || distal(cut,c.front.node));
        replace.emplace(kv.first,whole);
        apertures.insert(apertures.end(),c.edges.begin(),c.edges.end());
        if (whole) portable.insert(portable.end(),c.edges.begin(),c.edges.end());
    }
    for (const auto &kv:replace) contours.erase(kv.first);
    auto &inside=moved[CAVITY];
    cav.faces.erase(std::remove_if(cav.faces.begin(),cav.faces.end(),[&](const Face &f) {
        auto found=replace.find(f.wound);
        if (found==replace.end()) return false;
        if (found->second) inside.push_back(f);
        return true;
    }),cav.faces.end());
    cav.dirty=true;
    std::vector<Lip> stump;
    auto boundary=[&]() {
        // Recover the boundary on the living side from its own triangles. A
        // reopened socket can contain pieces of older rims which no longer have
        // exterior neighbours. They cannot supply a valid supported cap.
        std::vector<uint8_t> focus(vertices.size());
        for (const auto &e:apertures) for (int k:{e.a,e.b}) focus[weld_id(k)]=1;
        for (const auto &f:skin) for (int i:f.v) if (state[weld_id(i)]==3) focus[weld_id(i)]=1;
        auto band=focus;
        for (const auto &tile:cells) if (tile.material==FLESH && !tile.faces.empty()) {
            if (!tile.regroup && tile.splits.empty() && tile.faces.front().zone<100) continue;
            for (const auto &f:tile.faces)
                if (f.v[0]>=flesh_count || f.v[1]>=flesh_count || f.v[2]>=flesh_count || f.zone>=100)
                    for (int i:f.v) band[weld_id(i)]=1;
        }
        std::vector<Lip> open;
        open.reserve(apertures.size()*4+512);
        for (const auto &tile:cells) if (tile.material==FLESH) {
            if (!tile.regroup && std::none_of(tile.members.begin(),tile.members.end(),[&](int k){return band[k];})) continue;
            for (const auto &f:tile.faces) {
                int a=f.v[0],b=f.v[1],c=f.v[2];
                int x=band[weld_id(a)],y=band[weld_id(b)],z=band[weld_id(c)];
                if (x+y+z<2) continue;
                if (x && y) open.push_back({a,b,false});
                if (y && z) open.push_back({b,c,false});
                if (z && x) open.push_back({c,a,false});
            }
        }
        stump=border({},open);
        for (const auto &e:stump) region.parent[e.a]=e.a;
        for (const auto &e:stump) region.parent[e.b]=e.b;
        for (const auto &e:stump) region.unite(e.a,e.b);
        for (const auto &e:stump) if (focus[e.a] || focus[e.b]) focus[region.root(e.a)]=1;
        stump.erase(std::remove_if(stump.begin(),stump.end(),[&](const Lip &e){return !focus[region.root(e.a)];}),stump.end());
    };
    // The loose and retained rims read the same frozen geometry. The
    // retained side owns the temporary forest until both sides are joined.
    auto *pool=WorkerThreadPool::get_singleton();
    auto task=pool?pool->add_native_task([](void *data) {
        (*static_cast<decltype(boundary) *>(data))();
    },&boundary,true):-1;
    if (task<0) boundary();
    auto loose=border(skin,portable);
    Opening part_job;
    start_cap(part_job,loose,-cut.normal,cut.kind,op,true);
    retire(cut,ended);
    Vector3 center;
    double area=0;
    for (const auto &f:skin) {
        float a=weight(f);
        area+=a;
        center+=(world[f.v[0]]+world[f.v[1]]+world[f.v[2]])*(a/3.f);
    }
    center/=float(area);
    float radius=0;
    PackedInt32Array crowns;
    for (const auto &f:skin) {
        if (f.zone>=100 && !crowns.has(f.zone)) crowns.push_back(f.zone);
        for (int k:f.v) radius=std::max(radius,world[k].distance_to(center));
    }
    Vector3 origin=loose.empty()?center:world[loose.front().a];
    for (const auto &e:loose) if (world[e.a].distance_squared_to(op.origin)<origin.distance_squared_to(op.origin))
        origin=world[e.a];
    auto outer=mesh_data(skin,true,center,true);
    if (task>=0) pool->wait_for_task_completion(task);
    // The old aperture belongs to this fracture. Preserve vertex numbers
    // for future deterministic edge matching without retaining stale faces.
    publish_opening(job,nullptr);
    start_cap(job,stump,cut.normal,cut.kind,op,false);
    if (!stump.empty()) {
        auto attach=[&](Pin &pin,bool back) {
            auto before=frame(pin);
            int k=stump.front().a;
            for (const auto &lip:stump) if (world[lip.a].distance_squared_to(before.origin)<
                                                world[k].distance_squared_to(before.origin)) k=lip.a;
            pin.node=vertices[k];
            Basis basis=blend(pin.node).basis;
            if (basis.determinant()<.0001f) basis=transforms[pin.node.dominant()].basis;
            Vector3 z=(before.basis.get_column(2)*(back?.745f:.654f)+cut.normal*.444f).normalized();
            auto x=op.x.slide(z);
            if (x.length_squared()<.001f) x=op.y.slide(z);
            x.normalize();
            pin.axes=basis.orthonormalized().transposed()*Basis(x,z.cross(x),z);
        };
        attach(op.entry,false);
        if (op.through) {
            attach(op.exit,true);
            for (auto &e:stump) e.rear=op.local(world[e.a]).z>op.depth*.5f;
        }
        Contour retained;
        retained.edges=stump;
        retained.id=op.id;
        retained.stump=cut.kind;
        retained.axis=frame(op.entry).basis.transposed().xform(cut.normal);
        retained.front=op.entry; retained.back=op.through?op.exit:op.entry;
        retained.rx=op.rx; retained.ry=op.ry; retained.depth=op.depth;
        retained.through=op.through;
        contours.emplace(op.id,std::move(retained));
        op.lips=stump;
    }
    subtract(skin);
    for (auto &br:branches) {
        if (br.arm<0 || br.arm!=cut.arm) continue;
        if (cut.kind==ARM) {
            loss.palms|=1<<br.arm;
            loss.links[br.arm]=std::min(loss.links[br.arm],cut.station);
            if (br.digit<0) br.remaining=cut.station;
            else { br.remaining=0; loss.digits[br.arm]|=1<<br.digit; }
        }
        if (cut.kind==DIGIT && br.digit==cut.digit) {
            loss.digits[br.arm]|=1<<br.digit;
            br.remaining=cut.station;
        }
    }
    if (cut.kind==HEAD) {loss.head=loss.jaw=true; eyes|=3;}
    if (cut.kind==JAW) loss.jaw=true;
    static const char *names[]={"digit","arm","jaw","head","skull","skin"};
    Dictionary part;
    part["kind"]=names[cut.kind];
    part["arm"]=cut.arm;
    part["digit"]=cut.digit;
    part["station"]=cut.station;
    part["crowns"]=crowns;
    publish_opening(part_job,&inside);
    auto core=mesh_data(inside,true,center);
    // A sparse stride over vertices can skip the only point of a claw
    // touching the floor. Keep extrema in a fixed set of support directions.
    static const std::array<Vector3,56> axes=[] {
        std::array<Vector3,56> a;
        for (int k=0;k<6;k++) {a[k]=Vector3();a[k][k/2]=k%2?1.f:-1.f;}
        for (int k=0;k<50;k++) {
            float y=1.f-(k+.5f)*.04f,r=std::sqrt(1.f-y*y),angle=k*2.39996323f;
            a[k+6]={r*std::cos(angle),y,r*std::sin(angle)};
        }
        return a;
    }();
    std::array<Vector3,56> extreme;
    std::array<float,56> limit;
    limit.fill(-1.e7f);
    for (const Array &geometry:{outer,core}) if (!geometry.is_empty()) {
        PackedVector3Array cloud=geometry[Mesh::ARRAY_VERTEX];
        const Vector3 *points=cloud.ptr();
        for (int j=0;j<cloud.size();++j) for (int k=0;k<int(axes.size());k++) {
            float distance=points[j].dot(axes[k]);
            if (distance>limit[k]) { limit[k]=distance; extreme[k]=points[j]; }
        }
    }
    PackedVector3Array hull;
    for (const auto &point:extreme) if (!hull.has(point)) hull.push_back(point);
    part["hull"]=hull;
    part["surface"]=outer;
    part["core"]=core;
    part["eyes"]=mesh_data(moved[EYE],true,center,true);
    part["lids"]=mesh_data(moved[LID],true,center,true);
    part["center"]=center;
    part["origin"]=origin;
    part["normal"]=cut.normal;
    part["radius"]=radius;
    part["area"]=area;
    part["section"]=cut.radius;
    part["border"]=int(loose.size());
    part["stump"]=int(stump.size());
    return part;
}

void WoundMesh::separate(Operation &op,Dictionary &result,Opening &job) {
    Array parts;
    PackedInt32Array ended;
    std::vector<Fracture> cuts;
    auto digits_before=loss.digits;
    support(op,cuts);
    std::vector<int> roots;
    if (!roles.empty() && !op.tooth) {
        subtract(op.harvest);
        islands(roots,cuts,op);
        bridge(op,cuts);
    }
    // When one impact frees both small chips and a major member, let
    // the principal opening determine the final bleed and tissue type.
    std::stable_sort(cuts.begin(),cuts.end(),[](const Fracture &a,const Fracture &b) {
        return a.radius<b.radius;
    });
    for (const auto &cut:cuts) {
        auto part=transfer(op,cut,ended,roots,job);
        if (part.is_empty()) continue;
        if (cut.kind==DIGIT && (digits_before[cut.arm]&(1<<cut.digit))) {
            // A second cut can shorten a stump. It cannot produce the same
            // articulated tip a second time.
            part["kind"]="skin";
        }
        parts.push_back(part);
    }
    refresh_live();
    result["parts"]=parts;
    result["retired"]=ended;
    result["live"]=live;
    result["loss"]=summary();
    result["severed"]=!parts.is_empty();
}
}

namespace viscera {
WoundMesh::Region *WoundMesh::Cell::remove(int i) {
    auto region=std::upper_bound(regions.begin(),regions.end(),i,
            [](int i,const Region &r){return i<r.end;});
    if (region==regions.end()) return nullptr;
    --region->change;
    region->dirty=true;
    return &*region;
}

void WoundMesh::Cell::relocate() {
    int delta=0;
    for (auto &region:regions) {
        delta+=region.change;
        region.end+=delta;
        region.change=0;
    }
}

void WoundMesh::components(Cell &tile) {
    tile.links.clear();
    tile.splits.clear();
    tile.roots.clear();
    tile.posterior.clear();
    // Remap is a temporary scratch array. Its entries are always -1
    // between mesh_data(), compact() and this routine.
    auto &used=tile.members;
    used.clear();
    used.reserve(tile.faces.size()*2/3+8);
    auto root=[&](int i) {
        while (remap[i]!=i) {remap[i]=remap[remap[i]]; i=remap[i];}
        return i;
    };
    if (tile.regions.empty()) {
        constexpr int interval=256;
        int count=int(tile.faces.size());
        for (int i=0;i<count;i+=interval) tile.regions.emplace_back().end=std::min(count,i+interval);
    }
    int begin=0;
    for (auto &region:tile.regions) {
        if (!region.dirty) { begin=region.end; continue; }
        auto &points=region.points;
        points.clear();
        region.posterior.clear();
        region.split=false;
        for (;begin<region.end;++begin) {
            const auto &f=tile.faces[begin];
            int first=-1;
            for (int k:f.v) {
                int i=k<flesh_count?seam_ids[k]:k;
                if (remap[i]<0) {
                    remap[i]=i;
                    points.emplace_back(i,-1);
                    region.split|=i>=flesh_count;
                }
                int q=root(i);
                if (first<0) first=q;
                else if (first!=q) {
                    remap[std::max(q,first)]=std::min(q,first);
                    first=std::min(q,first);
                }
            }
            if (f.zone!=0) continue;
            auto a=vertices[f.v[0]].p;
            if (a.z<-.38f && std::abs(a.x)<.72f) {
                Vector3 b=vertices[f.v[1]].p-a,c=vertices[f.v[2]].p-a;
                region.posterior.emplace_back(f.v[0],b.cross(c).length());
            }
        }
        for (auto &point:points) point.second=root(point.first);
        for (auto &point:points) remap[point.first]=-1;
        region.dirty=false;
    }
    // Combine the local forests using their original minimum-index roots,
    // preserving the first occurrence of every seam and posterior area.
    for (const auto &region:tile.regions) {
        for (const auto &p:region.points) if (remap[p.first]<0) {
            remap[p.first]=p.first;
            used.push_back(p.first);
        }
        for (const auto &p:region.points) if (p.first!=p.second) {
            int a=root(p.first),b=root(p.second);
            if (a!=b) remap[std::max(a,b)]=std::min(a,b);
        }
        tile.posterior.insert(tile.posterior.end(),region.posterior.begin(),region.posterior.end());
    }
    for (int k:used) {
        int q=root(k);
        if (k==q) tile.roots.push_back(q);
        component[k]=q;
        if (k<flesh_count) {
            if (!shared_seam[k]) continue;
            component[k]=k;
            if (k!=q) tile.links.emplace_back(k,q);
        } else {
            const Vector3 &p=vertices[k].p;
            auto quant=[](float v){return uint64_t(int(std::round(v*16000.f))+524288);};
            uint64_t key=quant(p.x)|(quant(p.y)<<21)|(quant(p.z)<<42);
            tile.splits.emplace_back(key,q);
        }
    }
    for (int k:used) remap[k]=-1;
    tile.regroup=false;
}

void WoundMesh::islands(std::vector<int> &roots,std::vector<Fracture> &cuts,const Operation &op) {
    // Surface connectivity is independent of the internal wound bed.
    // Contract each tile's intact triangles, reconnect the UV boundaries
    // and weld the same generated points as the full triangle graph.
    Forest graph(int(vertices.size()));
    component.resize(vertices.size(),-1);
    size_t count=0;
    for (auto &tile:cells) if (tile.material==FLESH) {
        if (tile.regroup) components(tile);
        tile.detached=false;
        count+=tile.splits.size();
    }
    VertexIndex extensions(count);
    for (const auto &tile:cells) if (tile.material==FLESH) {
        for (auto &link:tile.links) graph.unite(link.first,link.second);
        for (auto &s:tile.splits) {
            auto &match=extensions[s.first];
            if (match<0) match=s.second;
            else graph.unite(s.second,match);
        }
    }
    auto label=[&](int k) { return graph.root(component[k<flesh_count?seam_ids[k]:k]); };
    int trunk=-1;
    // A flake from the rearmost vertex cannot become the supported body.
    // Use the area carried by the broad back of the torso, not face count.
    std::unordered_map<int,double> retained;
    double best=0;
    for (const auto &tile:cells) for (const auto &s:tile.posterior) {
        int component=label(s.first);
        double total=retained[component]+=s.second;
        if (total>best) {trunk=component;best=total;}
    }
    if (trunk<0) return;
    struct Island {
        Vector3 p,n,tip;
        float area=0,score=0,enamel=0;
        int representative=-1;
    };
    std::unordered_map<int,Island> groups;
    for (auto &tile:cells) {
        if (tile.material!=FLESH || std::all_of(tile.roots.begin(),tile.roots.end(),
                [&](int k){return graph.root(k)==trunk;})) continue;
        tile.detached=true;
        for (const auto &f:tile.faces) {
            int root=label(f.v[0]);
            if (root==trunk) continue;
            if (roots.empty()) roots.assign(vertices.size(),-1);
            for (int k:f.v) roots[k]=root;
            auto &g=groups[root];
            const Vector3 &p=vertices[f.v[0]].p;
            float area=(vertices[f.v[1]].p-p).cross(vertices[f.v[2]].p-p).length()/6.f;
            g.area+=3.f*area;
            if (f.zone>=100) g.enamel+=3.f*area;
            for (int i:f.v) {
                auto &v=vertices[i];
                g.p+=v.p*area;
                g.n+=v.n*area;
                if (i>=flesh_count) continue;
                const auto &r=roles[v.dominant()];
                float score=(r.arm>=0?2.f+float(r.link)+(r.digit>=0?1.f:0.f):1.f)+v.weight[0];
                if (score>g.score) { g.representative=i; g.score=score; }
            }
        }
    }
    if (groups.empty()) return;
    for (auto &item:groups) {
        int root=item.first;
        auto &g=item.second;
        if (g.area<.00023f || g.representative<0 || cuts.size()>7) continue;
        // A crown whose entire socket was excised is no longer supported,
        // even if the projectile narrowly missed the enamel itself.
        bool arcade=false;
        for (const auto &cut:cuts) if (cut.kind==JAW || cut.kind==HEAD) arcade=true;
        if (arcade && g.enamel>0.f) continue;
        g.p/=g.area;
        const auto &rep=vertices[g.representative];
        const auto &r=roles[rep.dominant()];
        bool assigned=false;
        for (auto &cut:cuts) {
            if (cut.root>=0 || !distal(cut,rep)) continue;
            if (cut.kind==ARM && g.area<.25f) continue;
            if (cut.kind==DIGIT && g.area<.003f) continue;
            if (cut.kind==JAW || cut.kind==HEAD) continue;
            cut.root=root;
            assigned=true;
            break;
        }
        if (assigned) continue;
        Fracture cut;
        cut.root=root;
        cut.kind=crown(rep)?SKULL:SKIN;
        cut.point=g.p;
        cut.radius=std::sqrt(g.area*.31831f);
        cut.axis=g.n.length_squared()>.00000001f?g.n.normalized():rep.n;
        cut.normal=blend(rep).basis.xform(cut.axis).normalized();
        if (r.arm>=0) {
            // A connected patch ending in a digit is not automatically
            // that digit. Require the distal joint and an appreciable area.
            for (const auto &br:branches) {
                if (br.arm!=r.arm || br.sections.empty()) continue;
                if (br.digit<0 && (g.area<.186f || loss.palms&(1<<r.arm))) continue;
                if (br.digit>=0 && (br.digit!=r.digit || r.link<br.length-1.f ||
                        g.area<area_bind[br.tip]*.36f)) continue;
                const Section *near=nullptr;
                float best=1.e7f;
                for (const auto &s:br.sections) {
                    if (s.station>=br.remaining) continue;
                    Vector3 q=op.local(transforms[s.bind].xform(s.center));
                    float cost=q.x*q.x+q.y*q.y+std::pow(std::max(0.f,std::max(-q.z,q.z-op.depth)),2);
                    if (cost<best) { best=cost; near=&s; }
                }
                if (!near || best>near->rx*near->rx*3.1f) continue;
                cut.kind=br.kind;
                cut.arm=r.arm; cut.digit=br.digit;
                cut.station=near->station; cut.point=near->center;
                cut.axis=near->axis; cut.radius=near->rx;
                cut.normal=transforms[near->bind].basis.xform(near->axis).normalized();
                break;
            }
        }
        cuts.push_back(cut);
    }
}
}
