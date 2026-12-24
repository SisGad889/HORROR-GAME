#include "wounds.hpp"
#include <algorithm>
#include <cmath>

namespace viscera {
namespace {
constexpr Vector3 gravity(0,-9.81f,0);
float noise(uint32_t n) {
    n=(n^61u)^(n>>16);
    n*=9u; n^=n>>4; n*=0x27d4eb2du; n^=n>>15;
    return float(n)/4294967296.f;
}
}

// Divide incoming volume over the actual lower rim, recomputing which part
// of it is down as the head rolls. Speed is relative to that moving rim.
bool WoundMesh::feed(int id,float ml,float width,Vector3 frame_speed) {
    if (id<0 || id>=int(outlets.size()) || clamped[id] ||
        !std::isfinite(ml) || !std::isfinite(width) || ml<=0.f || !frame_speed.is_finite()) return false;
    auto &out=outlets[id];
    if (out.lip.empty()) return false;
    const auto &pin=pins[id];
    auto opening=frame(pin);
    Vector3 n=opening.basis.get_column(2);
    Vector3 across=Vector3(0,1,0).cross(n);
    if (across.length_squared()<.001f) across=opening.basis.get_column(0);
    across.normalize();
    width=std::clamp(width,.01f,.16f);
    int lanes=std::clamp(int(ml/5.75f)+1,1,5);
    if (sheet.size()>215) lanes=std::min(lanes,2);
    float weights[5],total=0;
    for (int i=0;i<lanes;i++) {
        weights[i]=.716f+noise(id*673+out.tick*11+i)*.562f;
        total+=weights[i];
    }
    float distributed=0.f;
    float oscillation=std::sin(out.tick*.254f+id*3.71f)*.211f;
    std::vector<Vector3> rim;
    rim.reserve(out.lip.size());
    for (const auto &v:out.lip) rim.push_back(blend(v).xform(v.p));
    for (int i=0;i<lanes;i++) {
        uint32_t salt=id*7677u+out.tick*547u+31u*i;
        float offset=lanes==1?oscillation:2.f*(i+.33f+noise(salt+31)*.34f)/lanes-1.f;
        float lateral=offset+.36f*oscillation;
        Vector3 dst=opening.origin+across*(lateral*width)+Vector3(0,-width*.653f,0);
        float best=1.e6f;
        int k=0;
        for (int j=0;j<int(rim.size());++j) {
            Vector3 delta=rim[j]-dst;
            float cost=delta.length_squared()+delta.y*width*.79f;
            if (cost<best) {k=j;best=cost;}
        }
        Streamlet r;
        r.anchor=id;
        r.node=out.lip[k];
        r.lane=i;
        r.ml=(i==lanes-1)?ml-distributed:ml*weights[i]/total;
        distributed+=r.ml;
        float broad=std::min(1.f,.39f+width*6.45f);
        r.width=broad*std::clamp(.015f+.0131f*std::sqrt(r.ml),.014f,.056f);
        r.drift=lateral+.41f*(noise(salt+51)-.5f);
        r.slope=std::clamp(.48f+r.ml*.06f+.14f*noise(salt+7),.39f,1.37f);
        r.life=.968f+noise(salt+73)*.616f;
        // The liquid first spreads sideways along the edge, then accelerates
        // down the slope. Strong pressure widens the sheet instead of giving
        // it an outward jet velocity.
        Vector3 u=normal(r.node);
        r.velocity=(across*(r.drift*.733f)+Vector3(0,-.294f-.136f*noise(salt+67),0)).slide(u);
        r.last=rim[k];
        r.base_velocity=frame_speed.limit_length(5.f);
        if (sheet.size()>=296) {
            int best_id=0;
            float nearest=1.e10f;
            for (int j=0;j<int(sheet.size());++j) {
                const auto &p=sheet[j];
                float d=p.last.distance_squared_to(r.last)+p.clock*p.clock*.09f;
                if (d<nearest) {nearest=d;best_id=j;}
            }
            auto &near=sheet[best_id];
            if (nearest<.007f) {
                near.velocity=near.velocity.lerp(r.velocity,r.ml/(near.ml+r.ml));
                near.ml+=r.ml;
            } else shed(r,r.last+u*.012f,frame_speed+r.velocity);
        } else sheet.push_back(r);
    }
    out.tick++;
    fed+=ml;
    return true;
}

void WoundMesh::shed(const Streamlet &r,Vector3 p,Vector3 v) {
    runoff.push_back(p);
    runoff.push_back(v);
    runoff.push_back(Vector3(r.ml,float(r.anchor),float(r.lane)));
    drained+=r.ml;
}

PackedVector3Array WoundMesh::take_runoff() {
    auto result=runoff;
    runoff.clear();
    return result;
}

void WoundMesh::advance_sheet(float dt) {
    if (!active_texels.empty()) {
        for (int i:active_texels) depth_um[i]=0;
        active_texels.clear();
        painted=true;
    }
    for (int i=int(sheet.size())-1;i>=0;--i) {
        auto &r=sheet[i];
        Transform3D t=blend(r.node);
        auto p=t.xform(r.node.p);
        Vector3 u=normal(r.node,t.basis);
        Vector3 base=(p-r.last)/dt;
        if (r.clock<=0.f) base=r.base_velocity;
        auto dv=(base-r.base_velocity).limit_length(.47f);
        r.base_velocity=r.base_velocity.lerp(base.limit_length(7.5f),.524f);
        r.clock+=dt;
        Vector3 tangent=gravity.slide(u);
        float force=.611f+.29f*std::min(1.f,r.ml*.173f);
        r.velocity+=tangent*(dt*force)-dv.slide(u)*.284f;
        r.velocity+=tangent.cross(u)*(.216f*r.drift*dt);
        r.velocity=(r.velocity.slide(u)*std::exp(-dt*(4.016f+std::max(.0f,2.1f-r.ml)))).limit_length(r.slope);
        auto old=r.node;
        bool detached=t.basis.determinant()<.01f || r.clock>r.life || r.stalled>.169f;
        float overhang=.4f+noise(uint32_t(r.anchor*19+r.lane+7))*.369f;
        if (r.clock>.074f && u.y < -overhang && r.velocity.y>-.644f) detached=true;
        if (!detached) {
            auto step=t.basis.inverse().xform(r.velocity*dt).limit_length(.0336f);
            detached=!reroute(r,old.p+step,.0128f);
        }
        Vector3 pos=blend(r.node).xform(r.node.p);
        if (!detached) {
            // A fold may nearly close under a rolling neck. Do not teleport
            // fluid to the opposite face when skin weights diverge.
            Vector3 travel=pos-p;
            if (travel.length_squared()>.002704f || travel.y>.014f) detached=true;
            else if (travel.length_squared()<.00000324f) r.stalled+=dt;
            else r.stalled=std::max(.0f,r.stalled-dt*.42f);
        }
        // The lower bank of a tight furrow catches a film if it is
        // inside the moving meniscus. Probe along gravity in pose space,
        // never across an arbitrary UV or to a distant body part.
        if (detached && r.clock<r.life && r.width>.014f && t.basis.determinant()>.017f) {
            auto inv=t.basis.inverse();
            auto slide=r.velocity.slide(Vector3(0,1,0)).limit_length(.574f);
            float span=std::min(.081f,r.width*1.94f);
            for (float dy=.022f;dy<=span+.009f;dy+=.017f) {
                Vector3 seek=old.p+inv.xform(slide*(dy*.31f)+Vector3(0,-dy,0));
                r.node=old;
                r.node.n=Vector3();
                if (!reroute(r,seek,.015f+dy*.326f)) continue;
                auto land=blend(r.node).xform(r.node.p);
                auto d=land-p;
                auto normal_here=normal(r.node);
                if (d.y>-.011f || d.y<-span ||
                    Vector2(d.x,d.z).length_squared()>r.width*r.width*1.354f ||
                    normal_here.y<-.32f || normal_here.dot(u)<-.61f) continue;
                r.stalled=0;
                r.velocity=(r.velocity*.74f+Vector3(0,-std::sqrt(-d.y*9.81f),0)).slide(normal_here);
                detached=false;
                pos=land;
                break;
            }
        }
        if (detached) {
            shed(r,p+u*.0117f,r.base_velocity+r.velocity+u*.098f+Vector3(0,-.169f,0));
            sheet[i]=sheet.back();sheet.pop_back();
            continue;
        }
        r.last=pos;
        float drop=std::min(.999f,r.clock/r.life);
        float radius=r.width*(1.f-.274f*drop)*(.975f+.091f*std::sin(r.clock*18.31f+4.4f*r.drift));
        radius=std::max(.009f,radius);
        // Quartic footprint integrates to pi R^2 / 3. Millilitres per m²
        // equal micrometres of depth. Only a residual film stays behind.
        float depth=.95492966f*r.ml/(radius*radius);
        float remaining=r.ml;
        r.ml*=std::exp(-dt*.144f);
        coat_ml+=remaining-r.ml;
        float residue=std::clamp(.271f+.000045f*depth,.326f,.68f);
        // Splash across the adjacent dry ridge when a fast parcel lands.
        if (pos.distance_squared_to(p)>.000879f && (r.lane%2)==0 && r.ml>2.6f) {
            Vector3 bank=Vector3(0,1,0).cross(u).normalized();
            auto inv=t.basis.inverse();
            uint32_t salt=uint32_t(r.clock*56.f+r.anchor*61+r.lane*203);
            for (int j=0;j<3;++j) {
                auto side=bank*((j==0?-1.f:1.f)*(.033f+.111f*noise(salt+5*j)));
                auto toward=side+Vector3(0,-.141f*noise(salt+31*j+13),0);
                Run bead;
                if (reroute(bead,r.node.p+inv.xform(toward),.024f))
                    dab(bead.node.p,.0031f+.0096f*noise(salt+87*j+13),.816f);
            }
        }
        if (old.p.distance_squared_to(r.node.p)>.94f*radius*radius)
            dab(old.p.lerp(r.node.p,.5f),radius*.86f,residue,depth*.34f);
        dab(r.node.p,radius,residue,depth);
    }
}
}

