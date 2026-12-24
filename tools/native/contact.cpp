#include "contact.hpp"
#include <godot_cpp/core/class_db.hpp>
#include <algorithm>
#include <unordered_set>
#include <godot_cpp/classes/worker_thread_pool.hpp>

namespace viscera {
void ContactSkin::_bind_methods() {
    ClassDB::bind_method(D_METHOD("budget"),&ContactSkin::budget);
    ClassDB::bind_method(D_METHOD("bind_surface","points","joints","weights","index","cell"),&ContactSkin::bind_surface);
    ClassDB::bind_method(D_METHOD("retain_surface","live"),&ContactSkin::retain_surface);
    ClassDB::bind_method(D_METHOD("conflicts","motions"),&ContactSkin::conflicts);
    ClassDB::bind_method(D_METHOD("conflict","displacement"),&ContactSkin::conflict);
    ClassDB::bind_method(D_METHOD("configure_barriers","frames","sizes"),&ContactSkin::configure_barriers);
    ClassDB::bind_method(D_METHOD("barriers","center"),&ContactSkin::barriers);
    ClassDB::bind_method(D_METHOD("barrier","frame","half"),&ContactSkin::barrier);
    ClassDB::bind_method(D_METHOD("compliance","weights"),&ContactSkin::compliance);
    ClassDB::bind_method(D_METHOD("displaced","motion"),&ContactSkin::displaced);
    ClassDB::bind_method(D_METHOD("project","parents","dt"),&ContactSkin::project);
    ClassDB::bind_method(D_METHOD("start_update","bones","dt","reset"),&ContactSkin::start_update);
    ClassDB::bind_method(D_METHOD("queue_probe","frame","half","drum","forward","lateral","velocity","angular","gap","shell","need_exit"),&ContactSkin::queue_probe);
    ClassDB::bind_method(D_METHOD("next_probe","limit"),&ContactSkin::next_probe);
    ClassDB::bind_method(D_METHOD("dispatch","center"),&ContactSkin::dispatch);
    ClassDB::bind_method(D_METHOD("finish"),&ContactSkin::finish);
    ClassDB::bind_method(D_METHOD("update","bones","dt","reset"),&ContactSkin::update);
    ClassDB::bind_method(D_METHOD("probe","frame","half","drum","forward","lateral","velocity","angular","gap","shell","need_exit"),&ContactSkin::probe,DEFVAL(true));
}

int ContactSkin::bind_surface(const PackedVector3Array &points,const PackedInt32Array &joints,
    const PackedFloat32Array &weights,const PackedInt32Array &index,float cell) {
    finish();
    consumed=queued=ready=0;
    prefetched=false;
    sample.clear();
    count=0;
    source_count=int(points.size());
    initial=true;
    if (points.size()*4!=weights.size() || joints.size()!=weights.size()) return -1;
    const auto *v=points.ptr();
    const auto *j=joints.ptr();
    const auto *w=weights.ptr();
    const auto *map=index.ptr();
    cell=std::max(.004f,cell);
    std::unordered_set<uint64_t> cells;
    for (int i=0;i<points.size();++i) {
        const auto g=(v[i]/cell).floor();
        auto key=uint64_t(g.x+65536)+(uint64_t(g.y+65536)<<21)+(uint64_t(g.z+65536)<<42);
        if (!cells.insert(key).second) continue;
        Sample s;
        s.source=i;
        s.p=v[i];
        float sum=0;
        for (int k=0;k<4;++k) {
            if (j[4*i+k]<0 || j[4*i+k]>=index.size()) return -1;
            s.bone[k]=map[j[4*i+k]];
            if (s.bone[k]<0) return -1;
            count=std::max(count,s.bone[k]+1);
            s.w[k]=w[4*i+k];
            sum+=s.w[k];
        }
        if (sum<=.001f) continue;
        for (float &f:s.w) f/=sum;
        sample.push_back(s);
    }
    world.resize(sample.size());
    transforms.resize(count);
    rebuild_groups();
    correction.assign(count,Vector3());
    yield.assign(count,0.f);
    return int(world.size());
}

#if defined(__SSE2__) && !defined(REAL_T_IS_DOUBLE)
void ContactSkin::refit_quads(int begin,int end) {
    for (int i=begin;i<end;++i) {
        const Vector3 &p=world[i].p;
        auto &q=coords[i/4];
        q.x[i%4]=p.x;
        q.y[i%4]=p.y;
        q.z[i%4]=p.z;
    }
}
#endif

void ContactSkin::rebuild_groups() {
#if defined(__SSE2__) && !defined(REAL_T_IS_DOUBLE)
    static_assert(BLOCK%4==0);
    coords.resize((world.size()+3)/4);
    refit_quads(0,int(world.size()));
#endif
    groups.clear();
    for (unsigned i=0;i<world.size();i+=BLOCK) {
        groups.push_back({{},{},int(i),int(std::min<size_t>(world.size(),i+BLOCK))});
    }
}

// Cuts are cumulative until the scene reloads. Preserve velocity history
// for every surviving point, with no branches in the per-tick skinning loop.
int ContactSkin::retain_surface(const PackedByteArray &live) {
    finish();
    consumed=queued=ready=0;
    prefetched=false;
    if (live.size()!=source_count) return -1;
    const auto *mask=live.ptr();
    size_t dst=0;
    for (size_t i=0;i<sample.size();++i) if (mask[sample[i].source]) {
        if (dst!=i) {
            sample[dst]=sample[i];
            world[dst]=world[i];
        }
        ++dst;
    }
    if (dst==world.size()) return int(dst);
    sample.resize(dst);
    world.resize(dst);
    surfaces.clear();
    nearby.clear();
    patch.clear();
    rebuild_groups();
    for (auto &g:groups) {
        g.lo=g.hi=world[g.first].p;
        for (int j=g.first+1;j<g.end;++j) {
            g.lo=g.lo.min(world[j].p);
            g.hi=g.hi.max(world[j].p);
        }
    }
    refit_branches();
    return int(dst);
}

// Contiguous spans skip distant groups without sorting the samples.
void ContactSkin::refit_branches() {
    constexpr int width=8;
    const int size=int(groups.size());
    branches.resize((size+width-1)/width);
    for (int k=0;k<size;k+=width) {
        Group &g=branches[k/width];
        g.first=k;
        g.end=std::min(size,k+width);
        g.lo=groups[k].lo;
        g.hi=groups[k].hi;
        for (int i=k+1;i<g.end;++i) {
            g.lo=g.lo.min(groups[i].lo);
            g.hi=g.hi.max(groups[i].hi);
        }
    }
}

ContactSkin::~ContactSkin() {
    finish();
}

void ContactSkin::update(const Array &bones,float dt,bool reset) {
    start_update(bones,dt,reset);
    finish();
}

void ContactSkin::start_update(const Array &bones,float dt,bool reset) {
    finish();
    consumed=queued=ready=0;
    prefetched=false;
    if (dt<=0 || bones.size()<count) return;
    timer.clear(0,5);
    timer.add(3,int(world.size()));
    surfaces.clear();
    nearby.clear();
    if (reset) std::fill(correction.begin(),correction.end(),Vector3());
    interval=dt;
    for (int i=0;i<count;++i) transforms[i]=bones[i];
#if defined(__SSE2__) && !defined(REAL_T_IS_DOUBLE)
    // Skin xyz together. Store column-major matrices once per joint,
    // retaining the order of the four influences and their additions.
    columns.resize(count);
    auto wide=[](Vector3 v){return _mm_set_ps(0.f,v.z,v.y,v.x);};
    for (int i=0;i<count;++i) {
        const auto &t=transforms[i];
        for (int k=0;k<3;++k) _mm_store_ps(columns[i].col[k],wide(t.basis.get_column(k)));
        _mm_store_ps(columns[i].col[3],wide(t.origin));
    }
#endif
    // Main-thread query snapshots can be collected during skinning.
    if (groups.size()>=256) {
        constexpr unsigned tasks=12;
        span=(groups.size()+tasks-1)/tasks;
        reset_frame=reset;
        producers.store(tasks+1,std::memory_order_relaxed);
        auto job=[](void *data,uint32_t k) {
            auto *self=static_cast<ContactSkin *>(data);
            auto first=k*self->span;
            self->skin_groups(first,std::min(self->groups.size(),first+self->span),self->interval,self->reset_frame);
            self->release_producer();
        };
        skin_job=WorkerThreadPool::get_singleton()->add_native_group_task(job,this,tasks,5,true);
    } else {
        skin_groups(0,groups.size(),dt,reset);
        refit_branches();
        initial=false;
    }
}

void ContactSkin::finish_skin() {
    if (skin_job<0) return;
    WorkerThreadPool::get_singleton()->wait_for_group_task_completion(skin_job);
    skin_job=-1;
    if (!submitted) {
        refit_branches();
        initial=false;
    }
    submitted=false;
}

void ContactSkin::finish() {
    finish_skin();
    if (probe_job<0) return;
    WorkerThreadPool::get_singleton()->wait_for_group_task_completion(probe_job);
    probe_job=-1;
}

void ContactSkin::queue_probe(Transform3D frame,Vector3 half,bool drum,Vector3 forward,Vector3 lateral,Vector3 velocity,Vector3 angular,float gap,const Ref<DrumShell> &shell,bool need_exit) {
    if (submitted || probe_job>=0) finish();
    if (requests.size()<=queued) requests.emplace_back();
    auto &entry=requests[queued++];
    entry.input={frame,half,forward,lateral,velocity,angular,gap,drum,need_exit,shell};
}

void ContactSkin::dispatch(Vector3 center) {
    if (submitted || probe_job>=0) finish();
    if (initial && skin_job<0) return;
    ready=queued;
    prepare_walls(center);
    if (skin_job>=0) {
        submitted=true;
        release_producer();
    } else {
        schedule_probes();
    }
}

void ContactSkin::release_producer() {
    // All range writes and the complete ordered request list are visible
    // here. No worker waits for another worker, including on a single core.
    if (producers.fetch_sub(1,std::memory_order_acq_rel)!=1) return;
    refit_branches();
    initial=false;
    schedule_probes();
}

void ContactSkin::schedule_probes() {
    auto work=[](void *data,uint32_t i) {
        auto *self=static_cast<ContactSkin *>(data);
        if (i<self->ready) {
            auto &q=self->requests[i];
            self->evaluate(q.input,q.output);
            return;
        }
        size_t id=self->visible_walls[i-self->ready];
        const auto &wall=self->walls[id];
        auto &points=self->wall_patches[id];
        points.clear();
        self->collect_wall(wall.frame,wall.half,points);
    };
    const int amount=int(ready+visible_walls.size());
    if (!amount) return;
    probe_job=WorkerThreadPool::get_singleton()->add_native_group_task(work,this,amount,std::min(6,amount),true);
}

void ContactSkin::skin_groups(size_t begin,size_t end,float dt,bool reset) {
#if defined(__SSE2__) && !defined(REAL_T_IS_DOUBLE)
    auto xyz=[](__m128 v){
        alignas(16) float out[4];
        _mm_store_ps(out,v);
        return Vector3(out[0],out[1],out[2]);
    };
    const bool clear=reset || initial;
    for (size_t j=begin;j<end;++j) {
        auto &g=groups[j];
        auto lo=_mm_set1_ps(1.e20f),hi=_mm_set1_ps(-1.e20f);
        auto apply=[&](int i) {
            const auto &s=sample[i];
            const auto x=_mm_set1_ps(s.p.x),y=_mm_set1_ps(s.p.y),z=_mm_set1_ps(s.p.z);
            auto sum=_mm_setzero_ps();
            for (int k=0;k<4;++k) if (s.w[k]>0) {
                const auto &m=columns[s.bone[k]].col;
                auto v=_mm_add_ps(_mm_mul_ps(_mm_load_ps(m[0]),x),_mm_mul_ps(_mm_load_ps(m[1]),y));
                v=_mm_add_ps(v,_mm_mul_ps(_mm_load_ps(m[2]),z));
                v=_mm_add_ps(v,_mm_load_ps(m[3]));
                sum=_mm_add_ps(sum,_mm_mul_ps(v,_mm_set1_ps(s.w[k])));
            }
            auto &pt=world[i];
            pt.prior=clear?xyz(sum):pt.p;
            pt.p=xyz(sum);
            lo=_mm_min_ps(lo,sum); hi=_mm_max_ps(hi,sum);
            return sum;
        };
        int i=g.first;
        for (;i+4<=g.end;i+=4) {
            auto a=apply(i),b=apply(i+1),c=apply(i+2),d=apply(i+3);
            _MM_TRANSPOSE4_PS(a,b,c,d);
            auto &q=coords[i/4];
            _mm_store_ps(q.x,a);
            _mm_store_ps(q.y,b);
            _mm_store_ps(q.z,c);
        }
        for (;i<g.end;++i) apply(i);
        g.lo=xyz(lo); g.hi=xyz(hi);
    }
#else
    for (size_t j=begin;j<end;++j) {
        auto &g=groups[j];
        Vector3 lo(1.e20f,1.e20f,1.e20f),hi=-lo;
        for (int i=g.first;i<g.end;++i) {
            const Sample &s=sample[i];
            Vector3 p;
            for (int k=0;k<4;++k) if (s.w[k]>.0f) p+=transforms[s.bone[k]].xform(s.p)*s.w[k];
            auto &pt=world[i];
            pt.prior=(reset || initial)?p:pt.p;
            pt.p=p;
            lo=lo.min(p); hi=hi.max(p);
        }
        g.lo=lo; g.hi=hi;
    }
#endif
}

float ContactSkin::separate(const std::vector<Nearby> &patch,const Vector3 &direction,const Vector3 &half,bool drum,float limit) const {
    // Translation intervals from the linear half-space and radial
    // constraints. A second pass also sees points just beyond a concavity.
    const Vector3 d=-direction;
    float move=0;
    const float a=d.x*d.x+d.z*d.z;
    for (int iter=0;iter<3;iter++) {
        const float was=move;
        for (auto &entry:patch) {
            const Vector3 p=entry.q;
            Vector3 at=p+d*move;
            if (std::abs(at.y)>=half.y || std::abs(at.x)>=half.x || std::abs(at.z)>=half.z) continue;
            float t=limit;
            if (std::abs(d.y)>.00001f) t=std::min(t,(std::copysign(half.y,d.y)-p.y)/d.y);
            if (drum) {
                if (at.x*at.x+at.z*at.z>=half.x*half.x) continue;
                if (a>.000001f) {
                    const float b=p.x*d.x+p.z*d.z;
                    const float disc=b*b-a*(p.x*p.x+p.z*p.z-half.x*half.x);
                    t=std::min(t,(std::sqrt(std::max(.0f,disc))-b)/a);
                }
            } else {
                if (std::abs(d.x)>.00001f)t=std::min(t,(std::copysign(half.x,d.x)-p.x)/d.x);
                if (std::abs(d.z)>.00001f)t=std::min(t,(std::copysign(half.z,d.z)-p.z)/d.z);
            }
            move=std::max(move,t+.0001f);
            if (move>=limit) return limit;
        }
        if (move<=was+.0001f) break;
    }
    return move;
}

PackedVector3Array ContactSkin::probe(Transform3D frame,Vector3 half,bool drum,Vector3 forward,Vector3 lateral,Vector3 velocity,Vector3 angular,float gap,const Ref<DrumShell> &shell,bool need_exit) {
    Timing<5>::Mark timing(timer,0);
    finish();
    PackedVector3Array result;
    if (initial) return result;
    // A previous member of a compound can already have applied an impulse.
    // Use the prefetched result only when the complete inputs still match.
    Output *answer=&immediate;
    if (consumed<ready) {
        auto &query=requests[consumed++];
        const auto &s=query.input;
        if (s.frame==frame && s.half==half && s.forward==forward && s.lateral==lateral &&
                s.velocity==velocity && s.angular==angular && s.gap==gap && s.drum==drum &&
                s.need_exit==need_exit && s.shell==shell) answer=&query.output;
    }
    if (answer==&immediate)
        evaluate({frame,half,forward,lateral,velocity,angular,gap,drum,need_exit,shell},immediate);
    append_patch(frame,half,drum,shell,*answer);
    if (answer->n) {
        result.resize(answer->n);
        std::copy_n(answer->points.data(),answer->n,result.ptrw());
    }
    return result;
}

void ContactSkin::append_patch(const Transform3D &frame,Vector3 half,bool drum,const Ref<DrumShell> &shell,Output &result) {
    patch.swap(result.patch);
    if (!patch.empty()) {
        auto begin=uint32_t(nearby.size());
        nearby.insert(nearby.end(),patch.begin(),patch.end());
        surfaces.push_back({frame.basis,half,{},begin,uint32_t(nearby.size()),drum,
            frame.origin.y<.188f && (!drum || (shell.is_valid() && shell->reduction()>.623f)),false,shell});
    }
}

// Only velocities can change between members of a compound during this
// step. Skip an impulse callback only when *no sample* reaches the surface,
// regardless of velocity. The wider patch still contributes to projection.
int ContactSkin::next_probe(int limit) {
    finish();
    while (consumed<ready && int(consumed)<limit) {
        auto &q=requests[consumed];
        if (q.output.touching) return int(consumed);
        append_patch(q.input.frame,q.input.half,q.input.drum,q.input.shell,q.output);
        ++consumed;
    }
    return -1;
}

// Workers never touch the scene or the ordered solver. Each evaluates one
// complete rigid shape and keeps the original sample summation order.
void ContactSkin::evaluate(const Inputs &input,Output &result) const {
    const auto &frame=input.frame;
    const auto &half=input.half, &forward=input.forward, &lateral=input.lateral;
    const auto &velocity=input.velocity, &angular=input.angular;
    const auto &shell=input.shell;
    const auto gap=input.gap;
    const bool drum=input.drum,need_exit=input.need_exit;
    auto &patch=result.patch;
    patch.clear();
    result.n=0;
    result.touching=false;
    const Basis inv=frame.basis.transposed();
    Vector3 ext;
    for (int i=0;i<3;i++) ext[i]=frame.basis.rows[i].abs().dot(half)+gap+.131f;
    float total=0,speed=0,depth=-gap;
    Vector3 support,normal,incident;
    const float reach=gap+.13f;
    candidates(frame.origin,ext,inv,half+Vector3(reach,reach,reach),[&](const SurfacePoint &pt) {
        const Vector3 delta=pt.p-frame.origin;
        if (std::abs(delta.y)>ext.y || std::abs(delta.z)>ext.z || std::abs(delta.x)>ext.x) return;
        const Vector3 q=inv.xform(delta);
        const Vector3 edge=q.abs()-half;
        if (edge.y>gap+.13f || edge.x>gap+.13f || edge.z>gap+.13f) return;
        Vector3 n;
        float sdf;
        if (drum) {
            const float rho=std::sqrt(q.x*q.x+q.z*q.z);
            sdf=std::max(rho-half.x,edge.y);
            if (sdf>gap+.132f) return;
            if (edge.y>rho-half.x) n.y=std::copysign(1.f,q.y);
            else if (rho>.00001f) n=Vector3(q.x/rho,0,q.z/rho);
        } else {
            const int axis=edge.max_axis_index();
            n[axis]=std::copysign(1.f,q[axis]);
            sdf=edge[axis];
        }
        if (drum && shell.is_valid() && shell->yielded() && sdf<gap) {
            float true_gap=shell->distance_within(q,gap);
            if (true_gap<gap && (shell->reduction()>0.f || true_gap>sdf+.0002f)) n=shell->gradient(q);
            sdf=true_gap;
        }
        patch.push_back({q,uint32_t(&pt-world.data())});
        if (sdf>=gap) return;
        result.touching=true;
        depth=std::max(depth,-sdf);
        const Vector3 axis=-frame.basis.xform(n);
        // Preserve the displacement for every surviving point, but only
        // divide by the interval for samples that actually transfer force.
        const Vector3 speed_at_point=(pt.p-pt.prior)/interval;
        const Vector3 dv=speed_at_point-velocity-angular.cross(delta);
        const float incoming=std::clamp(axis.dot(dv),.0f,17.f);
        float weight=(gap-sdf)*(.42f+incoming);
        support+=pt.p*weight;
        normal+=axis*weight;
        incident+=speed_at_point*weight;
        speed+=incoming*weight;
        total+=weight;
    });
    if (total<.00001f) return;
    support/=total;
    normal.normalize();
    incident/=total;
    speed/=total;
    result.push_back(support);
    result.push_back(normal);
    result.push_back(incident);
    result.push_back(Vector3(depth,speed,float(patch.size())));
    if (!need_exit) return;
    if (!drum) {
        // A loose slat may flip through a hand between two Jolt queries.
        // Look for a separating translation along the board's faces and
        // direction of motion. A board on the floor stays load-bearing.
        if (depth < .003f || frame.origin.y < .092f) return;
        const Vector3 faces[]={normal,incident.normalized(),forward,
            frame.basis.get_column(1),-frame.basis.get_column(1),
            frame.basis.get_column(2),-frame.basis.get_column(2),
            frame.basis.get_column(0),-frame.basis.get_column(0)};
        for (auto axis:faces) {
            if (axis.length_squared()<.8f) continue;
            const float amount=separate(patch,inv.xform(axis),half+Vector3(.007f,.007f,.007f),false,.141f);
            result.push_back(axis*(amount+.00001f));
        }
        return;
    }
    const Vector3 up=Vector3(0,1,0);
    const Vector3 n=normal.slide(up).normalized();
    const Vector3 travel=incident.slide(up).normalized();
    const Vector3 escape=(n*.72f+forward*.458f+travel*.28f).normalized();
    const float limit=.39f;
    Vector3 growth(.008f,.008f,.008f);
    const Vector3 options[]={
        n,escape,forward,(forward+lateral*.624f).normalized(),
        (forward-lateral*.624f).normalized(),lateral,-lateral,
        (forward+lateral*1.83f).normalized(),(forward-lateral*1.83f).normalized(),
        travel,-forward
    };
    for (auto vec:options) {
        if (vec.length_squared()<.8f) continue;
        const float amount=separate(patch,inv.xform(vec),half+growth,true,limit);
        result.push_back(vec*(amount+.00001f));
    }
}
}
