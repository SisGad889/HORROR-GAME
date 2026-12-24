#include "hinges.hpp"
#include <godot_cpp/classes/collision_shape3d.hpp>
#include <cmath>

namespace viscera {
namespace {
constexpr Vector3 UP(0,1,0),RIGHT(1,0,0),BACK(0,0,1);
enum Kind { HAUL, PAD, HOOK };
using Math::clamp;
using Math::lerp;
using Math::smoothstep;
using std::cos;
using std::sqrt;
using std::max;
using std::min;

Basis along(Vector3 axis) {
    auto y=axis.normalized();
    if (y.length_squared()<.9) return {};
    auto x=y.cross(std::abs(y.y)<.98?UP:BACK).normalized();
    return Basis(x,y,x.cross(y));
}
}

// Scalars follow GDScript's double arithmetic, with the original float
// quantization at Vector3 operations, query radii and stored link lengths.
void ArmKinematics::_bind_methods() {
    ClassDB::bind_method(D_METHOD("begin","motion","root","dt","squeeze","max_bend","hinge_lag","iterations"),&ArmKinematics::begin);
    ClassDB::bind_method(D_METHOD("solve","space","kind","side","points","lengths","radii","reach",
        "pole","previous","hint","cuff","snatch","advance"),&ArmKinematics::solve);
    ClassDB::bind_method(D_METHOD("projection_status"),&ArmKinematics::projection_status);
    ClassDB::bind_method(D_METHOD("align","capsules","first","points","retained","palm","stage"),&ArmKinematics::align,DEFVAL(false));
    ClassDB::bind_method(D_METHOD("publish"),&ArmKinematics::publish);
}

ArmKinematics::ArmKinematics() {
    ball.instantiate();
    ball->set_margin(.001);
    ball_query.instantiate();
    ball_query->set_shape(ball);
    ball_query->set_collision_mask(1|2|64);
    link.instantiate();
    link->set_margin(.001);
    link_query.instantiate();
    link_query->set_shape(link);
    link_query->set_collision_mask(1|2|64);
}

void ArmKinematics::begin(const Ref<MotionQueries> &motion,Transform3D frame,double step,double squeeze,
                          double max_bend,double hinge_lag,int collision_iterations) {
    if (motion.is_valid()) zone=motion;
    else if (zone.is_null()) zone.instantiate();
    root=frame;
    dt=step;
    compression=squeeze;
    flex=max_bend;
    lag=1.-std::exp(-dt/hinge_lag);
    iterations=collision_iterations;
    projections=0;
    penetration=0.f;
}

Vector3 ArmKinematics::push(PhysicsDirectSpaceState3D *space,Vector3 position,double radius) {
    return zone->push(space,ball_query,ball,position,radius);
}

// Transport the previous bend onto the new intersection circle. Filter
// only its pole, keeping a locked wrist and both link lengths unchanged.
Vector3 ArmKinematics::hinge(PhysicsDirectSpaceState3D *space,Vector3 start,Vector3 end,double r,double s,
                             Vector3 pole,double thickness,Vector3 previous) {
    double d=max(.001,double(start.distance_to(end)));
    auto axis=(end-start)/d;
    double along=clamp((r*r-s*s+d*d)/(2.*d),-r,r);
    auto mid=start+axis*along;
    double radius=sqrt(max(.00012,r*r-along*along));
    auto lateral=pole.slide(axis);
    if (lateral.length_squared()<.0001) lateral=axis.cross(std::abs(axis.y)<.9?UP:RIGHT);
    lateral.normalize();
    auto old=(previous-mid).slide(axis);
    if (previous!=start && old.length_squared()>.0001 && previous.distance_to(mid)<radius+.21) {
        old.normalize();
        double bound=dt*3.25/max(radius,.04);
        lateral=old.rotated(axis,clamp(old.signed_angle_to(lateral,axis)*lag,-bound,bound));
    }
    auto point=mid+radius*lateral;
    for (int i=0;i<iterations;++i) {
        auto pressure=push(space,point,thickness+.011);
        if (pressure.length_squared()<.000001) break;
        ++projections;
        auto normal=pressure.normalized();
        auto inward=normal.slide(axis);
        if (inward.length_squared()<.00001) break;
        double limit=clamp((point+pressure-mid).dot(normal)/(radius*inward.length()),-1.,1.);
        auto x=inward.normalized();
        auto y=axis.cross(x);
        if (((point-mid)+old*radius*.68).dot(y)<.0) y=-y;
        point=mid+radius*(x*limit+y*sqrt(1.-limit*limit));
    }
    auto shift=push(space,point,thickness);
    if (shift.length_squared()>.000001) {
        point+=shift;
        penetration=max(penetration,shift.length());
    }
    return point;
}

void ArmKinematics::double_hinge(PhysicsDirectSpaceState3D *space,Vector3 *q,const double *length,
                                 const float *radius,double reach,Vector3 pole,Vector3 side,Vector3 previous,Vector3 hint) {
    // Preserve the proximal bend as the wrist passes the socket. The
    // elbow-to-wrist span of a three-link arm is free to vary.
    auto start=q[0],goal=q[3];
    double r=length[0],u=length[1],v=length[2],d=goal.distance_to(start);
    auto wish=pole.normalized();
    if (previous!=start) {
        auto old=(previous-start).normalized();
        if (old.length_squared()>.8) wish=old.slerp(wish,lag);
    }
    auto elbow=start+wish*r;
    auto shift=push(space,elbow,radius[0]+.021);
    if (shift.length_squared()>.000001) elbow=start+(elbow+shift-start).normalized()*r;
    double shape=lerp((u+v)*.615,(u+v)*.915,smoothstep(.15,.83,d/reach));
    double span=lerp(double(elbow.distance_to(goal)),shape,smoothstep(.17,.749,d/reach));
    double minimum=sqrt(u*u+v*v+2.*u*v*cos(Math::deg_to_rad(flex-3.)));
    double extension=lerp(.88,.996,smoothstep(.206,.411,d));
    span=clamp(span,max(minimum,d-r+.009),(u+v)*extension);
    q[1]=hinge(space,start,goal,r,span,pole,radius[0],previous);
    auto second=UP+side*(.27+.54*compression)+root.basis.get_column(2)*.08;
    q[2]=hinge(space,q[1],goal,u,v,second,radius[1],hint);
}

void ArmKinematics::clear_elbow(PhysicsDirectSpaceState3D *space,Vector3 *q,const double *length,
                                const float *radius,Vector3 hint) {
    auto previous=(q[1]-q[0]).normalized();
    auto axis=(q[3]-q[1]).normalized();
    auto segment=q[2]-q[1];
    double u=segment.dot(axis);
    auto radial=segment-axis*u,tangent=previous.slide(axis);
    double cap=cos(Math::deg_to_rad(flex))*length[1];
    if (radial.length_squared()>=.000001 && tangent.length_squared()>=.000001 && segment.dot(previous)<cap) {
        double r=radial.length();
        double sine=clamp((cap-u*previous.dot(axis))/(r*tangent.length()),-1.,1.);
        auto x=tangent.normalized();
        auto y=x.cross(axis);
        auto prior=(hint-q[1]).slide(axis);
        if (prior.dot(y)*.78+radial.dot(y)*.22<.0) y=-y;
        q[2]=q[1]+axis*u+r*(x*sine+y*sqrt(1.-sine*sine));
    }
    // Roll both hinges together about the socket-wrist axis without
    // changing either the contact target or the three segment lengths.
    auto start=q[0];
    axis=(q[3]-start).normalized();
    for (int j=0;j<2;++j) {
        Vector3 deepest,center;
        for (int k=1;k<=2;++k) {
            auto shift=push(space,q[k],radius[k-1]-.003);
            if (shift.length_squared()>deepest.length_squared()) {deepest=shift;center=q[k];}
        }
        if (deepest.length_squared()<.000001) break;
        auto normal=deepest.normalized();
        auto inward=normal.slide(axis);
        radial=(center-start).slide(axis);
        double span=double(inward.length())*radial.length();
        if (span<.0001) break;
        double boundary=std::acos(clamp((double(radial.dot(normal))+deepest.length())/span,-1.,1.));
        double offset=radial.signed_angle_to(inward,axis);
        double rotate=Math::sign(offset)*max(.0,std::abs(offset)-boundary);
        if (std::abs(rotate)>.46) break;
        Basis turn(axis,rotate);
        for (int k=1;k<=2;++k) q[k]=start+turn.xform(q[k]-start);
    }
}

// During a high swat the elbow must go around the head while the two
// long links retain their lengths. Let the cuff slide on the ribs.
void ArmKinematics::load_bearing(PhysicsDirectSpaceState3D *space,Vector3 *q,const double *length,double hand,
                                 Vector3 pole,Vector3 previous,Vector3 last_cuff,bool snatch,double advance) {
    auto start=q[0],end=q[2],f=root.basis.get_column(2),side=root.basis.get_column(0)*hand;
    double r=length[0],s=length[1],d=start.distance_to(end);
    auto axis=(end-start).normalized();
    double along=clamp((r*r-s*s+d*d)/max(2.*d,.001),-r,r);
    auto mid=start+along*axis;
    double radius=sqrt(max(.00012,r*r-along*along));
    auto lateral=pole.slide(axis).normalized();
    auto old=(previous-mid).slide(axis);
    if (previous!=start && old.length_squared()>.0001 && previous.distance_to(mid)<radius+.235) {
        old.normalize();
        double bound=dt*3.25/max(radius,.04);
        lateral=old.rotated(axis,clamp(old.signed_angle_to(lateral,axis)*lag,-bound,bound));
    }
    auto aim=mid+radius*lateral;
    auto low=end-f*.612+side*.169;
    low.y=.344+(end.y-.322)*.64;
    double tuck=smoothstep(.2,.87,compression);
    aim=aim.lerp(low,tuck);
    if (previous!=start) aim=previous.move_toward(aim,dt*(snatch?10.85:4.68));
    double room=smoothstep(.39,.748,double(end.y))*(1.-tuck);
    double outer_radius=hand>.0?1.153:1.118;
    if (snatch) {
        outer_radius-=.339*smoothstep(1.46,1.876,double((end-root.origin).dot(f)));
        room=max(room,smoothstep(.03,.24,advance));
    }
    auto e=aim;
    for (int i=0;i<4;++i) {
        e=end+(e-end).normalized()*s;
        if (room>.0) {
            double x=(e-root.origin).dot(side);
            double outer=lerp(x,max(x,outer_radius),room);
            double u=clamp(outer-(end-root.origin).dot(side),-s*.857,s*.857);
            e=end+side*u+(e-end).slide(side).normalized()*sqrt(max(.00001,s*s-u*u));
        }
        auto shift=push(space,e,.257);
        if (shift.length_squared()<.000001) break;
        ++projections;
        auto normal=shift.normalized();
        double along_n=clamp(double((e+shift-end).dot(normal)),-s,s);
        auto lateral_e=(e-end).slide(normal);
        if (lateral_e.is_zero_approx()) lateral_e=-f.slide(normal);
        e=end+normal*along_n+lateral_e.normalized()*sqrt(max(.0,s*s-along_n*along_n));
        room=.0;
    }
    auto cuff=start;
    auto tangent=(start-e).slide(f);
    double rear=sqrt(max(.001,r*r-tangent.length_squared()));
    if (tuck>.0) cuff=start.lerp(e+tangent-rear*f,tuck);
    cuff=e+(cuff-e).normalized()*r;
    if (room>.0) {
        double x=(cuff-root.origin).dot(side);
        double outside=.859;
        if (snatch) outside+=.194*smoothstep(.0,.351,advance);
        double u=clamp(lerp(x,max(x,outside),room)-(e-root.origin).dot(side),-r*.923,r*.923);
        cuff=e+side*u+(cuff-e).slide(side).normalized()*sqrt(max(.00001,r*r-u*u));
    }
    auto forearm=(end-e).normalized(),desired=(cuff-e).normalized();
    if (previous!=start) {
        auto prior=(last_cuff-previous).normalized();
        auto axis_change=prior.cross(desired);
        if (axis_change.length_squared()>.000001) {
            double turn_limit=dt*(snatch?15.:8.19);
            if (prior.angle_to(desired)>turn_limit) desired=prior.rotated(axis_change.normalized(),turn_limit);
        }
        cuff=e+desired*r;
    }
    double min_angle=Math::PI-Math::deg_to_rad(flex);
    if (desired.dot(forearm)>cos(min_angle)) {
        auto rearward=(-f+UP*.163).slide(forearm);
        auto outward=desired.slide(forearm);
        if (outward.length_squared()<.0001) outward=rearward;
        auto across=outward.normalized().lerp(rearward.normalized(),.216).normalized();
        cuff=e+r*(forearm*cos(min_angle)+across*std::sin(min_angle));
    }
    // Intersect the separating plane with the humerus sphere instead
    // of shortening the upper arm by translating the cuff directly.
    for (int i=0;i<3;++i) {
        auto safe=push(space,cuff,.284);
        if (safe.length_squared()<.0000001) break;
        auto n=safe.normalized();
        double along_n=clamp(double((cuff+safe-e).dot(n)),-r,r);
        double radial=sqrt(max(.000001,r*r-along_n*along_n));
        auto wish=(cuff-e).slide(n).normalized();
        auto tangent_f=forearm.slide(n);
        if (tangent_f.length_squared()>.00001) {
            auto plane_axis=tangent_f.normalized();
            double boundary=clamp((r*cos(min_angle)-along_n*n.dot(forearm))/(radial*tangent_f.length()),-1.,1.);
            if (wish.dot(plane_axis)>boundary) {
                auto other=n.cross(plane_axis);
                if (other.dot(wish)<0.) other=-other;
                wish=plane_axis*boundary+other*sqrt(max(.0,1.-boundary*boundary));
            }
        }
        cuff=e+along_n*n+wish*radial;
    }
    q[0]=cuff;
    q[1]=e;
}

PackedVector3Array ArmKinematics::solve(PhysicsDirectSpaceState3D *space,int kind,double side,PackedVector3Array points,
                     const PackedFloat32Array &lengths,const PackedFloat32Array &radii,double reach,
                     Vector3 pole,Vector3 previous,Vector3 hint,Vector3 cuff,bool snatch,double advance) {
    const int n=kind==PAD?3:2;
    ERR_FAIL_COND_V(!space || zone.is_null() || lengths.size()!=n || radii.size()!=n ||
                    points.size()!=n+1 || reach<=.0,points);
    auto *q=points.ptrw();
    const auto *segments=lengths.ptr(),*radius=radii.ptr();
    const double length[]={segments[0],segments[1],n==3?segments[2]:.0};
    auto goal=q[n];
    if (kind==PAD) double_hinge(space,q,length,radius,reach,pole,root.basis.get_column(0)*side,previous,hint);
    else if (kind==HAUL) load_bearing(space,q,length,side,pole,previous,cuff,snatch,advance);
    else q[1]=hinge(space,q[0],goal,length[0],length[1],pole,radius[0],previous);
    // Keep the wrist pinned and project actual thick links in order.
    for (int i=0;i<n;++i) {
        auto a=q[i].lerp(q[i+1],.08);
        auto b=q[i+1].lerp(q[i],i==n-1?(kind==HAUL?.193:.13):.06);
        link->set_radius(radius[i]);
        link->set_height(2.*radius[i]+a.distance_to(b));
        link_query->set_transform(Transform3D(along(b-a),(a+b)*.5));
        auto shift=zone->capsule(space,link_query,a,b,radius[i]);
        if (shift.length_squared()>.000002) {
            ++projections;
            if (i+1<n) q[i+1]+=shift;
            if (i>0) q[i]+=shift;
        }
    }
    if (kind==HAUL && (std::abs(q[1].distance_to(goal)-length[1])>.025 ||
                      std::abs(q[1].distance_to(q[0])-length[0])>.025)) {
        q[1]=goal+(q[1]-goal).normalized()*length[1];
        q[0]=q[1]+(q[0]-q[1]).normalized()*length[0];
    }
    if (kind==PAD) clear_elbow(space,q,length,radius,hint);
    return points;
}

int ArmKinematics::align(const Array &capsules,int first,const PackedVector3Array &points,
                          double retained,Vector3 palm,bool stage) {
    const int count=int(points.size());
    ERR_FAIL_COND_V(count<2 || first<0 || first+count>capsules.size(),first);
    if (first==0) volumes.clear();
    const auto *joints=points.ptr();
    for (int i=0;i<count;++i) {
        Object *node=capsules[first+i];
        auto *shape=Object::cast_to<CollisionShape3D>(node);
        ERR_FAIL_NULL_V(shape,first);
        Transform3D frame;
        if (i<count-1) {
            auto axis=joints[i+1]-joints[i];
            frame.origin=joints[i]+axis*(.5*clamp(retained-i,.0,1.));
            frame.basis=along(axis);
        } else frame.origin=palm;
        // Jolt refits a complete compound when an individual member is
        // edited. A pinned palm often keeps its exact transform for many ticks.
        if (shape->get_transform()==frame) continue;
        if (stage) volumes.push_back({shape->get_instance_id(),frame});
        else shape->set_transform(frame);
    }
    return first+count;
}

void ArmKinematics::publish() {
    for (const auto &volume:volumes) {
        auto *shape=Object::cast_to<CollisionShape3D>(ObjectDB::get_instance(volume.id));
        if (shape) shape->set_transform(volume.frame);
    }
    volumes.clear();
}
}
