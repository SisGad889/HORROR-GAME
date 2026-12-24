#include "drum.hpp"
#include <godot_cpp/core/class_db.hpp>

namespace viscera {
void DrumShell::_bind_methods() {
    ClassDB::bind_method(D_METHOD("crush","at","normal","joules"),&DrumShell::crush);
    ClassDB::bind_method(D_METHOD("press","direction","fraction"),&DrumShell::press);
    ClassDB::bind_method(D_METHOD("reduction"),&DrumShell::reduction);
    ClassDB::bind_method(D_METHOD("load_axis"),&DrumShell::load_axis);
    ClassDB::bind_method(D_METHOD("bounds"),&DrumShell::bounds);
    ClassDB::bind_method(D_METHOD("chart_position","point"),&DrumShell::chart_position);
    ClassDB::bind_method(D_METHOD("material","point"),&DrumShell::material);
    ClassDB::bind_method(D_METHOD("support","direction"),&DrumShell::support);
    ClassDB::bind_method(D_METHOD("distance","local"),&DrumShell::distance);
    ClassDB::bind_method(D_METHOD("description"),&DrumShell::description);
    ClassDB::bind_method(D_METHOD("envelope"),&DrumShell::envelope);
    ClassDB::bind_method(D_METHOD("depth"),&DrumShell::depth);
    ClassDB::bind_method(D_METHOD("reshape","points","normals","tangents"),&DrumShell::reshape);
}

float DrumShell::crush(Vector3 p,Vector3 n,float energy) {
    if (energy<10.f || !std::isfinite(energy) || !p.is_finite() || !n.is_finite()) return 0.f;
    if (compression>0) p=chart_position(p);
    Vector3 radial(p.x,0,p.z);
    const float r=radial.length();
    // A hit on a rolled lip also presses on the side. The two stamped
    // ribs and the rolled lip have different plastic thresholds.
    const bool lid=std::abs(p.y)>.382f && (r<.18f || std::abs(n.y)>.884f);
    if (!lid && r<.04f) return 0.f;
    const bool rim=std::abs(p.y)>.391f && r>.214f;
    const bool rib=std::abs(std::abs(p.y)-.142f)<.024f;
    const float threshold=rim?19.5f:(rib?12.4f:8.3f);
    if (energy<=threshold) return 0.f;
    float dent=(rim?.093f:(lid?.105f:.152f))*(1.f-std::exp(-(energy-threshold)/99.f));
    if (dent<.008f) return 0.f;
    Vector3 direction=lid?Vector3(0,std::copysign(1.f,p.y),0):radial.normalized();
    if (lid) p.y=direction.y*H;
    else p=direction*R+Vector3(0,std::clamp(p.y,-H,H),0);
    int slot=-1;
    for (int i=0;i<count;i++) {
        const auto &f=folds[i];
        if (lid==f.lid && p.distance_squared_to(f.p)<.024f && direction.dot(f.n)>.83f) {
            slot=i;break;
        }
    }
    const float previous=slot<0?0:folds[slot].depth;
    const float cap=lid?.127f:.169f;
    if (previous>0) {
        // Work hardening. Equal small shocks do not progressively shrink
        // a resting drum into nothing.
        if (dent<previous*.482f) return 0;
        dent=std::min(cap,previous+std::max(.0f,dent-previous*.46f)*.749f);
        if (dent<previous+.006f) return 0;
    }
    if (slot<0) {
        if (count>=LIMIT) return 0;
        slot=count++;
    }
    auto &f=folds[slot];
    if (previous==0) {
        f.p=p; f.n=direction; f.lid=lid;
        f.across=lid?Vector3(.8746f,0,.4848f):Vector3(-f.n.z,0,f.n.x);
    }
    f.depth=dent;
    f.width=lid?.148f+dent*.49f:.161f+dent*.826f;
    f.length=lid?.147f+dent*.52f:.193f+dent*1.76f;
    damage=std::max(damage,dent);
    recalculate();
    return dent-previous;
}

float DrumShell::inset(const Vector3 &p,bool lid) const {
    float maximum=0;
    for (int i=0;i<count;++i) {
        const Fold &f=folds[i];
        if (f.lid!=lid) continue;
        const Vector3 v=p-f.p;
        if (v.dot(f.n)<(lid?-.19f:-.176f)) continue;
        float u=v.dot(f.across)/f.width;
        float h=(lid?v.dot(f.n.cross(f.across)):v.y)/f.length;
        if (std::abs(h)>1.29f || std::abs(u)>1.17f) continue;
        // A broad flat spot and two slanted pleats where the sheet folds
        // back towards the original circumference.
        float r2=u*u+h*h+.25f*u*h;
        float w=std::max(.0f,1.f-.81f*r2);
        if (w<=0.f) continue;
        float ridge=std::max(.0f,1.f-std::abs(h+.232f*u-.171f*u*u)*6.37f);
        float crease=std::max(.0f,1.f-std::abs(u-h*.39f)*8.34f);
        float crown=(.746f+.18f*ridge*ridge+.074f*crease*crease)*w*w*(1.71f-.71f*w);
        maximum=std::max(maximum,f.depth*crown);
    }
    return maximum;
}

// Progressive buckling about a load axis, with the original vertex and
// stain chart retained. Reversing this map recovers a point on the already
// dented sheet. End rings stay connected and the original lids survive.
bool DrumShell::press(Vector3 direction,float fraction) {
    if (!std::isfinite(fraction) || !direction.is_finite() || direction.length_squared()<.2f) return false;
    if (fraction<=compression || compression>=.861f) return false;
    if (compression==0) {
        direction.normalize();
        axis=std::abs(direction.y)>.707f ? Vector3(0,1,0) : Vector3(direction.x,0,direction.z).normalized();
    }
    compression=std::min(.861f,fraction);
    recalculate();
    return true;
}

Vector3 DrumShell::bounds() const {
    // Conservatively enclose the lobes outside the original radius.
    float limit=R*(1.f+(axis.y>.5f?.966f:.527f)*compression);
    return Vector3(limit,axis.y>.5f?H*(1.f-compression):H,limit);
}

float DrumShell::profile(float u, Vector3 transverse) const {
    if (axis.y<.5f) {
        // On its side the two lips turn oval. The midsection goes wide
        // and the pressed side leaves two long secondary creases.
        const float y=transverse.y/H;
        return 1.f+compression*(.386f+.063f*std::cos(10.3f*y+u)+.044f*std::sin(17.f*y-3.1f*u));
    }
    // A noncircular sequence of sloping creases between the two stiff
    // rolled seams. Only azimuth and height enter, so the inverse is exact.
    Vector3 t=transverse.normalized();
    const float lobes=(t.x*t.x-t.z*t.z)*t.x-2.f*t.x*t.z*t.z;
    const float dip=count?(t.x*folds[0].p.x+t.z*folds[0].p.z)/R:0.f;
    float skew=2.f*t.x*t.z;
    const float turn=(.726f-.535f*u)*lobes+(.954f*u+.411f)*skew+.84f*dip-.53f*t.z;
    const float wave=std::cos(10.51f*u+turn);
    const float fold=wave/(.407f+.593f*std::abs(wave));
    const float end=std::clamp((.972f-std::abs(u))*8.f,0.f,1.f);
    float flare=.282f-.062f*lobes+.051f*skew;
    return 1.f+compression*(.035f+.056f*dip+.062f*lobes+end*(.077f+flare*fold+.102f*skew+.049f*t.x));
}

Vector3 DrumShell::lean(float u) const {
    // The base bears against the slab. The cap slips away from the first
    // buckle. This shear depends only on height, so inversion is unique.
    if (axis.y<.5f || !count) return {};
    return Vector3(folds[0].p.x,0,folds[0].p.z)*(-.171f*compression*(1.f+u));
}

Vector3 DrumShell::fold(Vector3 q) const {
    if (compression<=0) return q;
    float h=axis.dot(q);
    Vector3 other=q-axis*h;
    float ratio=profile(h/(axis.y>.5f?H:R),other);
    Vector3 v=axis*(h*(1.f-compression))+other*ratio;
    if (axis.y<.5f) v.y=q.y;
    else v+=lean(h/H);
    return v;
}

Vector3 DrumShell::chart_position(Vector3 q) const {
    if (compression<=0) return q;
    float amount=axis.dot(q);
    float h=amount/(1.f-compression);
    Vector3 other=q-axis*amount-lean(h/H);
    Vector3 v=axis*h+other/profile(h/(axis.y>.5f?H:R),other);
    if (axis.y<.5f) v.y=q.y;
    return v;
}

Vector3 DrumShell::material(Vector3 q) const {
    if (!count) return fold(q);
    Vector3 radial(q.x,0,q.z);
    const float r=radial.length();
    Vector3 v=q;
    if (r>.00002f) {
        const Vector3 axis=radial/r;
        float dent=inset(axis*R+Vector3(0,q.y,0),false);
        if (dent>0) {
            float s=std::min(r/R,1.f);
            v-=axis*(dent*s);
        }
    }
    if (std::abs(q.y)>.19f) {
        const float side=std::copysign(1.f,q.y);
        float dent=inset(radial+Vector3(0,side*H,0),true);
        v.y-=side*dent*std::clamp((std::abs(q.y)-.19f)/(H-.19f),.0f,1.f);
    }
    return fold(v);
}

float DrumShell::distance(Vector3 p) const {
    return distance_within(p,1.e20f);
}

float DrumShell::distance_within(Vector3 p,float limit) const {
    p=chart_position(p);
    const Vector3 radial(p.x,0,p.z);
    float r=radial.length(),d=std::abs(p.y)-H;
    if (!yielded()) return std::max(r-R,d);
    float x=r-R;
    // In material space every dent is inward. Reject outside samples
    // before visiting folds, allowing for the maximum axial compression.
    float guard=limit+.000001f;
    if (axis.y>.5f) {
        if (x>guard || d*(1.f-compression)>guard) return guard;
    } else if (d>guard || x*(1.f-compression)>guard) return guard;
    if (r>.001f) x+=inset(radial*(R/r)+Vector3(0,p.y,0),false);
    if (d>-.173f) d+=inset(radial+Vector3(0,std::copysign(H,p.y),0),true);
    if (axis.y>.5f) d*=1.f-compression;
    else if (compression>0 && r>.0001f) {
        float a=radial.dot(axis)/r;
        x/=std::sqrt(std::max(.0f,1.f-a*a)+a*a/((1.f-compression)*(1.f-compression)));
    }
    return std::max(x,d);
}

Vector3 DrumShell::gradient(Vector3 p) const {
    Vector3 g;
    for (int i=0;i<3;i++) {
        Vector3 delta;delta[i]=.00129f;
        g[i]=distance(p+delta)-distance(p-delta);
    }
    return g.normalized();
}

void DrumShell::recalculate() {
    const int steps=compression>0?24:6;
    hull.resize((steps+1)*36);
    auto *out=hull.ptrw();
    for (int j=0;j<=steps;j++) {
        float y=-H+2*H*j/steps;
        for (int i=0;i<36;i++) {
            const float a=6.283185307f*i/36.f;
            const float r=(j==0 || j==steps)?.288f:(j*3==steps || j*3==steps*2?R:.28f);
            *out++=material(Vector3(r*std::cos(a),y,r*std::sin(a)));
        }
    }
}

Vector3 DrumShell::support(Vector3 n) const {
    if (!yielded()) {
        auto q=Vector3(n.x,0,n.z).normalized()*R;
        if (std::abs(n.y)>.001f) q.y=std::copysign(H,n.y);
        return q;
    }
    float score=-1.e6f;
    Vector3 best;
    const auto *v=hull.ptr();
    for (int i=0;i<hull.size();++i) if (v[i].dot(n)>score) {
        score=v[i].dot(n); best=v[i];
    }
    return best;
}

PackedVector4Array DrumShell::description() const {
    PackedVector4Array out;
    for (int i=0;i<count;i++) {
        const auto &f=folds[i];
        out.push_back(Vector4(f.p.x,f.p.y,f.p.z,f.depth));
        out.push_back(Vector4(f.n.x,f.n.y,f.n.z,f.width));
        out.push_back(Vector4(f.across.x,f.across.y,f.across.z,f.length));
    }
    return out;
}

Array DrumShell::reshape(const PackedVector3Array &points,const PackedVector3Array &normals,
                          const PackedFloat32Array &tangents) const {
    Array result;
    const int size=points.size();
    if (normals.size()!=size || tangents.size()!=4*size) return result;
    auto vertex=points, normal=normals;
    auto tangent=tangents;
    auto *v=vertex.ptrw();
    auto *n=normal.ptrw();
    auto *t=tangent.ptrw();
    for (int i=0;i<size;i++) {
        Vector3 p=v[i],a(t[4*i],t[4*i+1],t[4*i+2]),b=n[i].cross(a);
        v[i]=material(p);
        if (v[i].distance_squared_to(p)<.000000001f) continue;
        const float step=.00194f;
        auto u=(material(p+a*step)-material(p-a*step)).normalized();
        auto w=(material(p+b*step)-material(p-b*step)).normalized();
        if (u.cross(w).length_squared()<.001f) continue;
        n[i]=u.cross(w).normalized();
        for (int j=0;j<3;j++) t[4*i+j]=u[j];
    }
    result.push_back(vertex); result.push_back(normal); result.push_back(tangent);
    return result;
}
}
