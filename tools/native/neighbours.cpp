#include "fluid.hpp"
#if defined(__SSE2__) && !defined(REAL_T_IS_DOUBLE)
#include <emmintrin.h>

namespace viscera {
void BloodField::packed_pairs(float dt,std::vector<Particle> &drops,int &checks,int &links) {
    // Count first, then insert at the front of a compact bucket. The
    // order of pairs remains z/y/x and newest-to-oldest within a cell.
    // The four lanes only share arithmetic, never accumulation order.
    int n=int(drops.size());
    ranges.resize(HASH_SIZE);
    change.resize(n);
    std::fill(buckets.begin(),buckets.end(),0);
    for (auto &p:drops) {
        auto c=(p.predicted/KERNEL).floor();
        int id=hash(int(c.x),int(c.y),int(c.z));
        p.next=id;
        ++buckets[id];
    }
    int start=0;
    for (int j=0;j<HASH_SIZE;++j) {
        start+=(buckets[j]+3)&~3;
        ranges[j]={start,start};
    }
    packed.resize(start/4);
    const auto zero=_mm_setzero_ps(),one=_mm_set1_ps(1.f);
    auto scalar=[](float v) {return _mm_set1_ps(v);};
    auto vec=[](const float *a){return Vector3(a[0],a[1],a[2]);};
    for (int k=0;k<n;++k) {
        _mm_store_ps(change[k].compression,zero);
        _mm_store_ps(change[k].shear,zero);
    }
    const auto h=scalar(std::min(dt*120.f,1.f));
    const auto inviscid=scalar(viscosity);
    const auto cohesion_scale=scalar(cohesion);
    auto select=[](__m128 test,__m128 yes,__m128 no) {
        return _mm_or_ps(_mm_and_ps(test,yes),_mm_andnot_ps(test,no));
    };
    for (int i=0;i<n;++i) {
        const auto &p=drops[i];
        const auto px=scalar(p.predicted.x),py=scalar(p.predicted.y),pz=scalar(p.predicted.z);
        const auto ax=scalar(p.v.x),ay=scalar(p.v.y),az=scalar(p.v.z);
        const auto phase=_mm_set1_epi32(p.phase());
        auto compress=_mm_load_ps(change[i].compression);
        auto shear=_mm_load_ps(change[i].shear);
        for (int z=-1;z<=1;++z) for (int y=-1;y<=1;++y) for (int x=-1;x<=1;++x) {
            auto bucket=ranges[(p.next+hash(x,y,z))&(HASH_SIZE-1)];
            int count=bucket.end-bucket.begin;
            if (!count) continue;
            checks+=count;
            // The first group can be partial. Buckets end on a four-lane
            // boundary so subsequent reads never cross into the next cell.
            for (int j=bucket.begin&~3;j<bucket.end;j+=4) {
                const Sample4 &cell=packed[j/4];
                auto a=_mm_load_ps(cell.x),b=_mm_load_ps(cell.y);
                auto c=_mm_load_ps(cell.z),r=_mm_load_ps(cell.radius);
                auto dx=_mm_sub_ps(px,a),dy=_mm_sub_ps(py,b),dz=_mm_sub_ps(pz,c);
                auto r2=_mm_add_ps(_mm_add_ps(_mm_mul_ps(dx,dx),_mm_mul_ps(dy,dy)),_mm_mul_ps(dz,dz));
                auto mask=_mm_and_ps(_mm_cmplt_ps(r2,scalar(KERNEL*KERNEL)),_mm_cmpge_ps(r2,scalar(1.e-10f)));
                int active=15<<std::max(0,bucket.begin-j);
                if (!(_mm_movemask_ps(mask)&active)) continue;
                auto d=_mm_sqrt_ps(r2);
                auto contact=_mm_add_ps(scalar(p.radius),r);
                auto goal=_mm_mul_ps(contact,scalar(.872f));
                auto pair=_mm_or_si128(phase,_mm_load_si128(reinterpret_cast<const __m128i *>(cell.phase)));
                auto free_drop=_mm_castsi128_ps(_mm_cmpgt_epi32(pair,_mm_setzero_si128()));
                mask=_mm_and_ps(mask,_mm_cmple_ps(d,select(free_drop,contact,_mm_mul_ps(goal,scalar(2.9f)))));
                int bits=_mm_movemask_ps(mask)&active;
                if (!bits) continue;
                links+=__builtin_popcount(unsigned(bits));
                auto core=_mm_castsi128_ps(_mm_cmplt_epi32(pair,_mm_setzero_si128()));
                auto q=_mm_sub_ps(one,_mm_div_ps(d,select(free_drop,contact,scalar(KERNEL))));
                auto tension=_mm_mul_ps(select(core,scalar(.061f),scalar(.127f)),cohesion_scale);
                auto stiffness=select(_mm_cmplt_ps(d,goal),scalar(.3f),tension);
                auto push=_mm_mul_ps(_mm_mul_ps(_mm_mul_ps(_mm_sub_ps(goal,d),stiffness),q),h);
                auto f=_mm_div_ps(push,select(mask,d,one));
                auto vx=_mm_load_ps(cell.vx),vy=_mm_load_ps(cell.vy);
                auto vz=_mm_load_ps(cell.vz),mass=_mm_load_ps(cell.volume);
                auto wb=_mm_div_ps(mass,_mm_add_ps(scalar(p.ml),mass));
                auto wa=_mm_sub_ps(one,wb);
                auto drag=_mm_mul_ps(_mm_mul_ps(_mm_mul_ps(_mm_mul_ps(inviscid,q),q),h),select(core,scalar(.337f),one));
                dx=_mm_mul_ps(dx,f); dy=_mm_mul_ps(dy,f); dz=_mm_mul_ps(dz,f);
                vx=_mm_mul_ps(_mm_sub_ps(vx,ax),drag);
                vy=_mm_mul_ps(_mm_sub_ps(vy,ay),drag);
                vz=_mm_mul_ps(_mm_sub_ps(vz,az),drag);
                auto dummy=zero,other=zero;
                _MM_TRANSPOSE4_PS(dx,dy,dz,dummy);
                _MM_TRANSPOSE4_PS(vx,vy,vz,other);
                auto apply=[&](int k,__m128 force,__m128 viscous,__m128 w1,__m128 w2) {
                    if (!(bits&(1<<k))) return;
                    auto &o=change[cell.index[k]];
                    compress=_mm_add_ps(compress,_mm_mul_ps(force,w1));
                    shear=_mm_add_ps(shear,_mm_mul_ps(viscous,w1));
                    _mm_store_ps(o.compression,_mm_sub_ps(_mm_load_ps(o.compression),_mm_mul_ps(force,w2)));
                    _mm_store_ps(o.shear,_mm_sub_ps(_mm_load_ps(o.shear),_mm_mul_ps(viscous,w2)));
                };
                apply(0,dx,vx,_mm_shuffle_ps(wb,wb,0),_mm_shuffle_ps(wa,wa,0));
                apply(1,dy,vy,_mm_shuffle_ps(wb,wb,85),_mm_shuffle_ps(wa,wa,85));
                apply(2,dz,vz,_mm_shuffle_ps(wb,wb,170),_mm_shuffle_ps(wa,wa,170));
                apply(3,dummy,other,_mm_shuffle_ps(wb,wb,255),_mm_shuffle_ps(wa,wa,255));
            }
        }
        int address=--ranges[p.next].begin;
        auto &slot=packed[address/4];
        int k=address&3;
        slot.index[k]=i;
        slot.phase[k]=p.phase();
        slot.x[k]=p.predicted.x; slot.y[k]=p.predicted.y; slot.z[k]=p.predicted.z;
        slot.vx[k]=p.v.x; slot.vy[k]=p.v.y; slot.vz[k]=p.v.z;
        slot.radius[k]=p.radius; slot.volume[k]=p.ml;
        _mm_store_ps(change[i].compression,compress);
        _mm_store_ps(change[i].shear,shear);
    }
    for (int i=0;i<n;++i) {
        drops[i].correction=vec(change[i].compression);
        drops[i].shear=vec(change[i].shear);
    }
}
}
#endif
