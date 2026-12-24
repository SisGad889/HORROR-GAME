#include "fluid.hpp"
#include <cstring>
#include "pages.hpp"
#include <godot_cpp/classes/worker_thread_pool.hpp>
#include <godot_cpp/core/class_db.hpp>

namespace viscera {

void BloodField::_bind_methods() {
    ClassDB::bind_method(D_METHOD("budget"),&BloodField::budget);
    ClassDB::bind_method(D_METHOD("flush_jobs"),&BloodField::flush_jobs);
    ClassDB::bind_method(D_METHOD("clear"),&BloodField::clear);
    ClassDB::bind_method(D_METHOD("configure","max_particles","cohesion","viscosity","seed"),&BloodField::configure);
    ClassDB::bind_method(D_METHOD("take_coatings"),&BloodField::take_coatings);
    ClassDB::bind_method(D_METHOD("set_view","planes","inside"),&BloodField::set_view);
    ClassDB::bind_method(D_METHOD("move_rigid","index","transform","velocity","angular"),&BloodField::move_rigid);
    ClassDB::bind_method(D_METHOD("attach_shell","index","shell"),&BloodField::attach_shell);
    ClassDB::bind_method(D_METHOD("add_shape","transform","size","cylinder"),&BloodField::add_shape);
    ClassDB::bind_method(D_METHOD("move_shape","index","transform","velocity"),&BloodField::move_shape);
    ClassDB::bind_method(D_METHOD("enable_shape","index","active"),&BloodField::enable_shape);
    ClassDB::bind_method(D_METHOD("emit_stream","from","to","velocity","ml","spread","strand","core"),&BloodField::emit_stream,DEFVAL(false));
    ClassDB::bind_method(D_METHOD("set_throat","sections","columns"),&BloodField::set_throat,DEFVAL(1));
    ClassDB::bind_method(D_METHOD("prepare_step","dt","substeps"),&BloodField::prepare_step);
    ClassDB::bind_method(D_METHOD("start_step","dt","substeps"),&BloodField::start_step);
    ClassDB::bind_method(D_METHOD("finish_step"),&BloodField::finish_step);
    ClassDB::bind_method(D_METHOD("prepare_surface","alpha"),&BloodField::prepare_surface);
    ClassDB::bind_method(D_METHOD("step","dt","substeps","alpha"),&BloodField::step,DEFVAL(-1.f));
    ClassDB::bind_method(D_METHOD("draw_stream","alpha"),&BloodField::draw_stream);
    ClassDB::bind_method(D_METHOD("visible_buffer","alpha","meshed"),&BloodField::visible_buffer);
    ClassDB::bind_method(D_METHOD("instance_counts"),&BloodField::instance_counts);
    ClassDB::bind_method(D_METHOD("draw_buffer","alpha","meshed"),&BloodField::draw_buffer,DEFVAL(false));
    ClassDB::bind_method(D_METHOD("record_contact","enabled"),&BloodField::record_contact);
    ClassDB::bind_method(D_METHOD("take_prints"),&BloodField::take_prints);
    ClassDB::bind_method(D_METHOD("take_impacts"),&BloodField::take_impacts);
    ClassDB::bind_method(D_METHOD("set_scatter","on"),&BloodField::set_scatter);
    ClassDB::bind_method(D_METHOD("stream_pages","patches"),&BloodField::stream_pages);
    ClassDB::bind_method(D_METHOD("take_film"),&BloodField::take_film);
    ClassDB::bind_method(D_METHOD("page_limit"),&BloodField::page_limit);
    ClassDB::bind_method(D_METHOD("page_size"),&BloodField::page_size);
    ClassDB::bind_method(D_METHOD("present_film","layers","patches"),&BloodField::present_film);
    ClassDB::bind_method(D_METHOD("bind_coating","index","texture"),&BloodField::bind_coating);
    ClassDB::bind_method(D_METHOD("metrics","measure_storage"),&BloodField::metrics);
}

BloodField::BloodField() : buckets(HASH_SIZE,-1) {
    drops.reserve(max_count);
    fragments.reserve(128);
}

BloodField::~BloodField() {
    flush_jobs();
    if (spreading.worker.joinable()) {
        {
            std::lock_guard lock(spreading.mutex);
            spreading.stop=true;
        }
        spreading.changed.notify_one();
        spreading.worker.join();
    }
}

void BloodField::flush_jobs() {
    finish_step();
    join_prediction();
    join_surface();
    join_film();
}

void BloodField::clear() {
    flush_jobs();
    throat_changed=false;
    drops.clear(); fragments.clear(); impacts.clear(); prints.clear();
    throat.clear(); previous_throat.clear(); breadth=1;
    film.clear();
    for (auto &c:solids) {
        c.coat.reset();
        c.previous=c.origin;
        c.previous_rotation=c.rotation;
    }
    drips=in_motion=0;
    coat_clock=0;
    injected=deposited=lost=deferred=adhered=0.;
    merges=0;
    hits=secondaries=peak=links=checks=0;
    next_id=1;
}

void BloodField::configure(int max_particles,float stickiness,float drag,int seed) {
    join_surface();
    join_prediction();
    max_count=std::clamp(max_particles,64,20000);
    drops.reserve(max_count);
    cohesion=std::clamp(stickiness,0.f,1.f);
    viscosity=std::clamp(drag,0.f,.85f);
    rng.seed(uint32_t(seed));
}

int BloodField::add_shape(Transform3D transform,Vector3 size,bool cylinder) {
    finish_step();
    Collider c;
    c.origin=transform.origin;
    c.rotation=transform.basis.orthonormalized();
    c.inverse=c.rotation.transposed();
    c.half=(size.abs()*.5f).max(Vector3(.0005f,.0005f,.0005f));
    c.previous=c.from=c.to=c.origin;
    c.previous_rotation=c.rotation;
    c.start_inverse=c.end_inverse=c.inverse;
    c.cylinder=cylinder;
    for (int i=0;i<3;++i) c.bounds[i]=c.rotation.rows[i].abs().dot(c.half);
    c.sweep_origin=c.origin;
    c.sweep_bounds=c.bounds;
    solids.push_back(std::move(c));
    return int(solids.size())-1;
}

void BloodField::attach_shell(int index,const Ref<DrumShell> &shell) {
    finish_step();
    if (index>=0 && index<int(solids.size()) && solids[index].cylinder) solids[index].shell=shell;
}

void BloodField::enable_shape(int index,bool active) {
    finish_step();
    if (index>=0 && index<int(solids.size())) solids[index].active=active;
}

void BloodField::move_shape(int index,Transform3D transform,Vector3 velocity) {
    move_rigid(index,transform,velocity,Vector3());
}

void BloodField::move_rigid(int index,Transform3D transform,Vector3 velocity,Vector3 angular) {
    finish_step();
    if (index<0 || index>=int(solids.size())) return;
    Collider &c=solids[index];
    if (!c.moving) dynamic.push_back(index);
    c.moving=true;
    c.angular=angular;
    if (c.previous.distance_squared_to(transform.origin)>4.f) {
        c.previous=transform.origin;
        c.previous_rotation=transform.basis.orthonormalized();
    }
    c.origin=transform.origin;
    c.velocity=velocity;
    c.rotation=transform.basis.orthonormalized();
    c.inverse=c.rotation.transposed();
    const Vector3 half=c.shell.is_valid()?c.shell->bounds():c.half;
    for (int i=0;i<3;++i) c.bounds[i]=c.rotation.rows[i].abs().dot(half);
}

float BloodField::uniform(float a,float b) {
    return std::uniform_real_distribution<float>(a,b)(rng);
}

BloodField::Particle BloodField::particle(Vector3 p,Vector3 v,float ml,int split,int strand) {
    Particle a;
    a.p=a.old=p;
    a.v=v;
    a.radius=std::cbrt(ml*2.38732415e-7f);
    a.ml=ml;
    a.tint=uniform(.12f,.97f);
    a.split=split;
    a.strand=strand;
    a.serial=next_id++;
    return a;
}

void BloodField::set_throat(const PackedVector4Array &sections,int columns) {
    finish_step();
    if (columns<1 || columns>32 || sections.size()%columns) return;
    join_surface();
    if (breadth!=columns) throat.clear();
    breadth=columns;
    throat_changed=true;
    previous_throat=throat;
    throat=sections;
}

void BloodField::emit_stream(Vector3 from,Vector3 to,Vector3 v,float ml,float spread,int strand,bool core) {
    if (!from.is_finite() || !to.is_finite() || !v.is_finite() || !std::isfinite(ml) || ml<=0.f) return;
    if (pending) {
        queued.push_back({from,to,v,ml,spread,strand,core});
        return;
    }
    join_surface();
    forecast.valid=false;
    injected+=ml;
    const bool mist=strand<0;
    Vector3 axis=v.length_squared()>.0001f ? v.normalized() : Vector3(0,-1,0);
    Vector3 x=axis.cross(std::abs(axis.y)<.9f ? Vector3(0,1,0):Vector3(1,0,0)).normalized();
    Vector3 y=axis.cross(x);
    const bool cut=strand>=FINE;
    const float sample_ml=mist?.474f:(strand==0?2.731f:(core?7.53f:5.258f));
    const int available=max_count-int(drops.size());
    if (available<=0) {
        // Preserve the total volume and momentum even at the hard limit.
        // Merge with a nearby sample of the same stream when possible.
        Particle *nearest=&drops.back();
        float best=1.e10f;
        const int stride=std::max(1,int(drops.size())/128);
        for (int i=int(drops.size())-1;i>=0;i-=stride) {
            Particle &p=drops[i];
            const float cost=p.p.distance_squared_to(to)+(p.strand==strand?0.f:.012f);
            if (cost<best) { best=cost; nearest=&p; }
        }
        Particle &p=*nearest;
        float ratio=ml/(p.ml+ml);
        p.v=p.v.lerp(v,ratio);
        p.p=p.p.lerp(to,ratio);
        p.ml+=ml;
        p.radius=std::cbrt(p.ml*2.38732415e-7f);
        ++merges;
        return;
    }
    const int n=std::min(available,std::clamp(int(std::ceil(ml/sample_ml)),1,160));
    float sizes[160], total=0.f;
    bool spray[160];
    for (int i=0;i<n;++i) {
        spray[i]=mist || (i+1!=n && uniform(0,1)<(core?.064f:.198f));
        // A broad range of radii in broken spray. Normalising the cubic
        // weights together below assigns every satellite its share of ml.
        if (mist) {
            const float size=uniform(.19f,1.f);
            sizes[i]=size*size*size;
        } else sizes[i]=uniform(.65f,1.37f)*(spray[i]?.137f:1.f);
        total+=sizes[i];
    }
    for (int i=0;i<n;++i) {
        // A moving cut sheds fluid throughout the tick.
        float a=(i+(cut?uniform(.09f,.91f):.5f))/n, phi=uniform(0.f,6.283185f);
        Vector3 outward=(x*std::cos(phi)+y*std::sin(phi))*uniform(.1f,1.f);
        float chunk=ml*sizes[i]/total;
        float speed,lateral;
        if (spray[i]) { speed=uniform(.63f,1.32f); lateral=2.13f; }
        else if (core) { speed=uniform(.915f,1.056f); lateral=.679f; }
        else if (strand==0) { speed=uniform(.84f,1.16f); lateral=.88f; }
        else if (cut) { speed=uniform(.945f,1.055f); lateral=.49f; }
        else { speed=uniform(.971f,1.027f); lateral=.277f; }
        Vector3 velocity=v*speed+outward*spread*lateral;
        float width=mist?.027f:std::clamp(std::sqrt(ml)*.00265f,.002f,core?.034f:.027f);
        drops.push_back(particle(from.lerp(to,a)+outward*width,velocity,chunk,0,spray[i]?0:strand));
        drops.back().core=core && !spray[i];
    }
    peak=std::max(peak,int(drops.size()));
}

int BloodField::hash(int x,int y,int z) {
    // Adjacent cell offsets must give distinct buckets. This linear hash
    // also handles negative coordinates with defined unsigned arithmetic.
    return int((uint32_t(x)+137u*uint32_t(y)+3251u*uint32_t(z))&(HASH_SIZE-1));
}

void BloodField::pairs(float dt,std::vector<Particle> &drops,int &checks,int &links) {
#if defined(__SSE2__) && !defined(REAL_T_IS_DOUBLE)
    if (drops.size()>=256) {packed_pairs(dt,drops,checks,links);return;}
#endif
    std::fill(buckets.begin(),buckets.end(),-1);
    const float h=std::min(dt*120.f,1.f);
    for (int i=0;i<int(drops.size());++i) {
        Particle &a=drops[i];
        const Vector3 c=(a.predicted/KERNEL).floor();
        int cell=hash(int(c.x),int(c.y),int(c.z));
        // Insert after visiting previous cells, so every pair is evaluated
        // once. Pair impulses are equal and opposite in mass space.
        for (int z=-1;z<=1;++z) for (int y=-1;y<=1;++y) for (int x=-1;x<=1;++x) {
            for (int k=buckets[hash(int(c.x)+x,int(c.y)+y,int(c.z)+z)];k>=0;k=drops[k].next) {
                Particle &b=drops[k];
                Vector3 delta=a.predicted-b.predicted;
                float r2=delta.length_squared();
                ++checks;
                if (r2>=KERNEL*KERNEL || r2<1.e-10f) continue;
                float d=std::sqrt(r2);
                float contact=a.radius+b.radius;
                float desired=contact*.872f;
                // Air between free drops transmits neither shear nor tension.
                // Keep the wider smoothing kernel inside a continuous jet.
                const int phase=a.phase()|b.phase();
                if (d>(phase>0?contact:desired*2.9f)) continue;
                float q=1.f-d/(phase>0?contact:KERNEL);
                const bool flowing=phase<0;
                float displacement=(desired-d)*(d<desired ? .3f : (flowing?.061f:.127f)*cohesion)*q*h;
                float wb=b.ml/(a.ml+b.ml), wa=1.f-wb;
                Vector3 force=delta*(displacement/d);
                a.correction+=force*wb;
                b.correction-=force*wa;
                Vector3 viscous=(b.v-a.v)*(viscosity*q*q*h*(flowing?.337f:1.f));
                a.shear+=viscous*wb;
                b.shear-=viscous*wa;
                ++links;
            }
        }
        a.next=buckets[cell];
        buckets[cell]=i;
    }
}

Vector3i BloodField::CollisionGrid::cell(Vector3 p) const {
    p=(p-lower)*CELLS_PER_METRE;
    return Vector3i(std::clamp(int(p.x),0,size.x-1),std::clamp(int(p.y),0,size.y-1),
                    std::clamp(int(p.z),0,size.z-1));
}

void BloodField::bin_colliders(const Vector3 &lower,const Vector3 &upper,float pad) {
    auto &grid=sweep_grid;
    grid.active=false;
    if (nearby.size()<10 || drops.size()<48) return;
    const Vector3 span=(upper-lower)*CollisionGrid::CELLS_PER_METRE;
    if (!span.is_finite() || span[span.max_axis_index()]>512.f) return;
    grid.size=Vector3i(int(span.x)+1,int(span.y)+1,int(span.z)+1);
    const int count=grid.size.x*grid.size.y*grid.size.z;
    if (count>16384) return;
    grid.active=true;
    grid.lower=lower;
    if (int(grid.bins.size())<count) grid.bins.resize(count);
    for (int i=0;i<count;++i) grid.bins[i].clear();
    // At most 24 m/s before the continuous sweep. Expand the obstacle by
    // the whole substep plus the largest drop, so only its start cell is
    // needed. Keep insertion order for contacts exactly on shared edges.
    const Vector3 margin=Vector3(1,1,1)*(pad+.0001f);
    for (int i:nearby) {
        const auto &c=solids[i];
        const Vector3 extent=c.sweep_bounds+margin;
        Vector3i a=grid.cell(c.sweep_origin-extent);
        Vector3i b=grid.cell(c.sweep_origin+extent);
        for (int z=a.z;z<=b.z;++z) for (int y=a.y;y<=b.y;++y)
            for (int x=a.x;x<=b.x;++x) grid.bins[grid.index(x,y,z)].push_back(i);
    }
}

BloodField::Hit BloodField::sweep(const Vector3 &start,const Vector3 &end,float radius) const {
    const Vector3 delta=end-start, mid=(start+end)*.5f;
    const Vector3 extent=delta.abs()*.5f+Vector3(radius,radius,radius);
    Hit best;
    const auto *candidates=&nearby;
    if (sweep_grid.active) {
        const auto cell=sweep_grid.cell(start);
        candidates=&sweep_grid.bins[sweep_grid.index(cell.x,cell.y,cell.z)];
    }
    for (int i:*candidates) {
        const Collider &c=solids[i];
        Vector3 outside=(mid-c.sweep_origin).abs()-extent-c.sweep_bounds;
        if (outside.x>0 || outside.y>0 || outside.z>0) continue;
        // Intersect in material coordinates. In particular a board can hit
        // a slow falling drop broadside or rotate across it between ticks.
        Vector3 p=c.start_inverse.xform(start-c.from);
        Vector3 d=c.end_inverse.xform(end-c.to)-p;
        Vector3 n;
        float low=0.f, high=best.t;
        if (c.cylinder) {
            const Vector3 half=c.shell.is_valid()?c.shell->bounds():c.half;
            const float r=half.x+radius, cap=half.y+radius;
            const float a=d.x*d.x+d.z*d.z;
            const float b=p.x*d.x+p.z*d.z;
            const float f=p.x*p.x+p.z*p.z-r*r;
            if (a>1.e-10f) {
                const float disc=b*b-a*f;
                if (disc<0.f) continue;
                float root=std::sqrt(disc);
                const float t=(-b-root)/a;
                if (t>=0) {
                    low=t;
                    n=Vector3(p.x+d.x*t,0,p.z+d.z*t).normalized();
                }
                high=std::min(high,(-b+root)/a);
            } else if (f>0.f) continue;
            if (std::abs(d.y)>1.e-9f) {
                float ta=(-cap-p.y)/d.y,tb=(cap-p.y)/d.y;
                if (ta>tb) std::swap(ta,tb);
                if (ta>=low) { low=ta; n=Vector3(0,d.y>0?-1.f:1.f,0); }
                high=std::min(high,tb);
            } else if (std::abs(p.y)>cap) continue;
            if (low>high) continue;
            if (n.length_squared()<.5f) {
                Vector3 radial=Vector3(p.x,0,p.z);
                n=cap-std::abs(p.y)<r-radial.length()?Vector3(0,p.y>0?1:-1,0):radial.normalized();
            }
        } else {
            bool miss=false;
            float closest=1.e10f;
            int edge=0;
            for (int axis=0;axis<3;++axis) {
                const float length=c.half[axis]+radius;
                float gap=length-std::abs(p[axis]);
                if (gap<closest) { closest=gap;edge=axis; }
                if (std::abs(d[axis])<1.e-9f) {
                    if (gap<0) { miss=true; break; }
                    continue;
                }
                float ta=(-length-p[axis])/d[axis], tb=(length-p[axis])/d[axis];
                if (ta>tb) std::swap(ta,tb);
                if (ta>=low) {
                    low=ta;
                    n=Vector3();
                    n[axis]=d[axis]>0 ? -1.f : 1.f;
                }
                high=std::min(high,tb);
                if (low>high) { miss=true; break; }
            }
            if (miss) continue;
            if (n.length_squared()<.5f) n[edge]=p[edge]>0?1.f:-1.f;
        }
        if (low>best.t || n.dot(d)>=-.00000001f) continue;
        // Project initial overlaps to the actual face (e.g. at release).
        Vector3 local=p+d*low-n*radius;
        if (c.cylinder && std::abs(n.y)<.5f) {
            local=n*c.half.x+Vector3(0,std::clamp(local.y,-c.half.y,c.half.y),0);
        } else {
            const int axis=n.abs().max_axis_index();
            local[axis]=n[axis]*c.half[axis];
            local=local.min(c.half).max(-c.half);
        }
        Vector3 coating_axis=n;
        Vector3 position=local;
        if (c.shell.is_valid() && c.shell->yielded()) {
            // The analytic cylinder is a broad phase. Bracket and refine the
            // first intersection with the actual buckled sheet. Coatings
            // remain in the original angular chart after a second impact.
            float a=low;
            float b=low;
            bool hit=c.shell->distance(p+d*a)<=radius+.00002f;
            for (int step=1;step<=8 && !hit;step++) {
                b=low+(high-low)*float(step)*.125f;
                hit=c.shell->distance(p+d*b)<=radius;
                if (!hit) a=b;
            }
            if (!hit) continue;
            for (int step=0;step<7 && b>a+.0001f;step++) {
                float t=.5f*(a+b);
                if (c.shell->distance(p+d*t)<=radius) b=t;
                else a=t;
            }
            low=b;
            const Vector3 q=p+d*low;
            n=c.shell->gradient(q);
            if (n.dot(d)>=-.00000001f) continue;
            position=q-n*radius;
            local=c.shell->chart_position(position);
            Vector3 radial=Vector3(local.x,0,local.z);
            coating_axis=(std::abs(local.y)>.382f && radial.length()<.268f && std::abs(n.y)>.57f)?
                Vector3(0,std::copysign(1.f,local.y),0):radial.normalized();
        }
        best.t=low;
        best.surface=i;
        best.axis=coating_axis;
        best.local=local;
        best.normal=c.end_inverse.xform_inv(n);
        best.point=c.to+c.end_inverse.xform_inv(position);
    }
    return best;
}

void BloodField::splash(Particle &p,const Hit &hit) {
    ++hits;
    const Vector3 n=hit.normal;
    auto &collider=solids[hit.surface];
    const Vector3 surface_velocity=collider.velocity+collider.angular.cross(hit.point-collider.to);
    const Vector3 relative=p.v-surface_velocity;
    const float normal_speed=std::max(0.f,-n.dot(relative));
    const bool pipe=solids[hit.surface].cylinder;
    const bool mobile=pipe || n.y<-.5f || collider.moving;
    if (p.ml>.125f && normal_speed>1.f && impacts.size()<192) {
        impacts.push_back(hit.point);
        impacts.push_back(Vector3(normal_speed,p.ml,float(hit.surface)));
    }
    int num=0;
    if (mobile && p.split<2 && normal_speed>1.36f && p.ml>.125f) num=std::min(4,1+int(normal_speed*.31f));
    else if (!mobile && p.split<2 && normal_speed>1.52f && p.ml>.23f) {
        num=std::min(5,1+int(normal_speed*std::sqrt(p.ml)*.31f));
    }
    num=std::max(0,std::min(num,max_count-int(drops.size()+fragments.size())));
    float released=0;
    if (num>0) {
        released=p.ml*std::clamp((mobile?.062f:.042f)*normal_speed,.07f,mobile?.463f:.31f);
        Vector3 u=std::abs(n.y)>.8f ? Vector3(1,0,0).slide(n).normalized() : Vector3(0,1,0).cross(n).normalized();
        Vector3 v=n.cross(u);
        float start=uniform(0,6.283185f);
        for (int i=0;i<num;++i) {
            float theta=start+6.283185f*i/num+uniform(-.27f,.27f);
            float e=std::clamp(normal_speed*.51f,.28f,4.26f);
            Vector3 tangent=(u*std::cos(theta)+v*std::sin(theta))*e*uniform(.34f,1.21f);
            Vector3 vel=p.v.slide(n)*.37f+tangent+n*(e*uniform(.14f,.78f));
            if (mobile) {
                vel=surface_velocity+relative.slide(n)*.452f+tangent*.686f+n*(.216f+e*uniform(.12f,.52f));
            }
            fragments.push_back(particle(hit.point+n*(p.radius+.004f),vel,released/num,p.split+1,0));
            ++secondaries;
        }
    }
    const float rest=p.ml-released;
    if (mobile) {
        deposits.push_back({hit.surface,hit.local,hit.axis,collider.end_inverse.xform(relative),rest});
        adhered+=rest;
        if (collider.moving) ++in_motion;
    }
    else {
        // Preserve the actual surface normal, speed and point before the
        // flow solver spreads the volume across its coarser wet grid.
        if (record_prints && prints.size()<1536 && rest>.137f && normal_speed>1.441f && p.split==0) {
            prints.push_back(hit.point);
            prints.push_back(n*rest);
            prints.push_back(p.v);
        }
        film.stain(hit.point,n,p.v,rest);
        deposited+=rest;
    }
}

void BloodField::predict(float dt,std::vector<Particle> &samples) {
    for (Particle &p:samples) {
        p.v.y-=9.81f*dt;
        p.v*=1.f/(1.f+dt*.000197f*p.v.length()/std::max(.0009f,p.radius));
        p.predicted=p.p+p.v*dt;
        p.shear=p.correction=Vector3();
        p.life+=dt;
    }
}

void BloodField::substep(float dt,float a,float b,bool prepared) {
    Timing<8>::Mark span(timer,0);
    if (drops.empty()) return;
    if (!prepared) predict(dt,drops);
    Vector3 lower=drops.front().p,upper=lower;
    float max_radius=0;
    for (const Particle &p:drops) {
        lower=lower.min(p.p);
        upper=upper.max(p.p);
        max_radius=std::max(max_radius,p.radius);
    }
    // Cull corridor sections and settled objects once per substep.
    span.next(3);
    const float pad=dt*24.f+max_radius;
    Vector3 center=(lower+upper)*.5f,half=(upper-lower)*.5f+Vector3(pad,pad,pad);
    nearby.clear();
    for (int i:dynamic) {
        Collider &c=solids[i];
        if (!c.active) continue;
        c.from=c.previous.lerp(c.origin,a);
        c.to=c.previous.lerp(c.origin,b);
        c.start_inverse=c.previous_rotation.slerp(c.rotation,a).transposed();
        c.end_inverse=c.previous_rotation.slerp(c.rotation,b).transposed();
        c.sweep_origin=(c.from+c.to)*.5f;
        Vector3 bound;
        const Basis rot=c.start_inverse.transposed();
        const Vector3 half=c.shell.is_valid()?c.shell->bounds():c.half;
        for (int j=0;j<3;++j) bound[j]=rot.rows[j].abs().dot(half);
        c.sweep_bounds=bound.max(c.bounds)+(c.to-c.from).abs()*.5f;
    }
    for (int i=0;i<int(solids.size());++i) {
        const Collider &c=solids[i];
        const Vector3 outside=(center-c.sweep_origin).abs()-half-c.sweep_bounds;
        if (c.active && outside.x<=0 && outside.y<=0 && outside.z<=0) nearby.push_back(i);
    }
    bin_colliders(lower,upper,pad);
    span.next(4);
    if (!prepared) pairs(dt,drops,checks,links);
    span.next(5);
    int alive=0;
    fragments.clear();
    // Intersections are independent, but the order of splashes controls
    // the available volume, random stream and the next particle indices.
    constexpr int batch=48;
    const int count=int(drops.size());
    contacts.resize(count);
    process_pages((count+batch-1)/batch,12,[&](int k) {
        for (int i=k*batch;i<std::min(count,(k+1)*batch);++i) {
            Particle &p=drops[i];
            Vector3 u=p.v+p.shear.limit_length(1.34f);
            p.v=(u+p.correction.limit_length(.0034f)/dt).limit_length(24.f);
            p.predicted=p.p+p.v*dt;
            contacts[i]=sweep(p.p,p.predicted,p.radius*.76f);
        }
    });
    for (int i=0;i<count;++i) {
        Particle &p=drops[i];
        const Vector3 q=p.predicted;
        const Hit &hit=contacts[i];
        if (hit.surface>=0) {
            splash(p,hit);
        } else if (p.life>3.74f || q.y< -6.f || !q.is_finite()) {
            lost+=p.ml;
        } else {
            p.p=q;
            drops[alive++]=p;
        }
    }
    drops.resize(alive);
    drops.insert(drops.end(),fragments.begin(),fragments.end());
    peak=std::max(peak,int(drops.size()));
}

void BloodField::advance_coatings(float dt) {
    coat_clock+=dt;
    constexpr float tick=1.f/60.f;
    while (coat_clock>=tick) {
        coat_clock-=tick;
        coated.clear();
        for (int i=0;i<int(solids.size());++i)
            if (solids[i].active && solids[i].coat) coated.push_back(i);
        process_pages(int(coated.size()),12,[&](int i) {
            auto &c=solids[coated[i]];
            c.runoff.clear();
            c.coat->advance(c.inverse.xform(Vector3(0,-1,0)),tick,c.runoff);
        });
        // Preserve the order of drips (and RNG draws) across surfaces.
        for (int i:coated) {
            auto &c=solids[i];
            for (const auto &bead:c.runoff) {
                const bool folded=c.shell.is_valid() && c.shell->yielded();
                Vector3 local=folded?c.shell->material(bead.q):bead.q;
                Vector3 r=c.rotation.xform(local),n=c.rotation.xform(folded?c.shell->gradient(local):bead.n);
                Vector3 p=c.origin+r;
                Vector3 v=c.velocity+c.angular.cross(r)+n*.167f+Vector3(0,-.218f,0);
                if (p.y<.021f && p.y>-.025f) {
                    p.y=0.f;
                    film.stain(p,Vector3(0,1,0),v,bead.ml);
                    deposited+=bead.ml;
                } else if (int(drops.size())<max_count) {
                    float lift=.004f+std::cbrt(bead.ml*2.38732415e-7f);
                    drops.push_back(particle(p+n*lift,v,bead.ml,1,0));
                    peak=std::max(peak,int(drops.size()));
                } else {
                    c.coat->stain(bead.q,bead.n,Vector3(),bead.ml);
                    continue;
                }
                ++drips;
                adhered-=bead.ml;
            }
        }
    }
}

// Pressure in the first substep only depends on the liquid. Compute it
// while the actor solves its limbs. The collision sweep must wait for the
// final poses of every plank and drum, including a press in the same tick.
void BloodField::prepare_step(float dt,int substeps) {
    finish_step();
    join_prediction();
    if (drops.size()<256 || dt<=0 || !std::isfinite(dt)) return;
    forecast.samples=drops;
    forecast.dt=std::min(dt,.05f)/float(std::clamp(substeps,1,6));
    forecast.tests=forecast.couplings=0;
    forecast.valid=true;
    forecast.timer.enabled=timer.enabled;
    forecast.timer.clear(0,6);
    forecast.id=WorkerThreadPool::get_singleton()->add_native_task([](void *object){
        auto *self=static_cast<BloodField *>(object);
        auto &work=self->forecast;
        Timing<8>::Mark span(work.timer,0);
        self->predict(work.dt,work.samples);
        span.next(4);
        self->pairs(work.dt,work.samples,work.tests,work.couplings);
    },this,true);
}

void BloodField::join_prediction() {
    if (forecast.id<0) return;
    WorkerThreadPool::get_singleton()->wait_for_task_completion(forecast.id);
    forecast.id=-1;
    forecast.valid=false;
}

void BloodField::run_step(float dt,int substeps,float alpha,bool overlap) {
    join_surface();
    join_film();
    if (dt<=0.f || !std::isfinite(dt)) return;
    substeps=std::clamp(substeps,1,6);
    dt=std::min(dt,.05f);
    // Keep the last cross section only for the interpolation interval in
    // which the lip closed. A dry mouth must not schedule an empty job.
    if (!throat_changed && throat.is_empty() && !previous_throat.is_empty()) previous_throat.clear();
    throat_changed=false;
    const float h=dt/float(substeps);
    const bool ready=forecast.id>=0 && forecast.valid && forecast.dt==h;
    join_prediction();
    timer.clear(0,6);
    if (overlap && (drops.size()>=128 || film.count()>=12)) {
        pending=true;
        queue_film(dt,substeps,ready);
        return;
    }
    simulate(dt,substeps,ready);
    if (alpha>=0.f) prepare_surface(alpha);
    Timing<8>::Mark span(timer,1);
    if ((alpha>=0.f || overlap) && film.count()>=12) queue_film(dt);
    else film.advance(dt);
}

void BloodField::simulate(float dt,int substeps,bool ready) {
    const float h=dt/float(substeps);
    checks=links=0;
    if (ready) {
        drops.swap(forecast.samples);
        checks=forecast.tests;
        links=forecast.couplings;
        if (timer.enabled) {
            timer.us[0]=forecast.timer.us[0];
            timer.us[4]=forecast.timer.us[4];
        }
    }
    // Independent charts share only the previous depths. Do not write to
    // them from splash() until their work has completed.
    int64_t flow=-1;
    if (coat_clock+dt>=1.f/60.f) {
        coated.clear();
        for (int i=0;i<int(solids.size());++i)
            if (solids[i].active && solids[i].coat) coated.push_back(i);
        if (coated.size()>=12) {
            flow=WorkerThreadPool::get_singleton()->add_native_group_task([](void *data,uint32_t slot) {
                auto &self=*static_cast<BloodField *>(data);
                auto &c=self.solids[self.coated[slot]];
                c.coat->prepare(c.inverse.xform(Vector3(0,-1,0)));
            },this,int(coated.size()),3,true);
        }
    }
    deposits.clear();
    for (Particle &p:drops) p.old=p.p;
    for (int i=0;i<substeps;++i) substep(h,float(i)/substeps,float(i+1)/substeps,i==0 && ready);
    Timing<8>::Mark span(timer,2);
    if (flow>=0) WorkerThreadPool::get_singleton()->wait_for_group_task_completion(flow);
    for (const auto &deposit:deposits) {
        auto &c=solids[deposit.surface];
        if (!c.coat) c.coat=std::make_unique<Coating>(c.half,c.cylinder);
        c.coat->stain(deposit.point,deposit.axis,deposit.relative,deposit.ml);
    }
    advance_coatings(dt);
    for (int i:dynamic) {
        Collider &c=solids[i];
        c.previous=c.origin;
        c.previous_rotation=c.rotation;
    }
}

void BloodField::finish_step() {
    if (!pending) return;
    {
        std::unique_lock lock(spreading.mutex);
        spreading.changed.wait(lock,[&]{return !spreading.computing;});
    }
    pending=false;
    for (const Jet &j:queued) emit_stream(j.from,j.to,j.v,j.ml,j.spread,j.strand,j.core);
    queued.clear();
}

void BloodField::prepare_surface(float alpha) {
    finish_step();
    join_surface();
    if (!throat.is_empty() || !previous_throat.is_empty() || drops.size()>=256) queue_surface(alpha);
}

// The film is independent of airborne particles after the last splash.
// Run both flux and image packing during the remaining gameplay work. The
// coordinator is separate from the page workers so even a pool of one
// worker can always finish a group. Godot images are created on the caller.
void BloodField::queue_film(float dt,int steps,bool prepared) {
    auto &task=spreading;
    if (!task.worker.joinable()) {
        task.worker=std::thread([this] {
            auto &job=spreading;
            std::unique_lock lock(job.mutex);
            while (true) {
                job.changed.wait(lock,[&]{return job.busy || job.stop;});
                if (job.stop) break;
                lock.unlock();
                if (job.steps) {
                    simulate(job.dt,job.steps,job.prepared);
                    lock.lock();
                    job.computing=false;
                    job.changed.notify_one();
                    lock.unlock();
                }
                film.advance(job.dt);
                film.encode();
                lock.lock();
                job.busy=false;
                job.changed.notify_one();
            }
        });
    }
    {
        std::lock_guard lock(task.mutex);
        task.dt=dt;
        task.steps=steps;
        task.prepared=prepared;
        task.computing=steps>0;
        task.busy=true;
    }
    task.changed.notify_one();
}

void BloodField::join_film() {
    finish_step();
    auto &task=spreading;
    if (!task.worker.joinable()) return;
    std::unique_lock lock(task.mutex);
    task.changed.wait(lock,[&]{return !task.busy;});
}

void BloodField::pack(float *data,const Vector3 &p,const Vector3 &direction,float r,float length,float tint,float slender) {
    Vector3 y=direction;
    Vector3 x=(std::abs(y.y)<.9f ? Vector3(0,1,0) : Vector3(1,0,0)).cross(y).normalized();
    Vector3 z=x.cross(y);
    for (int k=0;k<3;++k) {
        data[k*4+0]=x[k]*r;
        data[k*4+1]=y[k]*length;
        data[k*4+2]=z[k]*r;
        data[k*4+3]=p[k];
    }
    data[12]=tint; data[13]=slender; data[14]=r; data[15]=1.f;
}

// Only native arrays and immutable samples are touched by the worker.
// Joining at every mutating entry point also covers recoil, restart, and
// two physics ticks before the next presentation. No draw is delayed a tick.
void BloodField::join_surface() {
    surface.packed=false;
    if (surface.id<0) return;
    WorkerThreadPool::get_singleton()->wait_for_task_completion(surface.id);
    surface.id=-1;
}

void BloodField::queue_surface(float alpha) {
    surface.alpha=alpha;
    surface.n=int(throat.size()); surface.last=int(previous_throat.size());
    surface.rings=throat.ptr(); surface.previous=previous_throat.ptr();
    surface.timer.enabled=timer.enabled;
    surface.id=WorkerThreadPool::get_singleton()->add_native_task([](void *object) {
        auto *self=static_cast<BloodField *>(object);
        auto &task=self->surface;
        self->extract(task.alpha);
        task.meshed=self->skin.has_faces();
        task.instances.resize(self->drops.size()*32);
        task.count=self->pack_drops(task.instances.data(),task.alpha,task.meshed);
    },this,true);
}

Array BloodField::draw_stream(float alpha) {
    finish_step();
    timer.clear(6,8);
    bool available=surface.id>=0 && alpha==surface.alpha;
    join_surface();
    surface.packed=available;
    if (drops.empty() && throat.is_empty() && previous_throat.is_empty()) return Array();
    if (!available) {
        surface.n=int(throat.size()); surface.last=int(previous_throat.size());
        surface.rings=throat.ptr(); surface.previous=previous_throat.ptr();
        surface.timer.enabled=timer.enabled;
        extract(alpha);
    }
    if (timer.enabled) {
        timer.us[6]=surface.timer.us[6];
        timer.us[7]=surface.timer.us[7];
    }
    return skin.pack();
}

void BloodField::extract(float alpha) {
    surface.timer.clear(6,8);
    Timing<8>::Mark cost(surface.timer,6);
    skin.reset();
    // With no air gap between pressure flow and free flight, both sides of
    // the teeth share one implicit surface and the same interpolation phase.
    const int rings=std::max(surface.n,surface.last);
    struct Parcel {
        Vector3 p;
        float radius=0.f,life=1.f,weight=0.f;
        int source=0;
    };
    std::array<Parcel,32> mouth{},last_row{};
    auto span=[this](Vector3 a,Vector3 b,float ra,float rb,float w) {
        const float length=a.distance_to(b);
        if (length>.349f || std::max(ra,rb)<.005f) return;
        const int steps=std::max(1,int(std::ceil(length/.019f)));
        for (int j=1;j<=steps;++j) {
            const float s=float(j)/steps;
            // Stretch thins a parcel until surface tension can no longer
            // bridge it. Stretched drops retain a fine trailing filament.
            const float taper=std::clamp((length-.062f)*3.11f,0.f,.85f);
            const float r=(ra+(rb-ra)*s)*(1.f-taper*s*(1.f-s)*4.f);
            if (r>.005f) skin.add(a.lerp(b,s),r*1.41f,w*std::min(1.f,r*85.f));
        }
    };
    for (int i=0;i<rings;++i) {
        Vector4 a=i<surface.last?surface.previous[i]:surface.rings[i];
        Vector4 b=i<surface.n?surface.rings[i]:surface.previous[i];
        if (i>=surface.last) a.w=0;
        if (i>=surface.n) b.w=0;
        const Vector4 ring=a.lerp(b,alpha);
        const Vector3 pos(ring.x,ring.y,ring.z);
        const int col=i%breadth;
        auto &prior=mouth[col];
        if (i>=breadth) span(prior.p,pos,prior.radius,ring.w,.77f);
        if (col && ring.w>.006f && mouth[col-1].radius>.006f)
            span(mouth[col-1].p,pos,mouth[col-1].radius,ring.w,.56f);
        prior={pos,ring.w,0.f,.85f,0};
    }

    // The lip is a moving weir. Track the cross-section down each
    // material column and across neighbouring columns of the same age.
    // Once a parcel has splashed it has no connection to the falling sheet.
    for (size_t i=0;i<drops.size();) {
        const Particle &first=drops[i++];
        if (!first.core || first.life>.54f) continue;
        Vector3 sum=first.old.lerp(first.p,alpha)*first.ml;
        float volume=first.ml;
        while (i<drops.size() && drops[i].life==first.life &&
               (drops[i].strand==first.strand || !drops[i].core)) {
            const Particle &p=drops[i++];
            if (!p.core) continue;
            sum+=p.old.lerp(p.p,alpha)*p.ml;
            volume+=p.ml;
        }
        const int col=breadth==1?0:(first.strand&31);
        if (col>=breadth || volume<.15f) continue;
        const Vector3 pos=sum/volume;
        const float dz=std::clamp(std::abs(first.v.y)/60.f,.019f,.103f);
        const float radius=std::clamp(1.34f*std::sqrt(volume*1.e-6f/(3.141593f*dz)),.008f,.041f);
        const float weight=std::min(1.f,(.54f-first.life)*6.f)*std::min(1.f,volume*.37f);
        auto &prior=last_row[col];
        if (prior.source==first.strand && prior.life-first.life<.022f &&
            prior.p.distance_squared_to(pos)<.0225f)
            span(prior.p,pos,prior.radius,radius,weight);
        else skin.add(pos,radius*1.38f,weight);
        if (col>0) {
            const auto &adjacent=last_row[col-1];
            if (adjacent.source==first.strand-1 && adjacent.life==first.life) {
                const float length=pos.distance_to(adjacent.p);
                if (length<.089f && length<2.8f*(radius+adjacent.radius)) {
                    float blend=std::min(adjacent.weight,weight)*.82f;
                    span(adjacent.p,pos,adjacent.radius,radius,blend);
                }
            }
        }
        prior={pos,radius,first.life,weight,first.strand};
    }
    for (int k=0;k<breadth;++k) {
        const auto &p=last_row[k], &lip=mouth[k];
        if (p.life<.023f && lip.radius>.005f && p.p.distance_squared_to(lip.p)<.025f)
            span(p.p,lip.p,p.radius,lip.radius,.9f);
    }
    std::array<const Particle *,64> last{};
    for (const Particle &p:drops) {
        // The oral sheet alone needs an implicit surface.
        if (p.free_drop() || p.life>.54f || p.radius<.0044f) continue;
        float weight=std::min(1.f,(.54f-p.life)*5.4f);
        const Vector3 pos=p.old.lerp(p.p,alpha);
        const float radius=p.core?std::min(.033f,p.radius*2.19f+.0053f):std::min(.045f,p.radius*2.7f+.0081f);
        skin.add(pos,radius,weight);
        auto &prev=last[uint32_t(p.strand)&63u];
        if (prev && prev->strand==p.strand && prev->life-p.life<.022f) {
            const Vector3 a=prev->old.lerp(prev->p,alpha);
            const float l2=a.distance_squared_to(pos);
            if (l2>.00049f && l2<.0053f) skin.add(pos.lerp(a,.5f),radius*.92f,weight*.83f);
        }
        prev=&p;
    }
    cost.next(7);
    skin.polygonize();
}

PackedFloat32Array BloodField::draw_buffer(float alpha,bool meshed) {
    finish_step();
    PackedFloat32Array buffer;
    if (drops.empty()) return buffer;
    buffer.resize(int64_t(drops.size()*32));
    int count=pack_drops(buffer.ptrw(),alpha,meshed);
    buffer.resize(count*16);
    return buffer;
}

// The mesh is a sphere stretched along its local Y axis. arterial.gdshader
// narrows the bridges and widens a bead by at most 1 + .063 + .318 * tint.
// Cull only after both endpoints of each ligament have been resolved.
PackedFloat32Array BloodField::visible_buffer(float alpha,bool meshed) {
    finish_step();
    if (surface.id>=0) join_surface();
    if (!surface.packed || surface.alpha!=alpha || surface.meshed!=meshed) {
        surface.instances.resize(drops.size()*32);
        surface.count=pack_drops(surface.instances.data(),alpha,meshed);
    }
    surface.packed=false;
    float *rows=surface.instances.data();
    int kept=0;
    for (int i=0;i<surface.count;++i) {
        const float *row=rows+i*16;
        if (view.active) {
            const Vector3 center(row[3],row[7],row[11]);
            const Vector3 length(row[1],row[5],row[9]);
            float r=row[14]*(1.063f+.318f*std::abs(row[12]));
            float extent=std::sqrt(r*r+length.length_squared())+.18f;
            bool outside=false;
            for (const godot::Plane &plane:view.sides) {
                if (plane.distance_to(center)>extent) {outside=true;break;}
            }
            if (outside) continue;
        }
        if (i!=kept) std::memcpy(rows+kept*16,row,16*sizeof(float));
        ++kept;
    }
    draw_counts=Vector2i(kept,surface.count);
    if (!kept) return PackedFloat32Array();
    int needed=kept*16;
    if (presented.size()<needed) {
        int capacity=16;
        while (capacity<needed) capacity*=2;
        presented.resize(capacity);
        presented.fill(0.f);
    }
    std::memcpy(presented.ptrw(),rows,needed*sizeof(float));
    return presented;
}

int BloodField::pack_drops(float *out,float alpha,bool meshed) const {
    int count=0;
    // Distinct origin IDs for several overlapping streams. Bound the join
    // table independently of material, hit count and wound lifetime.
    struct Endpoint {
        const Particle *drop=nullptr;
        float *instance=nullptr;
        Vector3 tangent;
    };
    std::array<Endpoint,64> last{};
    for (const Particle &p:drops) {
        if (meshed && p.core && p.life<.357f && p.radius>.0055f) continue;
        float speed=p.v.length();
        Vector3 pos=p.old.lerp(p.p,alpha);
        Vector3 dir=speed>.001f ? p.v/speed : Vector3(0,1,0);
        const bool trickle=p.strand>=FINE;
        // Conserve volume as a free bead stretches without turning fast
        // spray into needles. Continuous strands use their own join below.
        float ratio=p.free_drop()?1.f:1.877f;
        float len=p.radius*1.163f+speed*.00341f;
        if (p.free_drop()) {
            const float cap=1.46f+4.58f*p.tint;
            len=std::min(p.radius+speed*(.0007f+.0034f*p.tint),p.radius*std::cbrt(cap*cap));
        }
        float r=std::max(.00062f,p.radius*std::sqrt(p.radius*ratio/len));
        float *instance=out+count++*16;
        pack(instance,pos,dir,r,len,p.tint,0.f);
        if (p.strand<=0) continue;
        auto &end=last[uint32_t(p.strand)&63u];
        const auto *previous=end.drop;
        Vector3 tangent;
        if (previous && previous->strand==p.strand && (trickle?p.life<previous->life-.00001f:p.life<=previous->life) && previous->life-p.life<.022f && p.split==0) {
            Vector3 before=previous->old.lerp(previous->p,alpha);
            Vector3 dist=pos-before;
            float d=dist.length(), thickness=std::min(previous->radius,p.radius);
            float reach=trickle?std::min(.105f,thickness*(9.f+6.f*p.tint)):std::min(.122f,thickness*11.54f);
            if (trickle) {
                // Thin ligaments pinch off as the pulse ages. A fold means
                // the two discharges have passed each other in free flight.
                reach*=std::clamp(1.47f-5.3f*p.life,0.f,1.f);
                if (!end.tangent.is_zero_approx() && -dist.dot(end.tangent)<.52f*d) reach=0.f;
            }
            if (d>r*.75f && d<reach) {
                if (trickle) {
                    // A moving wound can carry a filament broadside.
                    // Stretch both ends along its local tangent.
                    tangent=-dist/d;
                    auto node=[&](float *slot,const Particle &a,Vector3 at,Vector3 axis) {
                        const float l=a.radius+.21f*d;
                        const float width=a.radius*std::sqrt(a.radius/l)*.87f;
                        pack(slot,at,axis,width,l,a.tint,0.f);
                    };
                    node(end.instance,*previous,before,(end.tangent+tangent).normalized());
                    node(instance,p,pos,tangent);
                }
                float neck=std::sqrt(1.f-d/reach)*(trickle?.751f:1.f);
                pack(out+count++*16,(pos+before)*.5f,dist/d,thickness*neck*1.11f,d*.59f+r*.18f,p.tint,1.f);
            }
        }
        end={&p,instance,tangent};
    }
    return count;
}

PackedVector3Array BloodField::take_prints() {
    finish_step();
    PackedVector3Array result=prints;
    prints=PackedVector3Array();
    return result;
}

PackedVector3Array BloodField::take_impacts() {
    finish_step();
    PackedVector3Array result=impacts;
    impacts=PackedVector3Array();
    return result;
}

void BloodField::set_view(const Array &planes,Vector3 inside) {
    view.active=planes.size()==int(view.sides.size());
    if (!view.active) return;
    for (int i=0;i<planes.size();++i) {
        Plane p=planes[i];
        view.sides[i]=p.distance_to(inside)>0.f?-p:p;
    }
}

Array BloodField::take_film() {
    join_film();
    return film.collect(view);
}

int BloodField::present_film(godot::RID layers,godot::RID patches) {
    join_film();
    ERR_FAIL_COND_V(!layers.is_valid() || !patches.is_valid(),0);
    film.collect(view,layers,patches);
    return film.count();
}

void BloodField::bind_coating(int index,godot::RID texture) {
    finish_step();
    ERR_FAIL_INDEX(index,int(solids.size()));
    if (solids[index].coat) solids[index].coat->destination=texture;
}

Array BloodField::take_coatings() {
    finish_step();
    Array result;
    coated.clear();
    for (int i=0;i<int(solids.size());++i) {
        auto &c=solids[i];
        if (c.active && c.coat && (c.coat->dirty || c.coat->pending)) coated.push_back(i);
    }
    process_pages(int(coated.size()),12,[&](int i){
        Coating &coat=*solids[coated[i]].coat;
        if (coat.dirty) coat.encode();
    });
    for (int i:coated) {
        auto &c=solids[i];
        if (c.coat->pending && view.sees(c.sweep_origin,c.sweep_bounds)) {
            if (c.coat->destination.is_valid()) c.coat->upload();
            else result.push_back(c.coat->collect(i));
        }
    }
    return result;
}

Dictionary BloodField::metrics(bool measure_storage) {
    join_film();
    Dictionary m;
    double airborne=0;
    for (const auto &p:drops) airborne+=p.ml;
    double painted=0;
    int coated=0;
    for (const auto &c:solids) if (c.coat) {
        ++coated;
        if (measure_storage) painted+=c.coat->stored();
    }
    m["coatings"]=coated;
    m["painted"]=measure_storage?painted:-1.;
    m["on_objects"]=in_motion;
    m["runoff"]=drips;
    m["particles"]=int(drops.size());
    m["peak"]=peak;
    m["tiles"]=film.count();
    m["injected"]=injected;
    m["deposited"]=deposited;
    m["airborne"]=airborne;
    m["missed"]=lost;
    m["adhered"]=adhered;
    m["merged"]=merges;
    m["pending"]=deferred;
    m["retired"]=film.retired_ml;
    m["stored"]=measure_storage ? film.stored_ml() : -1.f;
    m["hits"]=hits;
    m["secondary"]=secondaries;
    m["pairs"]=links;
    m["tests"]=checks;
    return m;
}
} // namespace viscera
