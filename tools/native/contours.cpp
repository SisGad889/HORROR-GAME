#include "wounds.hpp"
#include <algorithm>
#include <godot_cpp/classes/worker_thread_pool.hpp>

namespace viscera {

// An interior hit starts at the actual point of impact, including for a
// lodged blade. Extend only the cutting volume back to the exposed rim so
// that another strike opens existing tissue rather than adding a shell.
void WoundMesh::reopen(Operation &op,const Hit &hit) {
    const auto &face=cells[hit.cell].faces[hit.face];
    auto it=contours.find(face.wound);
    if (it==contours.end()) return;
    const auto &old=it->second;
    op.reopen=old.id;
    auto front=frame(old.front),back=frame(old.back);
    bool reverse=old.through && front.origin.distance_squared_to(hit.point)>back.origin.distance_squared_to(hit.point);
    if (reverse) std::swap(front,back);
    Vector3 entry=front.origin;
    float span=std::clamp(op.path.dot(hit.point-entry),0.f,.337f);
    if (op.blade==2) {
        op.front-=span;
        return;
    }
    const float growth=1.f-std::exp(-.267f*(old.prior+1));
    float sweep=op.blade==1?.17f:.42f;
    float limit=op.blade==1?.113f:(op.energy>1.63f?.354f:.212f);
    op.rx=std::max(op.rx,std::min(old.rx*(1.f+sweep),.076f+(limit-.076f)*growth));
    op.ry=std::max(op.ry,std::min(old.ry*(1.f+sweep),.067f+(limit-.067f)*growth*.93f));
    op.front-=span;
    if (old.through && op.blade==0) {
        Vector3 delta=back.origin-hit.point;
        float next=delta.dot(op.path);
        if (next>.005f && next<.335f && delta.slide(op.path).length_squared()<op.rx*op.rx) {
            op.through=true;
            op.depth=next;
            op.exit=reverse?old.front:old.back;
        }
    }
}

// Clip the open edge of an older injury against the new tool planes. This
// is the segment equivalent of the barycentric polygon clipping in trim().
void WoundMesh::join(Operation &op,Opening &job) {
    auto edges=op.lips;
    std::vector<Face> bed_faces=op.harvest;
    auto &tile=cells[cavity];
    int prior=0;
    bool use_exit=op.through;
    int stump=-1;
    Vector3 axis;
    Pin exit=op.exit,entry=op.entry;
    float depth=op.depth;
    std::vector<int> joined;
    std::vector<Lip> remaining;
    for (const auto &pair:contours) {
        const auto &old=pair.second;
        bool affected=op.reopen==old.id;
        if (op.tooth) break;
        remaining.clear();
        for (const auto &e:old.edges) {
            Vector3 a=op.local(world[e.a]), b=op.local(world[e.b]);
            if (a.min(b).x>op.rx*1.61f || a.max(b).x<-op.rx*1.61f ||
                a.min(b).y>op.ry*1.61f || a.max(b).y<-op.ry*1.61f ||
                a.min(b).z>op.back || a.max(b).z<op.front) {
                remaining.push_back(e);
                continue;
            }
            a=op.contour(a); b=op.contour(b);
            float lo=0.f,hi=1.f;
            for (const Plane &plane:op.planes) {
                float da=plane.distance_to(a),db=plane.distance_to(b);
                if (std::min(da,db)>=-.000001f) {lo=1.f;break;}
                if (da*db>=0.f) continue;
                float t=da/(da-db);
                if (da>db) lo=std::max(lo,t);
                else hi=std::min(hi,t);
                if (lo>=hi) break;
            }
            if (hi-lo<.00001f) {remaining.push_back(e);continue;}
            affected=true;
            auto split=[&](float t) {
                auto p=world[e.a].lerp(world[e.b],t);
                // Reuse the freshly cut exterior point, particularly where
                // discontinuous UVs created two copies of a shared edge.
                for (const auto &lip:op.lips) {
                    if (world[lip.a].distance_squared_to(p)<1.e-10f) return lip.a;
                    if (world[lip.b].distance_squared_to(p)<1.e-10f) return lip.b;
                }
                Face f{{e.a,e.b,e.b},op.zone,-1};
                return add_vertex(projected(sample(f,{1.f-t,t,0.f}),p,{}),p);
            };
            if (lo>.00001f) remaining.push_back({e.a,split(lo),e.rear});
            if (hi<.99999f) remaining.push_back({split(hi),e.b,e.rear});
        }
        if (!affected) continue;
        joined.push_back(old.id);
        if (old.stump>=0) {
            stump=old.stump;
            axis=frame(old.front).basis.xform(old.axis);
        }
        bed_faces.insert(bed_faces.end(),old.floor.begin(),old.floor.end());
        prior=std::max(prior,old.prior+1);
        edges.insert(edges.end(),remaining.begin(),remaining.end());
        // A later surface slash does not refill an open tunnel.
        if (old.through && !use_exit) {
            use_exit=true;
            exit=old.back;
            entry=old.front;
        }
        if (!use_exit) {
            // Increase depth along the actual new hit, within the thickness
            // of the ligament or cheek. Keep the earlier exterior anchor.
            if (op.reopen==old.id) {
                entry=old.front;
                float span=(op.origin-frame(entry).origin).dot(op.path);
                depth=std::max(old.depth,std::min(.41f,span+op.depth));
            } else depth=std::max(depth,old.depth);
        }
    }
    op.overlaps=int(joined.size());
    if (!joined.empty()) {
        for (int id:joined) contours.erase(id);
        auto &faces=tile.faces;
        faces.erase(std::remove_if(faces.begin(),faces.end(),[&](const Face &f){
            return contours.find(f.wound)==contours.end();
        }),faces.end());
        tile.dirty=true;
    }
    if (edges.empty()) return;
    Operation combined=op;
    combined.lips=std::move(edges);
    combined.entry=entry;
    combined.exit=exit;
    combined.through=use_exit;
    combined.depth=depth;
    if (op.overlaps) {
        const auto front=frame(entry);
        Vector3 center;
        for (const auto &e:combined.lips) center+=world[e.a]+world[e.b];
        center/=float(combined.lips.size()*2);
        // All connected skin borders now share one cavity. They retain
        // their exact skinned outer vertices as the body deforms.
        if (use_exit) {
            Vector3 end=frame(exit).origin;
            combined.origin=front.origin;
            Vector3 axis=end-combined.origin;
            combined.depth=std::max(.003f,axis.length());
            combined.path=axis.length_squared()>.000009f?axis.normalized():op.path;
            for (auto &lip:combined.lips) {
                Vector3 p=(world[lip.a]+world[lip.b])*.5f;
                lip.rear=(p-combined.origin).dot(combined.path)>combined.depth*.5f;
            }
        } else {
            combined.origin=center;
            if (op.reopen>=0) {
                combined.path=(-front.basis.get_column(2)*.586f+op.path*.414f).normalized();
            }
            for (auto &lip:combined.lips) lip.rear=false;
        }
        Vector3 x=op.x.slide(combined.path);
        if (x.length_squared()<.0001f) x=op.y.slide(combined.path);
        combined.x=x.normalized();
        combined.y=combined.path.cross(combined.x).normalized();
    }
    bool eroded=!combined.through && !combined.tooth && op.eye<0 && !bed_faces.empty() &&
            (op.blade==0 || op.overlaps>0);
    Contour store;
    if (stump>=0) {
        start_cap(job,combined.lips,axis,Part(stump),op,false);
        tile.dirty=true;
        store.stump=stump;
        store.axis=frame(entry).basis.transposed().xform(axis);
    } else if (!combined.through) store.floor=std::move(bed_faces);
    if (eroded) combined.floor=store.floor;
    store.edges=combined.lips;
    store.id=op.id;
    store.prior=prior;
    store.front=entry;
    store.back=use_exit?exit:entry;
    store.through=use_exit;
    store.rx=op.rx;
    store.ry=op.ry;
    store.depth=combined.depth;
    contours.emplace(store.id,std::move(store));
    // With no new exterior triangles a repeated strike still tears the
    // exposed tissue and starts a fresh bleed on the existing contour.
    if (op.lips.empty()) op.lips=contours.at(op.id).edges;
    if (stump<0) start_opening(job,std::move(combined));
}

void WoundMesh::start_cap(Opening &job,const std::vector<Lip> &rim,Vector3 direction,Part kind,
                      const Operation &op,bool loose) {
    if (rim.empty()) return;
    job.kind=kind;
    job.loose=loose;
    Operation cut;
    cut.lips=rim;
    cut.path=direction;
    cut.zone=op.zone;
    cut.id=op.id;
    start_opening(job,std::move(cut),true);
}

// Only copy the cut border and its floor into the worker. Nothing in
// this task reads the parent mesh while its cells are being updated.
void WoundMesh::start_opening(Opening &job,Operation &&op,bool cap) {
    job.replaced.store(false,std::memory_order_relaxed);
    job.cut=std::move(op);
    job.surface.instantiate();
    auto &dst=*job.surface.ptr();
    dst.transforms=transforms;
    dst.cells.emplace_back();
    dst.cavity=0;
    size_t room=job.cut.lips.size()*(cap?10:22)+job.cut.floor.size()*2+256;
    if (cap) {
        dst.roles=roles;
        dst.zones=zones;
    }
    dst.vertices.reserve(room); dst.world.reserve(room); dst.remap.reserve(room);
    std::vector<int> used;
    auto copy=[&](int &k) {
        if (remap[k]<0) {
            used.push_back(k);
            remap[k]=dst.add_vertex(vertices[k],world[k]);
        }
        k=remap[k];
    };
    for (auto &e:job.cut.lips) { copy(e.a); copy(e.b); }
    for (auto &f:job.cut.floor) for (int &k:f.v) copy(k);
    for (int k:used) remap[k]=-1;
    job.offset=int(used.size());
    if (cap) job.original=std::move(used);
    auto build=[](void *data) {
        auto &job=*static_cast<Opening *>(data);
        auto &dst=*job.surface.ptr();
        if (!job.original.empty()) {
            auto loops=dst.rings(job.cut.lips,job.original);
            dst.cap(loops,job.cut.path,job.kind,job.cut.id,job.cut.zone,job.loose,dst.cells[0].faces,job.replaced);
            return;
        }
        if (job.cut.floor.empty()) dst.seal(job.cut);
        else dst.bed(job.cut);
        dst.round_tissue(dst.cells[0].faces,0,job.offset,false,&job.replaced);
    };
    auto *pool=WorkerThreadPool::get_singleton();
    if (pool) job.task=pool->add_native_task(build,&job,true);
    if (job.task<0) build(&job);
}

void WoundMesh::Opening::finish() {
    if (task>=0) {
        WorkerThreadPool::get_singleton()->wait_for_task_completion(task);
        task=-1;
    }
}

void WoundMesh::publish_opening(Opening &job,std::vector<Face> *target) {
    if (job.surface.is_null()) return;
    job.finish();
    auto &src=*job.surface.ptr();
    if (target==&cells[cavity].faces) cells[cavity].dirty=true;
    int offset=int(vertices.size())-job.offset;
    vertices.insert(vertices.end(),src.vertices.begin()+job.offset,src.vertices.end());
    world.insert(world.end(),src.world.begin()+job.offset,src.world.end());
    remap.resize(vertices.size(),-1);
    if (target) {
        target->reserve(target->size()+src.cells[0].faces.size());
        for (auto f:src.cells[0].faces) {
            for (int &k:f.v) k+=offset;
            target->push_back(f);
        }
    }
    job.surface.unref();
}

// Only the original vertices are referenced by the rest-space skin atlas.
// Remap live extensions without changing the order of the original mesh.
void WoundMesh::compact() {
    std::fill(remap.begin()+skin_count,remap.end(),-1);
    auto mark=[&](int i){ if (i>=skin_count) remap[i]=0; };
    for (const auto &cell:cells) {
        if (cell.material!=CAVITY && !cell.regroup && cell.splits.empty()) continue;
        for (const auto &f:cell.faces) for (int i:f.v) mark(i);
    }
    for (const auto &c:contours) for (const Lip &e:c.second.edges) {
        mark(e.a);
        mark(e.b);
    }
    for (const auto &c:contours) for (const auto &f:c.second.floor)
        for (int i:f.v) mark(i);
    int next=skin_count;
    for (int k=skin_count;k<int(vertices.size());++k) if (remap[k]==0) {
        remap[k]=next;
        if (k!=next) {
            vertices[next]=vertices[k];
            world[next]=world[k];
        }
        ++next;
    }
    auto move=[&](int &i){ if (i>=skin_count) i=remap[i]; };
    for (auto &tile:cells) {
        if (tile.material!=CAVITY && !tile.regroup && tile.splits.empty()) continue;
        for (auto &face:tile.faces) for (int &i:face.v) move(i);
        for (auto &region:tile.regions) if (region.split) region.dirty=true;
        tile.regroup=true;
    }
    for (auto &c:contours) for (auto &e:c.second.edges) {
        move(e.a);
        move(e.b);
    }
    for (auto &c:contours) for (auto &f:c.second.floor)
        for (int &i:f.v) move(i);
    vertices.resize(next); world.resize(next); remap.resize(next);
    std::fill(remap.begin()+skin_count,remap.end(),-1);
}
}

