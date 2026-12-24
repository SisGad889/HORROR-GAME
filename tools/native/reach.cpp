#include "reach.hpp"
#include <godot_cpp/classes/physics_server3d.hpp>
#include <algorithm>
#include <cmath>

namespace viscera {

void MotionQueries::_bind_methods() {
    ClassDB::bind_method(D_METHOD("capture","space","center"),&MotionQueries::capture);
    ClassDB::bind_method(D_METHOD("close"),&MotionQueries::close);
    ClassDB::bind_method(D_METHOD("statistics"),&MotionQueries::statistics);
    ClassDB::bind_method(D_METHOD("push","space","query","ball","point","radius"),&MotionQueries::push);
    ClassDB::bind_method(D_METHOD("capsule","space","query","start","end","radius"),&MotionQueries::capsule);
    ClassDB::bind_method(D_METHOD("trace","space","query","from","to"),&MotionQueries::trace);
}

MotionQueries::MotionQueries() {
    contacts.instantiate();
    contacts->set_max_collisions(12);
    links.instantiate();
    links->set_max_collisions(2);
    intersection.instantiate();
}

void MotionQueries::include(int id,const Transform3D &frame,Vector3 half,uint32_t layers) {
    auto &b=bounds[id];
    b.half=half+Vector3(PAD,PAD,PAD);
    b.origin=frame.origin;
    b.inverse=frame.basis.transposed();
    auto &table=edges[id/64];
    const uint64_t bit=uint64_t(1)<<(id%64);
    for (int k=0;k<3;++k) {
        auto extent=frame.basis.rows[k].abs().dot(b.half);
        b.lo[k]=b.origin[k]-extent;
        b.hi[k]=b.origin[k]+extent;
        int l=std::clamp(int((b.lo[k]-center[k])*SCALE+HALF),0,WIDTH-1);
        int h=std::clamp(int((b.hi[k]-center[k])*SCALE+HALF),0,WIDTH-1);
        table.lower[k][l]|=bit;
        table.upper[k][h]|=bit;
    }
    for (unsigned i=0;layers;++i,layers>>=1) if (layers&1) table.layers[i]|=bit;
}

void MotionQueries::capture(PhysicsDirectSpaceState3D *space,Vector3 at) {
    close();
    count={};
    if (!space) return;
    if (scan.is_null()) {
        scan_ball.instantiate();
        scan_ball->set_radius(RANGE+.05f);
        scan.instantiate();
        scan->set_shape(scan_ball);
        scan->set_collision_mask(LAYERS);
        shapes.instantiate();
        shapes->set_max_intersections(LIMIT);
    }
    center=at;
    scan->set_transform(Transform3D(Basis(),center));
    count.scans++;
    const int n=space->intersect_shape_into(scan,shapes)?shapes->get_intersection_count():0;
    count.nearby=n;
    if (n>=LIMIT) return; // Saturated result: every probe falls back to Jolt.
    covered=LAYERS;
    words=(n+63)/64;
    for (int j=0;j<words;++j) edges[j]={};
    using Server=PhysicsServer3D;
    auto *ps=Server::get_singleton();
    RID last;
    Transform3D body;
    uint32_t layer=0;
    for (int i=0;i<n;++i) {
        auto rid=shapes->get_collider_rid(i);
        if (!rid.is_valid()) { close(); return; }
        if (rid!=last) {
            last=rid;
            body=ps->body_get_state(rid,Server::BODY_STATE_TRANSFORM);
            layer=ps->body_get_collision_layer(rid)&LAYERS;
        }
        int id=shapes->get_collider_shape(i);
        if (id<0) { covered&=~layer;continue; }
        auto shape=ps->body_get_shape(rid,id);
        auto local=ps->body_get_shape_transform(rid,id);
        auto frame=body*local;
        // Jolt may adjust nonuniform scales for particular shape types.
        // Leave those layers entirely to the engine.
        if (!(frame.basis.transposed()*frame.basis).is_equal_approx(Basis())) {
            covered&=~layer;
            continue;
        }
        auto raw=ps->shape_get_data(shape);
        Vector3 half;
        switch (ps->shape_get_type(shape)) {
            case Server::SHAPE_BOX:half=raw;break;
            case Server::SHAPE_SPHERE: {
                real_t r=raw;
                half=Vector3(r,r,r);
                break;
            }
            case Server::SHAPE_CAPSULE:case Server::SHAPE_CYLINDER: {
                const Dictionary data=raw;
                real_t r=data["radius"],h=data["height"];
                half=Vector3(r,h*.5f,r);
                break;
            }
            case Server::SHAPE_CONVEX_POLYGON: {
                const PackedVector3Array cloud=raw;
                const int size=int(cloud.size());
                if (size==0) { covered&=~layer;continue; }
                auto *v=cloud.ptr();
                Vector3 lo=v[0],hi=v[0];
                for (int j=1;j<size;++j) { lo=lo.min(v[j]); hi=hi.max(v[j]); }
                half=(hi-lo)*.5f;
                frame.origin=frame.xform((hi+lo)*.5f);
                break;
            }
            default:covered&=~layer;continue;
        }
        include(i,frame,half,layer);
    }
    for (int j=0;j<words;++j) {
        auto &table=edges[j];
        for (int k=0;k<3;++k) for (int i=1;i<WIDTH;++i) {
            table.lower[k][i]|=table.lower[k][i-1];
            table.upper[k][WIDTH-1-i]|=table.upper[k][WIDTH-i];
        }
    }
    snapshot=space;
}

bool MotionQueries::clear(Vector3 lo,Vector3 hi,uint32_t mask,float radius) const {
    // All callers first prove containment in the scan sphere.
    auto a=(lo-center)*SCALE+Vector3(HALF,HALF,HALF);
    auto b=(hi-center)*SCALE+Vector3(HALF,HALF,HALF);
    for (int j=0;j<words;++j) {
        const auto &table=edges[j];
        auto bits=table.upper[0][int(a.x)]&table.lower[0][int(b.x)] &
                  table.upper[1][int(a.y)]&table.lower[1][int(b.y)] &
                  table.upper[2][int(a.z)]&table.lower[2][int(b.z)];
        if (!bits) continue;
        uint64_t include=0;
        unsigned active=mask;
        for (int k=0;active;++k,active>>=1) if (active&1) include|=table.layers[k];
        for (bits&=include;bits;bits&=bits-1) {
            const auto &q=bounds[j*64+__builtin_ctzll(bits)];
            if (q.lo.y>hi.y || q.hi.y<lo.y || q.lo.x>hi.x || q.hi.x<lo.x || q.lo.z>hi.z || q.hi.z<lo.z) continue;
            if (radius>0.f) {
                auto p=q.inverse.xform((lo+hi)*.5f-q.origin).abs()-q.half;
                if (p.max(Vector3()).length_squared()>radius*radius) continue;
            }
            return false;
        }
    }
    return true;
}

bool MotionQueries::free_ray(PhysicsDirectSpaceState3D *space,Vector3 a,Vector3 b,uint32_t mask) const {
    if (snapshot!=space || (mask&~covered)!=0 ||
        !(a.distance_squared_to(center)<RANGE*RANGE && b.distance_squared_to(center)<RANGE*RANGE)) return false;
    return clear(a.min(b),a.max(b),mask);
}

bool MotionQueries::free_ball(PhysicsDirectSpaceState3D *space,Vector3 p,float radius,uint32_t mask) const {
    float available=RANGE-radius;
    if (snapshot!=space || (mask&~covered)!=0 || !(available>0.f && radius>0.f &&
            p.distance_squared_to(center)<available*available)) return false;
    Vector3 r(radius,radius,radius);
    return clear(p-r,p+r,mask,radius);
}

const PhysicsIntersectRayResult3D *MotionQueries::ray(PhysicsDirectSpaceState3D *space,
        const Ref<PhysicsRayQueryParameters3D> &query,Vector3 from,Vector3 to) {
    ++count.rays;
    if (free_ray(space,from,to,query->get_collision_mask())) { ++count.ray_misses;return nullptr; }
    query->set_from(from);
    query->set_to(to);
    return space->intersect_ray_into(query,intersection)?intersection.ptr():nullptr;
}

Dictionary MotionQueries::trace(PhysicsDirectSpaceState3D *space,const Ref<PhysicsRayQueryParameters3D> &query,
                                 Vector3 from,Vector3 to) {
    ERR_FAIL_COND_V(!space || query.is_null(),Dictionary());
    ++count.rays;
    if (free_ray(space,from,to,query->get_collision_mask())) { ++count.ray_misses;return {}; }
    query->set_from(from);
    query->set_to(to);
    return space->intersect_ray(query);
}

const PhysicsCollideShapeResult3D *MotionQueries::sphere(PhysicsDirectSpaceState3D *space,
            const Ref<PhysicsShapeQueryParameters3D> &query,const Ref<SphereShape3D> &ball,Vector3 p,double radius) {
    ++count.spheres;
    if (free_ball(space,p,float(radius),query->get_collision_mask())) { ++count.sphere_misses;return nullptr; }
    ball->set_radius(radius);
    query->set_transform(Transform3D(Basis(),p));
    return space->collide_shape_into(query,contacts)?contacts.ptr():nullptr;
}

Vector3 MotionQueries::deepest(const Ref<PhysicsCollideShapeResult3D> &hit) {
    Vector3 push;
    const int n=hit->get_collision_count();
    for (int i=0;i<n;++i) {
        auto delta=hit->get_point_on_colliding_shape(i)-hit->get_point_on_queried_shape(i);
        if (delta.length_squared()>push.length_squared()) push=delta;
    }
    return push;
}

Vector3 MotionQueries::push(PhysicsDirectSpaceState3D *space,const Ref<PhysicsShapeQueryParameters3D> &query,
                           const Ref<SphereShape3D> &ball,Vector3 p,double radius) {
    ERR_FAIL_COND_V(!space || query.is_null() || ball.is_null(),Vector3());
    return sphere(space,query,ball,p,radius)?deepest(contacts):Vector3();
}

Vector3 MotionQueries::capsule(PhysicsDirectSpaceState3D *space,const Ref<PhysicsShapeQueryParameters3D> &query,
                              Vector3 a,Vector3 b,double radius) {
    ERR_FAIL_COND_V(!space || query.is_null(),Vector3());
    ++count.capsules;
    float available=RANGE-float(radius);
    uint32_t mask=query->get_collision_mask();
    if (space==snapshot && (mask&~covered)==0 && radius>0. && available>0.f &&
            a.distance_squared_to(center)<available*available && b.distance_squared_to(center)<available*available) {
        Vector3 r(radius,radius,radius);
        if (clear(a.min(b)-r,a.max(b)+r,mask)) { ++count.link_misses;return {}; }
    }
    return space->collide_shape_into(query,links)?deepest(links):Vector3();
}

PackedInt32Array MotionQueries::statistics() const {
    PackedInt32Array result;
    result.resize(8);
    auto *s=result.ptrw();
    s[0]=count.rays;s[1]=count.spheres;s[2]=count.capsules;
    s[3]=count.ray_misses;s[4]=count.sphere_misses;s[5]=count.link_misses;
    s[6]=count.nearby;s[7]=count.scans;
    return result;
}

void RigTransforms::_bind_methods() {
    ClassDB::bind_method(D_METHOD("submit","skeleton","root","frames","rest","parents"),&RigTransforms::submit);
    ClassDB::bind_method(D_METHOD("reset"),&RigTransforms::reset);
}

int RigTransforms::submit(Skeleton3D *skeleton,Transform3D root,const Array &frames,
                          const PackedVector3Array &rest,const PackedInt32Array &parents) {
    int n=int(frames.size());
    ERR_FAIL_COND_V(!skeleton || rest.size()!=n || parents.size()!=n || skeleton->get_bone_count()!=n,0);
    if (int(world.size())!=n) {
        world.resize(n);previous.resize(n);
        valid=false;
    }
    for (int i=0;i<n;++i) world[i]=frames[i];
    int changed=0;
    const Vector3 *pivot=rest.ptr();
    const int32_t *parent=parents.ptr();
    for (int i=0;i<n;++i) {
        int id=parent[i];
        ERR_FAIL_COND_V(id>=n || id< -1,0);
        const auto &f=world[i];
        const auto &ref=id<0?root:world[id];
        const auto &at=id<0?Vector3():pivot[id];
        auto inv=ref.basis.transposed();
        Transform3D local(inv*f.basis,inv.xform(f.xform(pivot[i])-ref.origin)-at);
        if (valid && previous[i]==local) continue;
        previous[i]=local;
        skeleton->set_bone_pose(i,local);
        ++changed;
    }
    valid=true;
    return changed;
}

}
