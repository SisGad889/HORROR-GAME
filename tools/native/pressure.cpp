#include "contact.hpp"
#include <godot_cpp/classes/worker_thread_pool.hpp>

namespace viscera {

void ContactSkin::compliance(const PackedFloat32Array &weights) {
    const auto *v=weights.ptr();
    const int size=std::min<int>(count,weights.size());
    for (int i=0;i<size;++i) yield[i]=std::clamp(v[i],.0f,1.f);
}

// Static boxes and cylinders were collected at map load. Preserve their
// order and use the exact same centre cutoff as the original queries.
void ContactSkin::configure_barriers(const Array &frames,const PackedVector3Array &sizes) {
    finish();
    prefetched=false;
    walls.clear();
    if (frames.size()!=sizes.size()) return;
    const auto *half=sizes.ptr();
    for (int i=0;i<frames.size();++i) {
        const Transform3D frame=frames[i];
        walls.push_back({frame,frame.affine_inverse(),half[i]});
    }
}

void ContactSkin::prepare_walls(Vector3 center) {
    visible_walls.clear();
    wall_center=center;
    wall_patches.resize(walls.size());
    for (size_t i=0;i<walls.size();++i) {
        const auto &wall=walls[i];
        Vector3 distance=wall.inverse.xform(center).abs()-wall.half.abs();
        if (distance.x>3.1 || distance.y>3.1 || distance.z>3.1) continue;
        visible_walls.push_back(i);
    }
    prefetched=true;
}

void ContactSkin::barriers(Vector3 center) {
    finish();
    if (initial) return;
    Timing<5>::Mark timing(timer,0);
    const bool cached=prefetched && center==wall_center;
    if (!cached) prepare_walls(center);
    // Append in original wall order, after every moving shape and its
    // displacement. Concurrent jobs may complete in any order.
    for (size_t id:visible_walls) {
        const auto &wall=walls[id];
        auto start=uint32_t(nearby.size());
        if (cached) {
            const auto &patch=wall_patches[id];
            nearby.insert(nearby.end(),patch.begin(),patch.end());
        } else {
            collect_wall(wall.frame,wall.half,nearby);
        }
        if (start<nearby.size()) surfaces.push_back({wall.frame.basis,{std::abs(wall.half.x),wall.half.y,wall.half.z},{},
            start,uint32_t(nearby.size()),wall.half.x<0,false,true,{}});
    }
    prefetched=false;
}

void ContactSkin::barrier(Transform3D frame,Vector3 half) {
    finish();
    if (initial) return;
    Timing<5>::Mark timing(timer,0);
    auto start=uint32_t(nearby.size());
    collect_wall(frame,half,nearby);
    if (start<nearby.size()) surfaces.push_back({frame.basis,{std::abs(half.x),half.y,half.z},{},
        start,uint32_t(nearby.size()),half.x<0,false,true,{}});
}

void ContactSkin::collect_wall(const Transform3D &frame,Vector3 half,std::vector<Nearby> &points) const {
    half.x=std::abs(half.x);
    const Vector3 extent=half+Vector3(.048f,.048f,.048f);
    const Basis inv=frame.basis.transposed();
    const int axis=half.min_axis_index();
    const Vector3 clip=inv.rows[axis];
    Vector3 ext;
    for (int i=0;i<3;i++) ext[i]=frame.basis.rows[i].abs().dot(extent)+.0001f;
    candidates(frame.origin,ext,inv,extent,[&](const SurfacePoint &pt) {
        const Vector3 delta=pt.p-frame.origin;
        if (std::abs(clip.dot(delta))>extent[axis]) return;
        const Vector3 q=inv.xform(delta);
        if (std::abs(q.x)>extent.x || std::abs(q.y)>extent.y || std::abs(q.z)>extent.z) return;
        points.push_back({q,uint32_t(&pt-world.data())});
    });
}

float ContactSkin::conflict(Vector3 displacement) const {
    // When the drum lies between a forearm and the belly there can be no
    // complete exit. Reject directions that would bury it deeper in a wrist.
    if (surfaces.empty()) return 0;
    const auto &s=surfaces.back();
    const Vector3 d=s.basis.xform_inv(displacement);
    const auto *metal=s.shell.is_valid() && s.shell->yielded()?s.shell.ptr():nullptr;
    float depth=0,pressure=0;
    for (const auto &p:patch) {
        const Vector3 q=p.q-d;
        const float h=s.half.y-std::abs(q.y);
        if (h<=0) continue;
        float overlap;
        if (!s.round) overlap=std::min(h,std::min(s.half.x-std::abs(q.x),s.half.z-std::abs(q.z)));
        else if (metal) overlap=-metal->distance_within(q,0.f);
        else overlap=std::min(h,s.half.x-std::sqrt(q.x*q.x+q.z*q.z));
        if (overlap<=0) continue;
        depth=std::max(depth,overlap);
        pressure+=overlap*overlap;
    }
    return depth+std::sqrt(pressure)*.098f;
}

PackedFloat32Array ContactSkin::conflicts(const PackedVector3Array &motions) const {
    PackedFloat32Array result;
    if (motions.is_empty()) return result;
    int n=int(motions.size());
    result.resize(n);
    struct Batch {
        const ContactSkin *skin;
        const Vector3 *from;
        float *to;
    } batch{this,motions.ptr(),result.ptrw()};
    // Split by direction, never by skin point. Each sum has the same
    // rounding and the caller still selects the first minimum in order.
    auto sample=[](void *data,uint32_t k) {
        const auto &work=*static_cast<Batch *>(data);
        work.to[k]=work.skin->conflict(work.from[k]);
    };
    if (n>1 && patch.size()>=384 && !surfaces.empty() && surfaces.back().shell.is_valid()) {
        auto *pool=WorkerThreadPool::get_singleton();
        auto id=pool->add_native_group_task(sample,&batch,n,std::min(6,n),true);
        pool->wait_for_group_task_completion(id);
    } else {
        for (int i=0;i<n;++i) sample(&batch,i);
    }
    return result;
}

void ContactSkin::displaced(Vector3 motion) {
    if (surfaces.empty()) return;
    auto &s=surfaces.back();
    s.shift=s.basis.xform_inv(motion);
}

// Residual contact solve after transfer of momentum and rigid displacement.
// Each row has up to four gradients, the skin's actual normalized bone
// weights. A row is unilateral and acts on the weighted position, not on
// the bone centre. A pinned link, e.g. a rigid tooth, cannot absorb pressure.
PackedVector3Array ContactSkin::project(const PackedInt32Array &parents,float dt) {
    Timing<5>::Mark timing(timer,1);
    finish();
    timer.add(4,int(nearby.size()));
    PackedVector3Array result;
    if (initial || parents.size()<count) return result;
    const auto *parent=parents.ptr();
    const float decay=std::exp(-dt*20.8f);
    for (int i=0;i<count;i++) {
        auto &v=correction[i];
        v*=yield[i]>0?decay:0.f;
        if (v.length_squared()<.00000005f) v=Vector3();
    }
    compliance_norm.resize(nearby.size());
#if defined(__SSE2__) && !defined(REAL_T_IS_DOUBLE)
    auto wide=[](Vector3 v){return _mm_set_ps(0.f,v.z,v.y,v.x);};
    wide_correction.resize(count);
#endif
    const Vector3 up(0,1,0);
    for (int pass=0;pass<6;pass++) {
        timer.add(2,1);
        // Preserve the skin between joints. A finger bends more readily than
        // the connection between successive phalanges can stretch.
        if (pass<5) for (int i=count-1;i>=0;i--) {
            int p=parent[i];
            if (yield[i]==0 || p<0 || p>=count || yield[p]==0) continue;
            const Vector3 d=correction[i]-correction[p];
            float len2=d.length_squared();
            if (len2<.000002f) continue;
            Vector3 offset=d*((1.f-.001f/std::sqrt(len2))*.721f/(yield[i]+yield[p]));
            correction[i]-=offset*yield[i];
            correction[p]+=offset*yield[p];
        }
#if defined(__SSE2__) && !defined(REAL_T_IS_DOUBLE)
        for (int i=0;i<count;++i) _mm_store_ps(wide_correction[i].v,wide(correction[i]));
#endif
        float error=0;
        for (const auto &solid:surfaces) {
            const auto &basis=solid.basis;
            float margin=solid.fixed?-.00048f:(solid.round?.009f:.006f);
            Vector3 half=solid.half+Vector3(margin,margin,margin);
            const Vector3 slope=basis.rows[1];
            const Vector3 slope_abs=slope.abs();
            const int steep=slope_abs.max_axis_index();
            const auto *metal=solid.shell.is_valid() && solid.shell->yielded()?solid.shell.ptr():nullptr;
            const Vector3 axis=metal?metal->load_axis():Vector3(0,1,0);
            const float cosine=axis.dot(slope);
            const bool flat=solid.low && metal && metal->reduction()>.623f && std::abs(cosine)>.846f;
            const float half_height=flat?(axis.y>.5f?.4405f:.2905f)*(1.f-metal->reduction()):0.f;
            const float cap=std::copysign(half_height,cosine);
#if defined(__SSE2__) && !defined(REAL_T_IS_DOUBLE)
            const auto row0=wide(basis.rows[0]),row1=wide(basis.rows[1]),row2=wide(basis.rows[2]);
            const auto shift=wide(solid.shift);
            // The low-board test accepts vertical entries no further than
            // 59 mm above this point. Cull only outside that entire sweep.
            const Vector3 rise=solid.low && slope_abs[steep]>.779f ? slope*.0295f : Vector3();
            const auto centre=wide(rise),limit=wide(half+rise.abs()+Vector3(.0001f,.0001f,.0001f));
#endif
            for (unsigned j=solid.start;j<solid.end;j++) {
                const auto &point=nearby[j];
                const auto &s=sample[point.id];
                float &norm=compliance_norm[j];
                if (!pass) {
                    norm=0;
                    for (int k=0;k<4;k++) if (s.w[k]>0)
                        norm+=yield[s.bone[k]]*s.w[k]*s.w[k];
                }
                if (norm<.009f) continue;
#if defined(__SSE2__) && !defined(REAL_T_IS_DOUBLE)
                // SIMD lanes are xyz of one row, never different contacts.
                // Constraint order and all four additions remain identical.
                auto m=_mm_setzero_ps();
                for (int k=0;k<4;k++) {
                    const auto v=_mm_load_ps(wide_correction[s.bone[k]].v);
                    m=_mm_add_ps(m,_mm_mul_ps(v,_mm_set1_ps(std::max(.0f,s.w[k]))));
                }
                auto v=_mm_add_ps(_mm_mul_ps(row0,_mm_shuffle_ps(m,m,0)),
                                  _mm_mul_ps(row1,_mm_shuffle_ps(m,m,_MM_SHUFFLE(1,1,1,1))));
                v=_mm_add_ps(v,_mm_mul_ps(row2,_mm_shuffle_ps(m,m,_MM_SHUFFLE(2,2,2,2))));
                v=_mm_add_ps(_mm_sub_ps(wide(point.q),shift),v);
                auto extent=_mm_andnot_ps(_mm_set1_ps(-0.f),_mm_add_ps(v,centre));
                if (!flat && _mm_movemask_ps(_mm_cmpgt_ps(extent,limit))) continue;
                alignas(16) float out[4];
                _mm_store_ps(out,v);
                const Vector3 q(out[0],out[1],out[2]);
                const float delta_y=_mm_cvtss_f32(_mm_shuffle_ps(m,m,_MM_SHUFFLE(1,1,1,1)));
#else
                Vector3 move;
                for (int k=0;k<4;k++) if (s.w[k]>0)
                    move+=correction[s.bone[k]]*s.w[k];
                const Vector3 q=point.q-solid.shift+basis.xform_inv(move);
                const float delta_y=move.y;
#endif
                const Vector3 d=half-q.abs();
                Vector3 n;
                float depth;
                bool inside=d.x>0 && d.y>0 && d.z>0;
                // The patch under a resting beam includes the underside.
                // Solve the vertical interval of this oriented box. When
                // the beam moves, the footprint moves in its local frame.
                if (flat) {
                    // The centre of a pad may still be lower than the top
                    // fold. Project up, even below the equator. Only test
                    // the footprint of the metal, not its bounding box.
                    const float top=(cap-q.dot(axis))/cosine;
                    if (top < -margin || top>2*half_height/std::abs(cosine)+.052f) continue;
                    if (metal->distance_within(q+slope*(top-half_height*.89f),margin)>margin &&
                        metal->distance_within(q,margin)>margin) continue;
                    n=up;
                    depth=top+margin;
                } else if (solid.low && slope_abs[steep]>.779f) {
                    float top=.182f, base=-1.f;
                    for (int k=0;k<3;k++) {
                        if (std::abs(slope[k])<.00001f) {
                            if (d[k]<=0) top=-1.f;
                        } else {
                            const float a=std::copysign(half[k],slope[k]);
                            top=std::min(top,(a-q[k])/slope[k]);
                            base=std::max(base,(-a-q[k])/slope[k]);
                        }
                    }
                    if (base>=top || top<=0 || base>.059f) continue;
                    depth=top;
                    n=up;
                } else if (!inside) {
                    continue;
                } else if (metal) {
                    depth=margin-metal->distance_within(q,margin);
                    if (depth<=0) continue;
                    n=basis.xform(metal->gradient(q));
                } else if (solid.round) {
                    const float radius=std::sqrt(q.x*q.x+q.z*q.z);
                    depth=half.x-radius;
                    if (depth<=0) continue;
                    if (d.y<depth) {
                        n=std::copysign(1.f,q.y)*basis.get_column(1);
                        depth=d.y;
                    } else {
                        n=basis.xform(Vector3(q.x,0,q.z)/std::max(.0001f,radius));
                    }
                } else {
                    int axis=d.min_axis_index();
                    depth=d[axis];
                    n=std::copysign(1.f,q[axis])*basis.get_column(axis);
                    if (solid.low) {
                        // A low plank cannot press a pad through the screed.
                        // Let a pad rest on the upper face, including when
                        // it was already firmly planted before a board slid in.
                        const int a=steep;
                        float top=half[a]-std::copysign(1.f,slope[a])*q[a];
                        if (n.y<-.31f || depth>.42f*top) {
                            depth=top/std::abs(slope[a]);
                            n=up;
                        }
                    }
                }
                if (n.y<-.01f && world[point.id].p.y+delta_y+n.y*depth<.003f) {
                    float horiz=std::sqrt(std::max(.000001f,1.f-n.y*n.y));
                    if (horiz<.29f) continue;
                    n.y=0;
                    n/=horiz;
                    depth/=horiz;
                }
                if (depth<.00007f) continue;
                error=std::max(error,depth);
                const Vector3 step=n*(std::min(.032f,depth*.944f)/norm);
                for (int k=0;k<4;k++) {
                    if (s.w[k]<=0) continue;
                    int bone=s.bone[k];
                    if (yield[bone]<=0) continue;
                    auto &v=correction[bone];
                    v+=step*(s.w[k]*yield[bone]);
                    // A pipe or the soffit can press a high elbow down.
                    // Near the floor a descending impulse may not push
                    // the web through the concrete.
                    if (world[point.id].p.y<.219f) v.y=std::max(.0f,v.y);
                    v=v.limit_length(.177f);
#if defined(__SSE2__) && !defined(REAL_T_IS_DOUBLE)
                    _mm_store_ps(wide_correction[bone].v,wide(v));
#endif
                }
            }
        }
        if (error<.00034f) break;
    }
    result.resize(count);
    Vector3 *ptr=result.ptrw();
    for (int i=0;i<count;i++) ptr[i]=correction[i];
    return result;
}
}
