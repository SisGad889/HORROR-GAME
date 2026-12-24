#include "tissue.hpp"
#include <godot_cpp/classes/worker_thread_pool.hpp>
#include <godot_cpp/core/class_db.hpp>
#include <algorithm>
#include <cmath>

namespace viscera {
void TissueLattice::_bind_methods() {
    ClassDB::bind_method(D_METHOD("bind_motion","queries"),&TissueLattice::bind_motion);
    ClassDB::bind_method(D_METHOD("prepare","weights","springs","zones","edges","lengths","tets","volumes","gradients"),&TissueLattice::prepare);
    ClassDB::bind_method(D_METHOD("bind_pose","joints","parents","rest"),&TissueLattice::bind_pose);
    ClassDB::bind_method(D_METHOD("anchors","frames","breath","expansion"),&TissueLattice::anchors);
    ClassDB::bind_method(D_METHOD("publish","frames","inverse","points","anchor","flags"),&TissueLattice::publish);
    ClassDB::bind_method(D_METHOD("bind_shoulder","particles","frames","offsets","weights","denominator"),&TissueLattice::bind_shoulder);
    ClassDB::bind_method(D_METHOD("bind_queries","query","sphere","radius","lateral"),&TissueLattice::bind_queries);
    ClassDB::bind_method(D_METHOD("contacts","space","points","anchor","obstacles","prop_layer","margin"),&TissueLattice::contacts);
    ClassDB::bind_method(D_METHOD("shoulder_contacts","space","frames","points","velocity","dt","margin","clearance"),&TissueLattice::shoulder_contacts);
    ClassDB::bind_method(D_METHOD("forearm","points","anchor","root","side","joints","palm","thumb","snatch","dt","pressure","dent","planes","axes"),&TissueLattice::forearm);
    ClassDB::bind_method(D_METHOD("arms","pressed","axes","planes","narrow","joint_planes","inward"),&TissueLattice::arms);
    ClassDB::bind_method(D_METHOD("integrate","position","velocity","previous","anchor","dt","substeps","passes","direction","damping","body_damping","drag","compliance","max_speed","volumes"),&TissueLattice::integrate,DEFVAL(Variant()));
    ClassDB::bind_method(D_METHOD("measure","position"),&TissueLattice::measure);
    ClassDB::bind_method(D_METHOD("material","body","face","cheek_slack","fold_tension","shear_compliance","bulk_compliance"),&TissueLattice::material);
    ClassDB::bind_method(D_METHOD("project","position","previous","anchor","h","alpha","order","reset"),&TissueLattice::project);
}

bool TissueLattice::prepare(const PackedFloat32Array &weights,const PackedFloat32Array &springs,
                             const PackedInt32Array &zones,const PackedInt32Array &edges,
                             const PackedFloat32Array &lengths,const PackedInt32Array &tets,
                             const PackedFloat32Array &volumes,const PackedFloat32Array &gradients) {
    const int64_t n=weights.size();
    if (n<1 || springs.size()!=n || zones.size()!=n || edges.size()!=lengths.size()*2 ||
        tets.size()!=volumes.size()*4 || gradients.size()!=volumes.size()) return false;
    for (auto k:edges) if (k<0 || k>=n) return false;
    for (auto k:tets) if (k<0 || k>=n) return false;
    for (int i=0;i<n;++i) if (!(weights[i]>0) || !(springs[i]>0)) return false;
    rig.clear();
    shoulders.clear();
    frame_ids.clear();
    shoulders_hit.clear(); compressed.clear(); squeezed.clear();
    touching.clear(); soles.clear();
    walls.assign(n,Barrier{});
    for (int i=0;i<n;++i) if (zones[i]==SOLE) soles.push_back(i);
    nodes.resize(n); links.resize(lengths.size()); cells.resize(volumes.size());
    for (int i=0;i<n;++i) nodes[i]={weights[i],springs[i],zones[i],{}};
    for (int i=0;i<lengths.size();++i) links[i]={edges[i*2],edges[i*2+1],lengths[i],0};
    for (int i=0;i<volumes.size();++i)
        cells[i]={tets[4*i],tets[4*i+1],tets[4*i+2],tets[4*i+3],volumes[i],gradients[i],0};
    return true;
}

bool TissueLattice::bind_pose(const PackedInt32Array &joints,const PackedInt32Array &parents,
                              const PackedVector3Array &rest) {
    if (size_t(joints.size())!=nodes.size() || parents.size()!=rest.size()) return false;
    rig.clear();
    frame_count=int(rest.size());
    for (int id:joints) {
        if (id<0 || id>=frame_count || parents[id]<0 || parents[id]>=frame_count) return false;
        rig.push_back({id,parents[id],rest[id]});
    }
    return true;
}

PackedVector3Array TissueLattice::anchors(const Array &frames,double breath,double expansion) const {
    if (frames.size()!=frame_count || rig.size()!=nodes.size()) return {};
    PackedVector3Array result;
    result.resize(nodes.size());
    auto *out=result.ptrw();
    for (size_t i=0;i<rig.size();++i) {
        const auto &p=rig[i];
        Transform3D parent=frames[p.parent];
        auto local=p.rest;
        if (nodes[i].zone==FOLD || nodes[i].zone==BACK) {
            double amount=breath*expansion*Math::smoothstep(-1.6,-.13,double(local.z));
            local.x=float(local.x+local.x*amount);
            local.y=float(local.y+std::max(local.y-.341,0.)*amount*1.41);
        }
        out[i]=parent.xform(local);
    }
    return result;
}

// Apply the constrained particles to the actual neutral-space joint frames
// in mesh order. The motor consumes these mass and width measurements.
Dictionary TissueLattice::publish(Array frames,Transform3D inverse,const PackedVector3Array &points,
                                  const PackedVector3Array &anchor,const PackedByteArray &flags) const {
    Dictionary state;
    if (frames.size()!=frame_count || rig.size()!=nodes.size() || size_t(points.size())!=nodes.size() ||
        anchor.size()!=points.size() || flags.size()!=points.size()) return state;
    const auto *x=points.ptr(),*target=anchor.ptr();
    const auto *hit=flags.ptr();
    Vector3 center;
    double mass=0.,max_offset=0.,lag=0.,lo=INFINITY,hi=-INFINITY,min_span=INFINITY,max_span=0.;
    int contacts=0,sides=0;
    for (size_t i=0;i<rig.size();++i) {
        const auto &p=rig[i];
        Transform3D frame=frames[p.parent];
        frame.origin=x[i]-frame.basis.xform(p.rest);
        frames[p.joint]=frame;
        double m=1./nodes[i].weight;
        center+=x[i]*float(m);
        mass+=m;
        double offset=target[i].distance_to(x[i]);
        max_offset=std::max(max_offset,offset);
        int zone=nodes[i].zone;
        if (zone==CHEEK) lag=std::max(lag,offset);
        if (hit[i]) {
            ++contacts;
            if (((hit[i]&1) && std::abs(walls[i].normal[0].y)<.73) ||
                ((hit[i]&2) && std::abs(walls[i].normal[1].y)<.73)) ++sides;
        }
        auto local=inverse.xform(x[i]);
        if (zone==FOLD) {
            lo=std::min(lo,double(local.x));
            hi=std::max(hi,double(local.x));
        }
        if (zone<ZYGOMA) {
            min_span=std::min(min_span,double(local.z));
            max_span=std::max(max_span,double(local.z));
        }
    }
    state["center"]=center/float(mass);
    state["contacts"]=contacts;
    state["sides"]=sides;
    state["width"]=hi-lo;
    state["extension"]=max_span-min_span;
    state["offset"]=max_offset;
    state["lag"]=lag;
    return state;
}

bool TissueLattice::bind_shoulder(const PackedInt32Array &indices,const PackedInt32Array &frames,
                                  const PackedVector3Array &offsets,const PackedFloat32Array &weights,double denominator) {
    const auto n=indices.size();
    if (n<1 || n>4 || frames.size()!=n || offsets.size()!=n || weights.size()!=n || !(denominator>0.)) return false;
    Shoulder sample;
    sample.count=int(n);
    sample.denominator=denominator;
    for (int j=0;j<n;++j) {
        if (indices[j]<-1 || indices[j]>=int(nodes.size()) || frames[j]<0) return false;
        int slot=int(std::find(frame_ids.begin(),frame_ids.end(),frames[j])-frame_ids.begin());
        if (slot==int(frame_ids.size())) frame_ids.push_back(frames[j]);
        sample.links[j]={indices[j],slot,offsets[j],weights[j]};
    }
    shoulders.push_back(sample);
    return true;
}

bool TissueLattice::bind_queries(const Ref<PhysicsShapeQueryParameters3D> &query,const Ref<SphereShape3D> &sphere,
                                  const PackedFloat32Array &radius,const PackedFloat32Array &lateral) {
    if (query.is_null() || sphere.is_null() || size_t(radius.size())!=nodes.size() || radius.size()!=lateral.size()) return false;
    if (motion.is_null()) motion.instantiate();
    ball=query;
    probe=sphere;
    for (size_t i=0;i<nodes.size();++i) {
        walls[i].radius=radius[i];
        walls[i].lateral=lateral[i];
    }
    return true;
}

// Keep both manifolds. Fixed geometry receives the whole displacement,
// and a movable board or drum shares the impulse with the skin solver.
Dictionary TissueLattice::contacts(PhysicsDirectSpaceState3D *space,const PackedVector3Array &points,
                                    const PackedVector3Array &anchor,int obstacles,int prop_layer,double margin) {
    Dictionary state;
    if (!space || ball.is_null() || probe.is_null() || size_t(points.size())!=nodes.size() ||
        points.size()!=anchor.size()) return state;
    touching.clear();
    const auto *x=points.ptr(),*target=anchor.ptr();
    for (size_t i=0;i<nodes.size();++i) {
        const int zone=nodes[i].zone;
        if (zone==CORE || zone==ZYGOMA) continue;
        auto &w=walls[i];
        const double r=w.lateral+margin;
        const auto p=x[i];
        ball->set_collision_mask(obstacles & ~prop_layer);
        Vector2 share(1,1);
        Vector3 first,second;
        double depth=-INFINITY,other=-INFINITY;
        auto inspect=[&](bool movable) {
            const auto *pairs=motion->sphere(space,ball,probe,p,r);
            if (!pairs) return;
            const int count=pairs->get_collision_count();
            for (int k=0;k<count;++k) {
                const auto push=pairs->get_point_on_colliding_shape(k)-pairs->get_point_on_queried_shape(k);
                if (push.length_squared()<.00000001) continue;
                auto n=push.normalized();
                // The ventral fold has a smaller extent towards the ground.
                const double clearance=Math::lerp(w.lateral,w.radius,double(n.y)*n.y);
                if (zone==SOLE && n.y<-.31 && p.y<w.radius+.031) continue;
                const double penetration=push.length()-r+clearance;
                if (penetration < -margin) continue;
                double restraint=1.;
                if (movable) {
                    const double stretch=std::max(.0,(p-target[i]).dot(n)+penetration);
                    const double strain=stretch/(1.5*clearance);
                    restraint=1./(1.+strain*strain);
                }
                if (penetration>depth) {
                    if (n.dot(first)<.68) {
                        second=first;
                        other=depth;
                        share.y=share.x;
                    }
                    first=n;
                    share.x=float(restraint);
                    depth=penetration;
                } else if (penetration>other && n.dot(first)<.68) {
                    second=n;
                    other=penetration;
                    share.y=float(restraint);
                }
            }
        };
        inspect(false);
        if (obstacles&prop_layer) {
            ball->set_collision_mask(prop_layer);
            inspect(true);
        }
        if (depth==-INFINITY) continue;
        touching.push_back(int(i));
        w.normal[0]=first;
        w.normal[1]=second;
        // Match the PackedFloat32Array plane quantization used by the rig.
        w.lower[0]=float(p.dot(first)+depth);
        w.lower[1]=float(p.dot(second)+other);
        w.share=share;
    }
    ball->set_collision_mask(obstacles);
    PackedInt32Array ids;
    PackedVector3Array normals,secondary;
    PackedFloat32Array bounds,secondary_bounds;
    PackedVector2Array share;
    ids.resize(touching.size());
    if (!touching.empty()) std::copy(touching.begin(),touching.end(),ids.ptrw());
    const auto n=nodes.size();
    normals.resize(n); secondary.resize(n); share.resize(n); bounds.resize(n); secondary_bounds.resize(n);
    auto *n1=normals.ptrw(),*n2=secondary.ptrw();
    auto *b1=bounds.ptrw(),*b2=secondary_bounds.ptrw();
    auto *weights=share.ptrw();
    for (size_t i=0;i<n;++i) {
        n1[i]=walls[i].normal[0]; n2[i]=walls[i].normal[1];
        b1[i]=float(walls[i].lower[0]); b2[i]=float(walls[i].lower[1]);
        weights[i]=walls[i].share;
    }
    state["contacting"]=ids; state["normals"]=normals; state["secondary_normals"]=secondary;
    state["bounds"]=bounds; state["secondary_bounds"]=secondary_bounds; state["share"]=share;
    return state;
}

// The skin samples share the same few bone transforms. Evaluate each
// attachment in its original order, then let Jolt query the exact sphere.
Array TissueLattice::shoulder_contacts(PhysicsDirectSpaceState3D *space,const Array &frames,
                                        const PackedVector3Array &points,const PackedVector3Array &velocity,
                                        double dt,double margin,double clearance) {
    Array result;
    shoulders_hit.clear();
    if (!space || ball.is_null() || probe.is_null() || size_t(points.size())!=nodes.size() ||
        velocity.size()!=points.size()) return result;
    frame_cache.resize(frame_ids.size());
    for (size_t j=0;j<frame_ids.size();++j) {
        int id=frame_ids[j];
        if (id>=frames.size() || frames[id].get_type()!=Variant::TRANSFORM3D) return result;
        frame_cache[j]=frames[id];
    }
    const auto *x=points.ptr(),*v=velocity.ptr();
    for (size_t i=0;i<shoulders.size();++i) {
        const auto &sample=shoulders[i];
        Vector3 p,fixed;
        for (int j=0;j<sample.count;++j) {
            const auto &a=sample.links[j];
            const auto &frame=frame_cache[a.frame];
            if (a.node<0) fixed+=frame.xform(a.offset)*a.influence;
            else {
                fixed+=frame.basis.xform(a.offset)*a.influence;
                p+=(x[a.node]+v[a.node]*float(dt))*a.influence;
            }
        }
        p+=fixed;
        const auto *pairs=motion->sphere(space,ball,probe,p,margin);
        if (!pairs) continue;
        const int count=pairs->get_collision_count();
        Vector3 normal;
        double deepest=0.;
        for (int k=0;k<count;++k) {
            auto push=pairs->get_point_on_colliding_shape(k)-pairs->get_point_on_queried_shape(k);
            if (push.length_squared()<=deepest) continue;
            deepest=push.length_squared();
            normal=push.normalized();
        }
        if (deepest<.0000001) continue;
        const double lower=(p-fixed).dot(normal)+std::sqrt(deepest)-margin+clearance;
        shoulders_hit.push_back({int(i),normal,lower});
        result.push_back(int(i));
        result.push_back(normal);
        result.push_back(lower);
    }
    return result;
}

void TissueLattice::material(double body,double face,double cheek_slack,double fold_tension,
                              double shear_compliance,double bulk_compliance) {
    fascia=body; malar=face; slack=cheek_slack; tension=fold_tension;
    shear=shear_compliance; bulk=bulk_compliance;
}

// Match GDScript scalar precision and the original packed-array rounding.
// The directed Gauss-Seidel loop depends on each preceding displacement.
PackedVector3Array TissueLattice::project(PackedVector3Array position,const PackedVector3Array &previous,
        const PackedVector3Array &anchor,double h,double alpha,int order,bool reset) {
    if (size_t(position.size())!=nodes.size() || previous.size()!=position.size() ||
        anchor.size()!=position.size() || !(h>0.) || nodes.empty()) return position;
    material_pass(position.ptrw(),previous.ptr(),anchor.ptr(),h,alpha,order,reset);
    return position;
}

void TissueLattice::material_pass(Vector3 *x,const Vector3 *old,const Vector3 *now,double h,double alpha,
                                    int order,bool reset) {
    for (size_t i=0;i<nodes.size();++i) {
        auto &node=nodes[i];
        if (reset) node.lambda=Vector3();
        const Vector3 goal=old[i].lerp(now[i],float(alpha));
        double w=node.weight;
        double omega=node.spring*(node.zone>=ZYGOMA?malar:fascia);
        if (node.zone==FOLD || node.zone==BACK) {
            double dist=x[i].distance_to(goal);
            omega*=Math::lerp(tension,1.14,Math::smoothstep(.103,.263,dist));
        } else if (node.zone>=ZYGOMA) {
            // The sleeve below the eye tightens before it shears past the teeth.
            double dist=x[i].distance_to(goal);
            omega*=1.+2.67*Math::smoothstep(slack*.53,slack*1.52,dist);
        }
        double at=w/(omega*omega*h*h);
        auto delta=-(x[i]-goal+node.lambda*float(at))/float(w+at);
        node.lambda+=delta;
        x[i]+=delta*float(w);
    }
    const double shear_at=shear/(h*h),bulk_at=bulk/(h*h);
    for (size_t j=0;j<links.size();++j) {
        auto &e=links[order>0?j:links.size()-1-j];
        if (reset) e.lambda=0;
        Vector3 d=x[e.b]-x[e.a];
        double mag=d.length();
        if (mag<.00001) continue;
        double wa=nodes[e.a].weight,wb=nodes[e.b].weight;
        double at=shear_at*(wa+wb);
        double dl=-(mag-e.rest+at*e.lambda)/(wa+wb+at);
        e.lambda=float(e.lambda+dl);
        Vector3 impulse=d*float(dl/mag);
        x[e.b]+=impulse*float(wb);
        x[e.a]-=impulse*float(wa);
    }
    for (size_t j=0;j<cells.size();++j) {
        auto &c=cells[order>0?j:cells.size()-1-j];
        if (reset) c.lambda=0;
        Vector3 ab=x[c.b]-x[c.a],ac=x[c.c]-x[c.a],ad=x[c.d]-x[c.a];
        Vector3 gb=ac.cross(ad),gc=ad.cross(ab),gd=ab.cross(ac);
        Vector3 ga=-(gb+gc+gd);
        double v=ab.dot(gb);
        double wa=nodes[c.a].weight,wb=nodes[c.b].weight,wc=nodes[c.c].weight,wd=nodes[c.d].weight;
        double w=ga.length_squared()*wa+gb.length_squared()*wb+gc.length_squared()*wc+gd.length_squared()*wd;
        double at=bulk_at*c.scale*(wa+wb+wc+wd)*.25;
        if (v<c.rest*.55) at*=.08;
        double dl=-(v-c.rest+at*c.lambda)/std::max(.0000001,w+at);
        c.lambda=float(c.lambda+dl);
        x[c.a]+=ga*float(wa*dl);
        x[c.b]+=gb*float(wb*dl);
        x[c.c]+=gc*float(wc*dl);
        x[c.d]+=gd*float(wd*dl);
    }
}

namespace {
// Tangent-plane closest point plus the axial offset of the sloped capsule.
// Preserve the medial side of each fold as a limb sweeps past the flank.
double capsule_plane(Vector3 p,Vector3 n,Vector3 a,Vector3 b,double r) {
    auto d=b-a;
    auto e=d.slide(n);
    auto s=(p-a).slide(n);
    double across=e.length_squared(),t=0.;
    if (across>.000001) {
        t=e.dot(s)/across;
        double root=r*r-(s-e*float(t)).length_squared();
        if (root<=0.) return INFINITY;
        t-=d.dot(n)*std::sqrt(root/(across*d.length_squared()));
        t=std::clamp(t,0.,1.);
    } else if (d.dot(n)<0.f) t=1.;
    double under=r*r-(s-e*float(t)).length_squared();
    if (under<=0.) return INFINITY;
    return (a+d*float(t)).dot(n)-std::sqrt(under);
}
}

Dictionary TissueLattice::forearm(const PackedVector3Array &points,const PackedVector3Array &anchor,
                                  Basis root,double side,const PackedVector3Array &joints,Vector3 palm,
                                  const PackedVector3Array &thumb,bool snatch,double dt,double pressure,
                                  PackedFloat32Array dent,PackedFloat32Array planes,PackedVector3Array axes) const {
    Dictionary output;
    const auto count=points.size();
    if (size_t(count)!=nodes.size() || count<90 || anchor.size()!=count || dent.size()!=count ||
        planes.size()!=count || axes.size()!=count || joints.size()<3 || thumb.size()<2) return output;
    const auto outward=root.get_column(0)*float(side),forward=root.get_column(2);
    const auto shoulder=joints[0],elbow=joints[1],wrist=joints[2];
    const auto thumb_base=thumb[1],thumb_tip=thumb[thumb.size()-1];
    const auto cuff_axis=(outward*.166f+forward*.986f).normalized();
    const auto flank_axis=(outward*.873f+forward*.488f).normalized();
    const auto lift_axis=(outward*.981f+forward*.195f).normalized();
    const auto cuff_start=shoulder.lerp(elbow,.48f);
    PackedInt32Array pressed;
    auto *depth=dent.ptrw(),*bound=planes.ptrw();
    auto *axis=axes.ptrw();
    for (int ring=3;ring<7;++ring) for (int k=1;k<=4;++k) {
        if ((ring<4 && k==1) || (ring>=4 && k==4)) continue;
        const int i=13*ring+(side>0.?k:12-k);
        const auto p=anchor[i];
        const bool cuff=ring<4 || (ring==4 && k>=2);
        auto n=cuff?cuff_axis:flank_axis;
        double plane=INFINITY;
        if (cuff) plane=capsule_plane(p,n,cuff_start,elbow,.36);
        if (ring==6 && (k==2 || k==3) && snatch) {
            n=lift_axis;
            plane=std::min(plane,capsule_plane(p,n,shoulder,elbow,.339));
        }
        if (k<4) {
            plane=std::min(plane,capsule_plane(p,n,elbow,wrist,.337));
            plane=std::min(plane,capsule_plane(p,n,wrist,palm,.346));
            plane=std::min(plane,capsule_plane(p,n,palm,thumb_base,.272));
            plane=std::min(plane,capsule_plane(p,n,thumb_base,thumb_tip,.178));
        }
        const double desired=std::clamp(p.dot(n)-plane,-.075,cuff?.214:.276)*pressure;
        const double rate=desired>depth[i]?2.8:2.22;
        depth[i]=float(Math::move_toward(double(depth[i]),desired,rate*dt));
        bound[i]=p.dot(n)-depth[i];
        axis[i]=n;
        if (points[i].dot(n)+.055>=bound[i] && (plane<INFINITY || depth[i]>0.f)) pressed.push_back(i);
    }
    output["pressed"]=pressed;
    output["dent"]=dent;
    output["planes"]=planes;
    output["axes"]=axes;
    return output;
}

bool TissueLattice::arms(const PackedInt32Array &pressed,const PackedVector3Array &axes,
                         const PackedFloat32Array &planes,const PackedInt32Array &narrow,
                         const PackedFloat32Array &joint_planes,Vector3 inward) {
    const auto n=int64_t(nodes.size());
    if (axes.size()!=n || planes.size()!=n || (narrow.size() && joint_planes.size()!=n)) return false;
    compressed.clear();
    squeezed.clear();
    for (int i:pressed) {
        if (i<0 || i>=n) return false;
        compressed.push_back({i,axes[i],planes[i]});
    }
    for (int i:narrow) {
        if (i<0 || i>=n) return false;
        squeezed.push_back({i,i%13==4?inward:-inward,joint_planes[i]});
    }
    return true;
}

void TissueLattice::constrain(Step &s,const Vector3 *old,const Vector3 *now,double h,double alpha,
                               double compliance) const {
    // Compliant forearm pressure follows the moving anchor between substeps.
    auto *x=s.x;
    for (const auto &arm:compressed) {
        const int i=arm.index;
        const auto &n=arm.normal;
        const double bound=arm.lower+(old[i]-now[i]).dot(n)*(1.-alpha);
        const double gap=x[i].dot(n)-bound;
        const double lambda=s.lambda[i];
        if (gap<=0. && lambda<=0.) continue;
        const double w=nodes[i].weight;
        double dl=std::max(-lambda,(gap-compliance*lambda)/(w+compliance));
        dl=std::min(.022/w,dl);
        s.lambda[i]=float(lambda+dl);
        x[i]-=n*float(w*dl);
        if (s.lambda[i]<=0.f) continue;
        if (!(s.flags[i]&8)) { ++s.arms; ++s.forearms; }
        s.flags[i]|=8;
        s.peak=std::max(s.peak,double((now[i]-x[i]).dot(n)));
    }
    // Project the same barycentric samples used by the collision query.
    // Contributions from rigid bones were already subtracted from lower.
    for (size_t j=0;j<shoulders_hit.size();++j) {
        const auto &plane=shoulders_hit[j];
        const auto &sample=shoulders[plane.index];
        double excess=plane.lower;
        for (int k=0;k<sample.count;++k) {
            const auto &a=sample.links[k];
            if (a.node>=0) excess-=double(x[a.node].dot(plane.normal))*a.influence;
        }
        if (excess<=0.) continue;
        s.reacting[j]=1;
        const Vector3 impulse=plane.normal*float(std::min(.009,excess*.683)/sample.denominator);
        for (int k=0;k<sample.count;++k) {
            const auto &a=sample.links[k];
            if (a.node<0) continue;
            x[a.node]+=impulse*float(a.influence*nodes[a.node].weight);
            s.flags[a.node]|=16;
        }
    }
    for (const auto &joint:squeezed) {
        const int i=joint.index;
        double depth=x[i].dot(joint.normal)-joint.lower;
        if (depth<=0.) continue;
        x[i]-=joint.normal*float(std::min(.018,.83*depth));
        if (!(s.flags[i]&4)) ++s.arms;
        s.flags[i]|=4;
    }
    for (int i:touching) {
        const auto &w=walls[i];
        for (int j=0;j<2;++j) {
            const auto &n=w.normal[j];
            double depth=w.lower[j]-x[i].dot(n);
            if (depth<=0.) continue;
            depth*=w.share[j];
            x[i]+=n*float(depth);
            s.flags[i]|=1<<j;
            if (std::abs(n.y)<.73) s.pressure+=n*float(depth/(h*h*nodes[i].weight));
        }
    }
    // Thin movable boards can occlude both slabs in the contact manifold.
    for (int i:soles) if (x[i].y<walls[i].radius-.002) {
        x[i].y=float(walls[i].radius-.002);
        s.flags[i]|=32;
    }
}

// Contacts run after XPBD. Correct overstretched cells along the unblocked
// gradient components, then scan the actual positions one last time.
void TissueLattice::finish_volumes(Step &s,double max_move) const {
    auto *x=s.x;
    auto gradient=[&](int i,Vector3 g) {
        const auto &wall=walls[i];
        for (int j=0;j<2;++j) if (s.flags[i]&(1<<j)) {
            const auto &n=wall.normal[j];
            g-=n*std::min(.0f,g.dot(n))*wall.share[j];
        }
        if (nodes[i].zone==SOLE && x[i].y<wall.radius+max_move) g.y=std::max(.0f,g.y);
        return g*float(nodes[i].weight);
    };
    double total=0.,low=0.,high=0.;
    for (int sweep=0;sweep<4;++sweep) {
        total=0.; low=INFINITY; high=-INFINITY;
        bool adjusted=false;
        for (const auto &cell:cells) {
            const auto a=x[cell.a],b=x[cell.b]-a,c=x[cell.c]-a,d=x[cell.d]-a;
            const auto cross=c.cross(d);
            const double v=b.dot(cross),error=cell.rest-v;
            if (sweep<3 && max_move>0. && std::abs(error)>.48*cell.rest) {
                adjusted=true;
                const float sign=error>0.?1.f:-1.f;
                const auto gb=cross*sign,gc=d.cross(b)*sign,gd=b.cross(c)*sign,ga=-(gb+gc+gd);
                const auto da=gradient(cell.a,ga),db=gradient(cell.b,gb);
                const auto dc=gradient(cell.c,gc),dd=gradient(cell.d,gd);
                const double w=double(ga.dot(da))+gb.dot(db)+gc.dot(dc)+gd.dot(dd);
                if (w>=.0000001) {
                    const double longest=std::max({da.length_squared(),db.length_squared(),dc.length_squared(),dd.length_squared()});
                    const double change=error-sign*.45*cell.rest;
                    const float scale=float(std::min(std::abs(change)/w,max_move/std::sqrt(longest)));
                    x[cell.a]+=da*scale;
                    x[cell.b]+=db*scale;
                    x[cell.c]+=dc*scale;
                    x[cell.d]+=dd*scale;
                }
            }
            low=std::min(low,v/cell.rest);
            high=std::max(high,v/cell.rest);
            total+=v/6.;
        }
        if (!adjusted) break;
    }
    s.total=total;
    s.low=low;
    s.high=high;
}

Dictionary TissueLattice::measure(PackedVector3Array position) const {
    Dictionary state;
    if (size_t(position.size())!=nodes.size() || nodes.empty()) return state;
    Step s;
    s.x=position.ptrw();
    finish_volumes(s,0.);
    state["total_volume"]=s.total;
    state["min_ratio"]=s.low;
    state["max_ratio"]=s.high;
    return state;
}

Dictionary TissueLattice::integrate(PackedVector3Array position,PackedVector3Array velocity,
                                    const PackedVector3Array &previous,const PackedVector3Array &anchor,
                                    double dt,int substeps,int passes,int direction,
                                    double damping,double body_damping,double drag,double compliance,double max_speed,
                                    const Ref<ArmKinematics> &volumes) {
    Dictionary state;
    const auto count=position.size();
    if (size_t(count)!=nodes.size() || velocity.size()!=count || previous.size()!=count ||
        anchor.size()!=count || count==0 || !(dt>0.) || substeps<1 || passes<1) return state;
    PackedVector3Array before;
    PackedByteArray flags,reacting;
    PackedFloat32Array lambda;
    before.resize(count); lambda.resize(count);
    flags.resize(count); flags.fill(0);
    reacting.resize(shoulders_hit.size()); reacting.fill(0);
    Step s;
    s.x=position.ptrw(); s.flags=flags.ptrw();
    s.lambda=lambda.ptrw(); s.reacting=reacting.ptrw();
    auto *v=velocity.ptrw(),*prior=before.ptrw();
    const auto *old=previous.ptr(),*now=anchor.ptr();
    const double h=dt/substeps;
    const double blend=1.-std::exp(-damping*h),body_blend=1.-std::exp(-body_damping*h);
    // All Jolt contact planes and writable output buffers were captured on
    // the main thread. Solve this same step while it publishes the arm shapes.
    auto solve=[&]() {
        for (int sub=0;sub<substeps;++sub) {
            std::fill_n(s.lambda,count,0.f);
            double alpha=(sub+1.)/substeps;
            for (int i=0;i<count;++i) {
                Vector3 reference=(now[i]-old[i])/float(dt);
                prior[i]=s.x[i];
                v[i]=v[i].lerp(reference,float(nodes[i].zone>=ZYGOMA?blend:body_blend))-Vector3(0,9.81f,0)*float(h);
                s.x[i]+=v[i]*float(h);
            }
            for (int pass=0;pass<passes;++pass) {
                material_pass(s.x,old,now,h,alpha,direction,pass==0);
                constrain(s,old,now,h,alpha,compliance/(h*h));
                direction=-direction;
            }
            if (sub+1==substeps) finish_volumes(s,max_speed*h);
            for (int i=0;i<count;++i) {
                Vector3 speed=(s.x[i]-prior[i])/float(h);
                const auto &wall=walls[i];
                for (int j=0;j<2;++j) if (s.flags[i]&(1<<j)) {
                    const auto &n=wall.normal[j];
                    auto resting=speed.slide(n)*float(1.-drag/substeps)+n*std::max(.0f,speed.dot(n));
                    speed=wall.share[j]>=1.f?resting:speed.lerp(resting,wall.share[j]);
                }
                v[i]=speed.limit_length(float(max_speed));
            }
        }
    };
    if (volumes.is_valid() && volumes->staged()) {
        auto *pool=WorkerThreadPool::get_singleton();
        const auto task=pool->add_native_task([](void *data) {
            (*static_cast<decltype(solve)*>(data))();
        },&solve,true);
        volumes->publish();
        if (task>=0) pool->wait_for_task_completion(task);
        else solve();
    } else solve();
    state["total_volume"]=s.total;
    state["min_ratio"]=s.low;
    state["max_ratio"]=s.high;
    state["position"]=position;
    state["velocity"]=velocity;
    state["before"]=before;
    state["flags"]=flags;
    state["lambda"]=lambda;
    state["reacting"]=reacting;
    state["pressure"]=s.pressure;
    state["arm_contacts"]=s.arms;
    state["forearm_contacts"]=s.forearms;
    state["peak_indent"]=s.peak;
    state["direction"]=direction;
    return state;
}
}
