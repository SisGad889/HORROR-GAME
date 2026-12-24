#include "saliva.hpp"
#include <algorithm>
#include <cmath>

namespace viscera {

void SalivaDrop::_bind_methods() {
    ClassDB::bind_method(D_METHOD("launch","point","speed","size","spray"),&SalivaDrop::launch);
    ClassDB::bind_method(D_METHOD("get_p"),&SalivaDrop::get_p);
    ClassDB::bind_method(D_METHOD("get_velocity"),&SalivaDrop::get_velocity);
    ClassDB::bind_method(D_METHOD("get_age"),&SalivaDrop::get_age);
    ClassDB::bind_method(D_METHOD("get_radius"),&SalivaDrop::get_radius);
    ClassDB::bind_method(D_METHOD("is_atomised"),&SalivaDrop::is_atomised);
    ADD_PROPERTY(PropertyInfo(Variant::VECTOR3,"p"),"","get_p");
    ADD_PROPERTY(PropertyInfo(Variant::VECTOR3,"velocity"),"","get_velocity");
    ADD_PROPERTY(PropertyInfo(Variant::FLOAT,"age"),"","get_age");
    ADD_PROPERTY(PropertyInfo(Variant::FLOAT,"radius"),"","get_radius");
    ADD_PROPERTY(PropertyInfo(Variant::BOOL,"atomised"),"","is_atomised");
}

void SalivaDrop::launch(Vector3 point,Vector3 speed,double size,bool spray) {
    p=point;
    velocity=speed;
    radius=size;
    age=0.;
    atomised=spray;
}

// Keep the reverse order of impacts, including the notification immediately
// after each removal. The callback decides which surfaces receive ripples.
void SalivaFilaments::advance(Array drops,PhysicsDirectSpaceState3D *space,
                              const Ref<PhysicsRayQueryParameters3D> &ray,double dt,const Callable &landed) {
    ERR_FAIL_COND(!space || ray.is_null());
    if (motion.is_null()) motion.instantiate();
    for (int i=int(drops.size())-1;i>=0;--i) {
        auto *d=Object::cast_to<SalivaDrop>(static_cast<Object*>(drops[i]));
        ERR_CONTINUE(!d);
        d->age+=dt;
        if (d->atomised) d->velocity/=1.+.00034/std::max(.0018,d->radius)*d->velocity.length()*dt;
        d->velocity+=Vector3(0,-9.81f,0)*dt;
        auto next=d->p+d->velocity*dt;
        auto *hit=motion->ray(space,ray,d->p,next);
        if (hit || d->age>1.83) {
            double radius=d->radius;
            drops.remove_at(i);
            if (hit) landed.call(hit->get_position(),hit->get_normal(),hit->get_collider(),radius);
        } else d->p=next;
    }
}

void SalivaFilaments::spray(const Array &drops,double lag,double thickness) {
    const int n=int(drops.size());
    for (int i=0;i<n;++i) {
        const auto *d=Object::cast_to<SalivaDrop>(static_cast<Object*>(drops[i]));
        ERR_CONTINUE(!d);
        double streak=.233;
        if (d->atomised)
            streak+=(.437+.166*Math::smoothstep(.004,.01,d->radius))*(1.-Math::smoothstep(0.,.239,d->age));
        bead(d->p-d->velocity*lag,d->velocity,d->radius*thickness,1.+d->velocity.length()*streak,true);
    }
}

void SalivaFilaments::_bind_methods() {
    ClassDB::bind_method(D_METHOD("bind_motion","queries"),&SalivaFilaments::bind_motion);
    ClassDB::bind_method(D_METHOD("advance","drops","space","ray","dt","landed"),&SalivaFilaments::advance);
    ClassDB::bind_method(D_METHOD("spray","drops","lag","thickness"),&SalivaFilaments::spray);
    ClassDB::bind_method(D_METHOD("solve","points","old","start","end","paired","segment","passes",
                                  "wind","drainage","viscosity","dt","bend","tension"),&SalivaFilaments::solve);
    ClassDB::bind_method(D_METHOD("strand","previous","line","alpha","split","profile","thickness",
                                  "neck","age"),&SalivaFilaments::strand);
    ClassDB::bind_method(D_METHOD("bead","point","velocity","radius","stretch","airborne"),&SalivaFilaments::bead);
    ClassDB::bind_method(D_METHOD("bead_buffer"),&SalivaFilaments::bead_buffer);
    ClassDB::bind_method(D_METHOD("publish","mesh","material"),&SalivaFilaments::publish);
}

Array SalivaFilaments::solve(PackedVector3Array points,PackedVector3Array old,Vector3 start,Vector3 end,
                             bool paired,double segment,int passes,Vector3 wind,double drainage,
                             double viscosity,double dt,double bend,double tension) const {
    const int edges=int(points.size())-1;
    ERR_FAIL_COND_V(edges<1 || points.size()!=old.size(),Array());
    auto *p=points.ptrw();
    auto *last=old.ptrw();
    for (int i=1;i<(paired?edges:edges+1);++i) {
        Vector3 current=p[i];
        // Unpaired ends are free. The middle of a bridge catches the gust.
        double sail=paired?std::sin(Math::PI*i/edges):double(i)/edges;
        p[i]+=(p[i]-last[i])*viscosity+(Vector3(0,-9.81f,0)+wind*sail*drainage)*dt*dt;
        last[i]=current;
    }
    p[0]=start;
    if (paired) p[edges]=end;
    for (int k=0;k<passes;k++) {
        for (int j=0;j<edges;j++) {
            int i=(k&1)?edges-1-j:j;
            auto delta=p[i+1]-p[i];
            double r=delta.length();
            if (r<.00001 || (paired && r<=segment)) continue;
            auto change=delta*((r-segment)/r);
            if (!i) p[i+1]-=change;
            else if (paired && i==edges-1) p[i]+=change;
            else {
                p[i]+=change*.5f;
                p[i+1]-=change*.5f;
            }
        }
    }
    if (paired) {
        Vector3 prev=start;
        for (int i=1;i<edges;i++) {
            auto q=p[i];
            auto smoothed=q.lerp((prev+p[i+1])*.5f,bend);
            p[i]=smoothed.lerp(start.lerp(end,double(i)/edges),tension);
            prev=q;
        }
    }
    Array result;
    result.resize(2);
    result[0]=points;
    result[1]=old;
    return result;
}

PackedVector3Array SalivaFilaments::strand(const PackedVector3Array &previous,PackedVector3Array line,double alpha,
                                            int split,const PackedVector2Array &profile,double thickness,double neck,double age) {
    const int edges=int(line.size())-1;
    ERR_FAIL_COND_V(edges<1 || line.size()!=previous.size() || split>=edges, PackedVector3Array());
    auto *now=line.ptrw();
    const auto *past=previous.ptr();
    for (int i=0;i<=edges;++i) now[i]=past[i].lerp(now[i],alpha);
    if (split<0) tube(line,0,edges,profile,thickness,neck,age);
    else {
        tube(line,0,split,profile,thickness,neck,age);
        tube(line,split+1,edges,profile,thickness,neck,age);
    }
    return line;
}

void SalivaFilaments::tube(const PackedVector3Array &line,int first,int last,const PackedVector2Array &profile,
                            double thickness,double neck,double age) {
    if (first==last) return;
    ERR_FAIL_COND(first<0 || first>last || last>=line.size() || profile.size()<3);
    const auto *p=line.ptr();
    const auto *circle=profile.ptr();
    int sides=int(profile.size()),edges=int(line.size())-1;
    int32_t base=int32_t(points.size());
    if (!indices.empty()) {
        // Degenerate triangles separate two bridges or the two free ends
        // of a broken bridge. Keep the same winding and transparent order.
        indices.push_back(indices.back());
        indices.push_back(base);
    }
    Vector3 u(1,0,0);
    for (int i=first;i<=last;i++) {
        auto axis=(p[std::min(i+1,last)]-p[std::max(i-1,first)]).normalized();
        if (axis.length_squared()<.2) axis=Vector3(0,-1,0);
        u=u.slide(axis).normalized();
        if (u.length_squared()<.9) u=axis.cross(Vector3(0,0,1)).normalized();
        auto v=axis.cross(u);
        double t=double(i)/edges;
        double pool=std::pow(std::abs(1.-2.*t),7.);
        double radius=thickness*((.96+.108*std::sin(t*12.+age))*neck+pool*1.04);
        for (int j=0;j<sides;j++) {
            auto n=u*circle[j].x+v*circle[j].y;
            points.push_back(p[i]+n*radius);
            normals.push_back(n);
            if (i>first) {
                indices.push_back(base-sides+j);
                indices.push_back(base+j);
            }
        }
        base+=sides;
    }
}

void SalivaFilaments::publish(const Ref<ArrayMesh> &mesh,const Ref<Material> &material) {
    ERR_FAIL_COND(mesh.is_null());
    if (mesh->get_surface_count()) mesh->clear_surfaces();
    if (indices.empty()) return;
    PackedVector3Array vertex,normal;
    PackedInt32Array index;
    vertex.resize(points.size());
    normal.resize(normals.size());
    index.resize(indices.size());
    std::copy(points.begin(),points.end(),vertex.ptrw());
    std::copy(normals.begin(),normals.end(),normal.ptrw());
    std::copy(indices.begin(),indices.end(),index.ptrw());
    points.clear();
    normals.clear();
    indices.clear();
    Array arrays;
    arrays.resize(Mesh::ARRAY_MAX);
    arrays[Mesh::ARRAY_VERTEX]=vertex;
    arrays[Mesh::ARRAY_NORMAL]=normal;
    arrays[Mesh::ARRAY_INDEX]=index;
    mesh->add_surface_from_arrays(Mesh::PRIMITIVE_TRIANGLE_STRIP,arrays);
    mesh->surface_set_material(0,material);
}

void SalivaFilaments::bead(Vector3 point,Vector3 velocity,double radius,double stretch,bool airborne) {
    Vector3 y=velocity.normalized(),x,z;
    if (y.length_squared()<.9) {
        x=Vector3(1,0,0);
        y=Vector3(0,1,0);
        z=Vector3(0,0,1);
    } else {
        x=y.cross(std::abs(y.y)<.98?Vector3(0,1,0):Vector3(0,0,1)).normalized();
        z=x.cross(y);
    }
    x*=radius;
    y*=radius*stretch;
    z*=radius;
    // The MultiMesh consumes three transform rows plus the shader's custom data.
    instances.insert(instances.end(),{
        float(x.x),float(y.x),float(z.x),float(point.x),
        float(x.y),float(y.y),float(z.y),float(point.y),
        float(x.z),float(y.z),float(z.z),float(point.z),
        airborne?1.f:0.f,0.f,0.f,0.f});
}

PackedFloat32Array SalivaFilaments::bead_buffer() {
    PackedFloat32Array result;
    if (instances.empty()) return result;
    result.resize(instances.size());
    std::copy(instances.begin(),instances.end(),result.ptrw());
    instances.clear();
    return result;
}
}
