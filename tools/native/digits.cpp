#include "digits.hpp"
#include <array>
#include <algorithm>
#include <cmath>
#include <vector>

namespace viscera {
namespace {
Vector3 cap_turn(Vector3 desired,double limit,Vector3 base) {
    // A non-negative dot bounds atan2 by a right angle, including
    // collinear vectors. The usual 94 degree limit is already satisfied.
    auto dot=base.dot(desired);
    if (limit>=Math::PI*.5 && dot>=0.f) return desired;
    auto axis=base.cross(desired);
    if (axis.length_squared()<.000001) return dot<0.?base:desired;
    double angle=std::atan2(double(axis.length()),double(dot));
    return angle>limit?base.rotated(axis.normalized(),limit):desired;
}

// Intersect the separating plane with a sphere of fixed bone length.
Vector3 tangent(Vector3 start,Vector3 end,Vector3 normal,double depth,double length) {
    auto off=end-start;
    double u=std::clamp(off.dot(normal)+depth,-length,length);
    auto t=off.slide(normal);
    if (t.length_squared()<.0000001)
        t=normal.cross(std::abs(normal.y)<.9?Vector3(0,1,0):Vector3(1,0,0));
    return start+normal*u+t.normalized()*std::sqrt(std::max(0.,length*length-u*u));
}
}

void DigitChains::_bind_methods() {
    ClassDB::bind_method(D_METHOD("bind_motion","queries"),&DigitChains::bind_motion);
    ClassDB::bind_static_method("DigitChains",D_METHOD("tangent","start","end","normal","depth","length"),&tangent);
    ClassDB::bind_static_method("DigitChains",D_METHOD("unwind","prior","axis","wanted","step"),&DigitChains::unwind);
    ClassDB::bind_static_method("DigitChains",D_METHOD("arm_frames","frames","joints","rest","points","roll",
                                                       "roll_rest","root","palm","limit","dt","seeded"),&DigitChains::arm_frames);
    ClassDB::bind_method(D_METHOD("pose","frames","joints","bones","chain","wrist","terminal","step"),&DigitChains::pose);
    ClassDB::bind_method(D_METHOD("bind_queries","sweep_ray","query","shape"),&DigitChains::bind_queries);
    ClassDB::bind_method(D_METHOD("sweep","space","start","next","margin","length"),&DigitChains::sweep);
    ClassDB::bind_method(D_METHOD("prepare_hand","hand","palm","kind","id","arch","spread","clench","curl","snatch",
                                  "clock","tremor","tendon","passes","turn","release","reach","bend","travel"),&DigitChains::prepare_hand);
    ClassDB::bind_method(D_METHOD("move_finger","space","frames","digit","flex","joints","neutral","lengths","base","tip",
                                  "length","radius","shaft","hull","last","prior","terminal","relaxed","departure","away",
                                  "arrival","toward","unseeded","continuing"),&DigitChains::move_finger);
    ClassDB::bind_method(D_METHOD("settle","space","chain","lengths","shaft","tip","normal","point","deck","wall"),&DigitChains::settle);
    ClassDB::bind_method(D_METHOD("pad_edge","space","prior","end","orientation","hull","length"),&DigitChains::pad_edge);
    ClassDB::bind_static_method("DigitChains",D_METHOD("terminal","wrist","neutral","segment","pad","face","normal"),&DigitChains::terminal);
    BIND_ENUM_CONSTANT(FREE);
    BIND_ENUM_CONSTANT(PLANE);
    BIND_ENUM_CONSTANT(PIPE);
    BIND_ENUM_CONSTANT(EDGE);
    ClassDB::bind_method(D_METHOD("fit","hand","palm","start","goal","neutral","lengths",
                                  "inward","bend","reflex","clench","lift","passes","turn",
                                  "mode","pivot","axis","pipe_radius","margin","space"),&DigitChains::fit);
}

void DigitChains::bind_queries(const Ref<PhysicsRayQueryParameters3D> &sweep_ray,
                               const Ref<PhysicsShapeQueryParameters3D> &query,const Ref<SphereShape3D> &shape) {
    if (motion.is_null()) motion.instantiate();
    ray=sweep_ray;
    ball=query;
    sphere=shape;
}

Vector3 DigitChains::sweep(PhysicsDirectSpaceState3D *space,Vector3 start,Vector3 next,double margin,double length) const {
    ERR_FAIL_COND_V(!space || ray.is_null() || ball.is_null() || sphere.is_null(),next);
    auto end=start+(next-start).normalized()*length;
    if (const auto *hit=motion->ray(space,ray,start,end)) {
        auto point=hit->get_position(),normal=hit->get_normal();
        end=tangent(start,end,normal,margin+(point-end).dot(normal),length);
    }
    auto push=motion->push(space,ball,sphere,end,margin);
    if (push.length_squared()>.0000001) end=tangent(start,end,push.normalized(),push.length(),length);
    return end;
}

PackedVector3Array DigitChains::fit(Transform3D hand,Vector3 palm,Vector3 start,Vector3 goal,
                                     const PackedVector3Array &neutral,const PackedFloat32Array &lengths,
                                     Vector3 inward,double bend,Vector3 reflex,double clench,double lift,
                                     int passes,double turn,int mode,Vector3 pivot,Vector3 axis,
                                     double pipe_radius,double margin,PhysicsDirectSpaceState3D *space) const {
    int n=int(lengths.size());
    PackedVector3Array chain;
    ERR_FAIL_COND_V(n<1 || neutral.size()!=n+1,chain);
    chain.resize(n+1);
    auto *p=chain.ptrw();
    const auto *bones=neutral.ptr();
    const auto *len=lengths.ptr();
    const Basis &wrist=hand.basis;
    // The initial bend, snatch and pipe lift are in palm space. Seed
    // FABRIK here to write each joint directly into its working buffer.
    p[0]=start;
    for (int j=1;j<=n;++j) {
        double arc=std::sin(double(j)/n*Math::PI);
        auto loc=hand.xform(bones[j]-palm);
        loc-=inward*arc*bend;
        loc-=reflex*arc*.21;
        if (clench!=0.) loc+=wrist.get_column(2)*.096*arc*clench;
        if (mode==PIPE) {
            loc+=Vector3(0,lift,0)*arc;
            auto center=pivot+axis*(loc-pivot).dot(axis);
            auto delta=loc-center;
            double radius=pipe_radius+margin;
            if (delta.length_squared()<radius*radius) loc=center+delta.normalized()*radius;
        }
        p[j]=loc;
    }
    // Current fingers have short chains. Longer imported rigs can still
    // use exactly the same algorithm with a dynamically sized buffer.
    constexpr int local=8;
    std::array<Vector3,local> axes,old;
    std::vector<Vector3> extra;
    if (n>local) extra.resize(n);
    auto *rest=n<=local?axes.data():extra.data();
    const bool check_fixed_point=n<=local && mode!=EDGE;
    for (int j=0;j<n;++j) rest[j]=wrist.xform((bones[j+1]-bones[j]).normalized());
    for (int k=0;k<passes;++k) {
        if (check_fixed_point) for (int i=1;i<n;++i) old[i]=p[i];
        p[n]=goal;
        for (int j=n-1;j>=0;--j) p[j]=p[j+1]+(p[j]-p[j+1]).normalized()*len[j];
        p[0]=start;
        Vector3 previous;
        for (int j=0;j<n;++j) {
            auto delta=(p[j+1]-p[j]).normalized();
            if (delta.length_squared()<.001) delta=rest[j];
            delta=cap_turn(delta,j?turn:turn*.93,j?previous:rest[j]);
            auto next=p[j]+delta*len[j];
            if (j<n-1) {
                if (mode==PIPE) {
                    auto center=pivot+axis*(next-pivot).dot(axis);
                    auto d=next-center;
                    double r=pipe_radius+margin;
                    if (d.length_squared()<r*r) next=center+d.normalized()*r;
                } else if (mode==EDGE) {
                    // Query both finite faces instead of extending a plane past the corner.
                    next=sweep(space,p[j],next,margin+.003,len[j]);
                } else if (mode==PLANE) {
                    double distance=(next-pivot).dot(axis);
                    if (distance<margin) next=tangent(p[j],next,axis,margin-distance,len[j]);
                }
            }
            previous=(next-p[j]).normalized();
            p[j+1]=p[j]+previous*len[j];
        }
        // Both endpoints are assigned on every pass. Only exact equality
        // of all interior joints is a fixed point. Edge probes always run.
        if (check_fixed_point) {
            int i=1;
            while (i<n && old[i]==p[i]) ++i;
            if (i==n) break;
        }
    }
    return chain;
}

PackedVector3Array DigitChains::free_fit(Transform3D hand,Vector3 palm,Vector3 base,Vector3 end,
                           const PackedVector3Array &neutral,const PackedFloat32Array &lengths,
                           double length,int kind,int digit,double arch,double spread,double clench,
                           double curl,double flex,double pulse,double tendon,bool snatch,int passes,double turn) const {
    // Follow the traveling wrist. Opposing claws curl earlier than the
    // middle pair, with the same tendon pulse and angular bounds as a grip.
    auto start=hand.xform(base);
    const bool haul=kind==0;
    if (haul) {
        if (arch>.0) {
            double closure=arch*Math::smoothstep(.085,.35,std::abs(double(end.x)));
            double folded=end.x*closure;
            end.x-=.429*folded;
            end.z+=std::abs(folded)*.284;
        }
        end.x+=spread*.183*end.x;
        end.y+=spread*(.152+.023*std::sin(digit*2.83));
        end.z+=spread*.074;
        if (clench>.0) {
            double close=Math::smoothstep(.0,.91+.11*std::sin(digit*1.83),clench);
            end=end.lerp(Vector3(base.x*.51,base.y-length*.587,base.z*.846),close);
        }
    }
    auto tip=hand.xform(end);
    auto inward=haul?-hand.basis.get_column(1):hand.basis.get_column(2);
    auto diff=(tip-start).normalized();
    auto move=(-inward*.4-diff*.73)*curl*tendon;
    auto scoop=haul?inward:-inward;
    move+=(scoop*.54-diff*.436)*flex*length;
    auto aimed=tip+move+inward*pulse;
    auto goal=start+(aimed-start).limit_length(length*.999);
    return fit(hand,palm,start,goal,neutral,lengths,inward,.048*curl+pulse*.41,scoop*flex*length,
               snatch?clench:.0,.0,passes,turn,FREE,Vector3(),Vector3(),.0,.0,nullptr);
}

PackedVector3Array DigitChains::settle(PhysicsDirectSpaceState3D *space,PackedVector3Array chain,
                             const PackedFloat32Array &lengths,double shaft,double tip,Vector3 normal,Vector3 point,
                             bool deck,bool wall) const {
    const int n=int(lengths.size());
    ERR_FAIL_COND_V(n<1 || chain.size()!=n+1 || !space || motion.is_null(),chain);
    auto *p=chain.ptrw();
    const auto *len=lengths.ptr();
    const Vector3 up(0,1,0),plane=wall?normal:up;
    for (int i=1;i<=n;++i) {
        double margin=i<n?shaft:.018;
        auto at=p[i-1]+(p[i]-p[i-1]).normalized()*len[i-1];
        auto shift=motion->push(space,ball,sphere,at+plane*margin,margin).slide(plane);
        if (shift.length_squared()>.0000001) at=tangent(p[i-1],at,shift.normalized(),shift.length(),len[i-1]);
        auto over=normal,pivot=point;
        if (deck) {
            // A narrow slat cannot support a claw past its visible edge.
            auto *hit=motion->ray(space,ray,at+up*.082,at-up*.146);
            if (hit && hit->get_normal().y>.65) {
                over=hit->get_normal();
                pivot=hit->get_position();
            } else {
                over=up;
                pivot=Vector3();
            }
        }
        double under=tip-(at-pivot).dot(over);
        if (under>.0) at=tangent(p[i-1],at,over,under,len[i-1]);
        p[i]=at;
    }
    return chain;
}

Vector3 DigitChains::pad_edge(PhysicsDirectSpaceState3D *space,Vector3 prior,Vector3 end,Basis orientation,
                               const PackedVector3Array &hull,double length) const {
    // A rotating disc can be nearly edge-on. Query its entire radial
    // support against every nearby plane, including finite pipe caps.
    constexpr double radius=.121;
    ERR_FAIL_COND_V(!space || motion.is_null(),end);
    auto *pairs=motion->sphere(space,ball,sphere,end,radius);
    if (!pairs) return end;
    const auto *points=hull.ptr();
    const int count=pairs->get_collision_count();
    auto result=end;
    for (int i=0;i<count;++i) {
        auto shift=pairs->get_point_on_colliding_shape(i)-pairs->get_point_on_queried_shape(i);
        auto n=shift.normalized(),dir=orientation.transposed().xform(-n);
        float support=0.f;
        for (int j=0;j<hull.size();++j) support=std::max(support,dir.dot(points[j]));
        double depth=shift.length()-radius+support+.003;
        depth-=(result-end).dot(n);
        if (depth>.0002) result=tangent(prior,result,n,depth,length);
    }
    return result;
}

Basis DigitChains::terminal(Basis wrist,Vector3 neutral,Vector3 segment,bool pad,Vector3 face,Vector3 normal) {
    auto from=wrist.xform(neutral.normalized());
    auto frame=Basis(Quaternion(from,segment.normalized()))*wrist;
    if (pad) frame=Basis(Quaternion(frame.xform(face).normalized(),-normal))*frame;
    return frame;
}

// The grip and tendon cadence belong to the hand, not an individual claw.
void DigitChains::prepare_hand(Transform3D hand,Vector3 palm,int kind,int id,double arch,double spread,
                               double clench,double curl,bool snatch,double clock,double tremor,double tendon,
                               int passes,double turn,double release,double reach,double bend,double travel) {
    wrist={hand,palm,kind,id,passes,snatch,arch,spread,clench,curl,clock,tremor,tendon,turn,release,reach,bend,travel,
           clock>.036?bend*1.72:-1.,kind==HAUL?-1.:bend*1.52+Math::smoothstep(.41,.98,reach)*.71};
}

Array DigitChains::move_finger(PhysicsDirectSpaceState3D *space,Array frames,int digit,double flex,
                               const PackedInt32Array &joints,const PackedVector3Array &neutral,const PackedFloat32Array &lengths,
                               Vector3 base,Vector3 tip,double length,double radius,double shaft,
                               const PackedVector3Array &hull,const PackedVector3Array &last,Basis prior,Basis end,
                               PackedVector3Array relaxed,PackedVector3Array departure,Basis away,
                               const PackedVector3Array &arrival,Basis toward,bool unseeded,bool continuing) const {
    const auto &w=wrist;
    const auto &t=w.hand.basis;
    const int n=int(lengths.size());
    ERR_FAIL_COND_V(n<1 || joints.size()!=n+1 || neutral.size()!=n+1 || last.size()!=n+1 ||
                    (!unseeded && w.release>0. && departure.size()!=n) || (w.reach>0. && arrival.size()!=n),Array());
    const double pulse=std::sin(w.clock*3.94+digit*1.67+w.id)*w.tremor;
    auto chain=free_fit(w.hand,w.palm,base,tip,neutral,lengths,length,w.kind,digit,w.arch,w.spread,
                        w.clench,w.curl,flex,pulse,w.tendon,w.snatch,w.passes,w.turn);
    if (unseeded) {
        departure.resize(n);
        auto *d=departure.ptrw();
        const auto *q=chain.ptr();
        Basis inverse=t.transposed();
        for (int i=0;i<n;++i) d[i]=inverse.xform((q[i+1]-q[i]).normalized());
    }
    const double gap=w.id==2 && digit==0?.073:.056;
    const double clearance=Math::lerp(w.kind==PAD?gap:std::max(.034,radius),radius,std::max(w.release,w.reach));
    swing(chain,last,relaxed,departure,arrival,lengths,prior,unseeded?-1.:w.step,continuing?w.travel:-1.,clearance,shaft,space);

    const auto *bones=neutral.ptr();
    auto *p=chain.ptrw();
    auto axis=bones[n]-bones[n-1];
    auto target=terminal(t,axis,p[n]-p[n-1],false,{}, {});
    if (w.kind==HOOK && w.twist>=0.) {
        const int id=joints[n];
        ERR_FAIL_INDEX_V(id,frames.size(),Array());
        target=unwind(Transform3D(frames[id]).basis,axis.normalized(),target,w.twist);
    }
    if (w.kind==PAD) {
        if (w.release>0.) target=target.slerp(t*away,w.release);
        if (w.reach>0.) target=target.slerp(t*toward,w.reach);
        // Keep a rotating disc continuous even as the arm unfolds.
        if (w.clock>.036) {
            double phi=end.get_rotation_quaternion().angle_to(target.get_rotation_quaternion());
            if (phi>w.bend*3.13) target=end.slerp(target,w.bend*3.13/phi);
        }
        p[n]=pad_edge(space,p[n-1],p[n],target,hull,lengths[n-1]);
    }
    target.orthonormalize();
    pose(frames,joints,neutral,chain,t,target,w.twist);
    Array result;
    result.resize(unseeded?4:3);
    result[0]=chain;
    result[1]=relaxed;
    result[2]=target;
    if (unseeded) result[3]=departure;
    return result;
}

void DigitChains::swing(PackedVector3Array &chain,const PackedVector3Array &last,PackedVector3Array &relaxed,
                         const PackedVector3Array &departure,const PackedVector3Array &arrival,const PackedFloat32Array &lengths,
                         Basis prior,double step,double travel,double tip,double shaft,PhysicsDirectSpaceState3D *space) const {
    const auto &t=wrist.hand.basis;
    const double release=wrist.release,reach=wrist.reach,bend=wrist.bend;
    const int n=int(lengths.size());
    const bool reset=relaxed.size()!=n;
    if (reset) relaxed.resize(n);
    auto *p=chain.ptrw();
    auto *tendon=relaxed.ptrw();
    // Consume each old segment before its tip is written. One unique buffer
    // stores both the FABRIK fit and the swept result.
    auto start=p[0];
    const auto *prev=last.ptr();
    const auto *from=departure.ptr();
    const auto *to=arrival.ptr();
    const auto *len=lengths.ptr();
    const auto local=t.transposed();
    const auto before=prior.transposed();
    for (int j=0;j<n;++j) {
        // Only limit the relaxed tendon. Incoming and departing support
        // directions must retain their measured length and wrist space.
        auto free=local.xform((p[j+1]-start).normalized());
        start=p[j+1];
        auto delta=cap_turn(free,bend,reset?free:tendon[j]);
        tendon[j]=delta;
        if (release>0.) delta=delta.slerp(from[j],release);
        if (reach>0.) delta=delta.slerp(to[j],reach);
        const double length=len[j];
        auto aim=p[j]+t.xform(delta)*length;
        if (travel>=0.) {
            // Intersect the fingertip travel sphere with the phalanx sphere.
            auto old=prev[j+1]-p[j];
            double d=old.length();
            if (d>.0001 && prev[j+1].distance_to(aim)>travel) {
                double axial=(d*d+length*length-travel*travel)/(2.*d*length);
                auto bounded=cap_turn((aim-p[j]).normalized(),std::acos(std::clamp(axial,-1.,1.)),old/d);
                aim=p[j]+bounded*length;
            }
        }
        double margin=j<n-1?shaft:tip;
        p[j+1]=sweep(space,p[j],aim,margin,length);
        if (step>=0.) {
            // Near a wall projection singularity, prefer the continuous bend.
            auto previous=t.xform(before.xform((prev[j+1]-prev[j]).normalized()));
            auto actual=(p[j+1]-p[j]).normalized();
            if (actual.dot(previous)<std::cos(step)) {
                auto target=p[j]+cap_turn(actual,step,previous)*length;
                p[j+1]=sweep(space,p[j],target,margin,length);
            }
        }
    }
}

// At an antiparallel pose there is no unique shortest arc. Transport
// the previous radial axis before recovering twist around the new shaft.
Basis DigitChains::unwind(Basis prior,Vector3 axis,Basis wanted,double step) {
    double trace=0.;
    for (int i=0;i<3;i++) trace+=prior.get_column(i).dot(wanted.get_column(i));
    if (trace>1.+2.*std::cos(step)) return wanted;
    auto to=wanted.xform(axis);
    auto carried=Basis(Quaternion(prior.xform(axis),to))*prior;
    auto relative=(wanted*carried.transposed()).get_rotation_quaternion();
    double twist=Math::wrapf(2.*std::atan2(double(Vector3(relative.x,relative.y,relative.z).dot(to)),
                                          double(relative.w)),-Math::PI,Math::PI);
    if (std::abs(twist)<=step) return wanted;
    return (Basis(to,std::copysign(step,twist))*carried).orthonormalized();
}

// The forearm roll and the adjacent shaft share the same twist limit.
// The roll joint has its own rest point, between the wrist and the elbow.
void DigitChains::arm_frames(Array frames,const PackedInt32Array &joints,const PackedVector3Array &rest,
                             const PackedVector3Array &points,int roll,Vector3 roll_rest,
                             Basis root,Basis palm,double limit,double dt,bool seeded) {
    int count=int(joints.size()),total=int(frames.size());
    ERR_FAIL_COND(count<2 || rest.size()!=count || points.size()!=count);
    ERR_FAIL_INDEX(roll,total);
    const auto *ids=joints.ptr();
    const auto *neutral=rest.ptr();
    const auto *link=points.ptr();
    for (int i=0;i<count;++i) {
        int id=ids[i];
        ERR_FAIL_INDEX(id,total);
        auto rotation=palm;
        if (i<count-1) {
            auto axis=(neutral[i+1]-neutral[i]).normalized();
            auto base=root.xform(axis);
            auto direction=(link[i+1]-link[i]).normalized();
            if (direction.length_squared()<.5) direction=base;
            rotation=Basis(Quaternion(base,direction))*root;
            if (i==count-2) {
                auto delta=(palm*rotation.transposed()).get_rotation_quaternion();
                double twist=2.*std::atan2(double(Vector3(delta.x,delta.y,delta.z).dot(direction)),double(delta.w));
                twist=std::clamp(Math::wrapf(twist,-Math::PI,Math::PI),-limit,limit);
                auto wrist=Basis(direction,twist*.61)*rotation;
                if (seeded) wrist=unwind(Transform3D(frames[roll]).basis,axis,wrist,dt*24.3);
                frames[roll]=Transform3D(wrist,link[i].lerp(link[i+1],.61)-wrist.xform(roll_rest));
                rotation=Basis(direction,twist*.17)*rotation;
            }
            if (seeded) rotation=unwind(Transform3D(frames[id]).basis,axis,rotation,dt*25.6);
        }
        frames[id]=Transform3D(rotation,link[i]-rotation.xform(neutral[i]));
    }
}

void DigitChains::pose(Array frames,const PackedInt32Array &joints,const PackedVector3Array &bones,
                        const PackedVector3Array &chain,Basis wrist,Basis terminal,double step) const {
    const int count=int(joints.size());
    const int total=int(frames.size());
    ERR_FAIL_COND(count<2 || bones.size()!=count || chain.size()!=count);
    const auto *ids=joints.ptr();
    const auto *rest=bones.ptr();
    const auto *p=chain.ptr();
    for (int j=0;j<count;++j) {
        const int id=ids[j];
        ERR_FAIL_INDEX(id,total);
        auto rotation=terminal;
        if (j<count-1) {
            auto axis=(rest[j+1]-rest[j]).normalized();
            auto target=(p[j+1]-p[j]).normalized();
            rotation=target.length_squared()>.99?Basis(Quaternion(wrist.xform(axis),target))*wrist:wrist;
            if (step>=0.) rotation=unwind(Transform3D(frames[id]).basis,axis,rotation,step);
        }
        frames[id]=Transform3D(rotation,p[j]-rotation.xform(rest[j]));
    }
}
}
