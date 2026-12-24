#include "wounds.hpp"
#include <algorithm>
#include <cstring>

namespace viscera {
// Eye and two independently rotating lids share one angular chart in
// cranium space. Store an optical thickness, not another source of liquid.
// The volume and runoff of the incoming stream stay in the skin solver.
void WoundMesh::set_globes(const PackedVector4Array &spheres) {
    for (int i=0;i<2;++i) {
        auto &g=globe[i];
        g=Cornea{};
        if (spheres.size()!=2) continue;
        auto v=spheres[i];
        if (!v.is_finite() || v.w<.001f) continue;
        g.center={v.x,v.y,v.z}; g.radius=v.w;
    }
    tearfilm.clear(); eye_stain.clear(); wet_lens.clear();
    orbital_dirty=false;
    squint=0;
}

void WoundMesh::orbital_contact(Vector3 p,float radius,float strength,float depth) {
    int side=int(p.x>0);
    auto &g=globe[side];
    if (g.radius==0 || (eyes&(1<<side))) return;
    Vector3 delta=p-g.center;
    float span=g.radius+radius+.035f;
    if (delta.z<-.011f || delta.length_squared()>span*span) return;
    float len=delta.length();
    if (len<g.radius*.48f) return;
    auto n=delta/len;
    float gap=std::max(0.f,len-g.radius-.012f-radius);
    float wet=std::clamp(strength*(1.f-gap/.023f),0.f,1.f);
    if (wet<.05f) return;
    float width=std::clamp(radius/g.radius,.039f,.365f);
    // Fine, isolated spray stays put. A flowing film traps a bead on
    // the free margin of the lid before it can run down the globe.
    coat_globe(side,n,width*.71f,wet*(.34f+.304f*std::min(1.f,depth*.001f)));
    ++g.contacts;
    float pressure=wet*(.21f+std::min(.79f,width*2.7f+depth*.0008f));
    if (pressure>g.pressure && n.y>-.51f) {
        g.source=n;
        g.span=width;
        g.pressure=pressure;
    }
}

void WoundMesh::coat_globe(int side,Vector3 n,float radius,float load) {
    constexpr float scale=IRIS/3.42f;
    if (n.z<-.15f) return;
    if (tearfilm.empty()) {
        tearfilm.resize(2*IRIS*IRIS);
        eye_stain.resize(tearfilm.size());
    }
    float dist=std::sqrt(n.x*n.x+n.y*n.y);
    float arc=dist<.0001f?1.f:std::atan2(dist,n.z)/dist;
    float cx=.5f*IRIS+scale*n.x*arc,cy=.5f*IRIS-scale*n.y*arc;
    float r=std::max(1.13f,radius*scale);
    float inv=1.f/r;
    int x0=std::max(0,int(cx-r)),x1=std::min(IRIS-1,int(cx+r));
    int y0=std::max(0,int(cy-r)),y1=std::min(IRIS-1,int(cy+r));
    for (int y=y0;y<=y1;++y) for (int x=x0;x<=x1;++x) {
        float a=(x+.5f-cx)*inv,b=(y+.5f-cy)*inv;
        float w=1.f-a*a-b*b;
        if (w<=0.f) continue;
        int k=(2*y+side)*IRIS+x;
        int value=int(std::min(1.f,load*w*(1.15f-.17f*w))*255.f);
        if (value>0 && tearfilm[k]==eye_stain[k]) wet_lens.push_back(k);
        eye_stain[k]=std::max(eye_stain[k],uint8_t(value*(.19f+.168f*w)));
        if (value>tearfilm[k]) {
            tearfilm[k]=uint8_t(value);
            orbital_dirty=true;
        }
    }
}

PackedByteArray WoundMesh::wash_eyes(Vector3 down,float blink,float dt) {
    PackedByteArray data;
    if (dt<=0.f || !down.is_finite() || !std::isfinite(blink)) return data;
    down=down.normalized();
    float shut=std::clamp(blink-squint,-.28f,.28f);
    squint=blink;
    // The mobile layer drains off, leaving a translucent film. Only visit
    // texels with moving fluid. Distant gaze changes require no upload.
    float fade=std::exp(-dt*(3.46f+.74f*blink));
    for (size_t j=0;j<wet_lens.size();) {
        int k=wet_lens[j];
        int delta=int(tearfilm[k])-eye_stain[k];
        if (delta>0) {
            tearfilm[k]=uint8_t(eye_stain[k]+int(delta*fade));
            orbital_dirty=true;
        }
        if (tearfilm[k]==eye_stain[k]) {
            wet_lens[j]=wet_lens.back();
            wet_lens.pop_back();
        } else ++j;
    }
    for (int side=0;side<2;++side) {
        auto &g=globe[side];
        if (eyes&(1<<side)) {
            if (g.contacts && !tearfilm.empty()) {
                for (int y=0;y<IRIS;++y) {
                    std::memset(tearfilm.data()+(2*y+side)*IRIS,0,IRIS);
                    std::memset(eye_stain.data()+(2*y+side)*IRIS,0,IRIS);
                }
                orbital_dirty=true;
            }
            g=Cornea{};
            continue;
        }
        g.cooldown-=dt;
        if (g.pressure>.235f && g.cooldown<=0.f && g.drops.size()<18) {
            Bead drop;
            drop.n=g.source;
            drop.width=.033f+.384f*g.span+.027f*g.pressure;
            drop.load=.555f+.54f*g.pressure;
            drop.phase=g.spilled*2.39996f+side*1.013f;
            g.drops.push_back(drop);
            ++g.spilled;
            g.cooldown=.187f-.105f*g.pressure;
        }
        g.pressure=0;
        for (auto &drop:g.drops) {
            int steps=std::clamp(int(std::ceil(dt*220)),1,20);
            for (int i=0;i<steps;++i) {
                auto n=drop.n;
                Vector3 down_slope=down-n*down.dot(n);
                Vector3 cross=n.cross(down);
                float friction=std::clamp(drop.age*14.f,.19f,1.f);
                float slip=friction*(1.71f+2.67f*drop.load+1.6f*drop.width);
                float edge=.695f-.765f*blink+.126f*n.x;
                float swept=std::max(0.f,1.f-std::abs(n.y-edge)/.31f);
                float meander=.482f*std::sin(drop.phase)+.368f*std::sin(drop.phase*5.f+drop.age*35.7f);
                auto step=(down_slope*slip+cross*meander)*(dt/steps);
                step.y-=swept*shut*.697f/steps;
                drop.n=(n+step).normalized();
                drop.age+=dt/steps;
                float radius=drop.width*(.94f+.123f*std::cos(drop.age*22.f+drop.phase)+.39f*blink*swept);
                coat_globe(side,drop.n,radius,drop.load);
                float tail=drop.phase+drop.age*11.f;
                if (std::cos(tail)>.11f)
                    coat_globe(side,(drop.n+cross*(radius*(1.f+.26f*std::sin(tail)))).normalized(),radius*.41f,drop.load*.683f);
                if (drop.n.dot(down)>.59f || drop.n.z<-.041f || drop.age>1.16f) {
                    drop.age=2.f;
                    break;
                }
            }
        }
        g.drops.erase(std::remove_if(g.drops.begin(),g.drops.end(),
            [](const Bead &b){return b.age>1.16f;}),g.drops.end());
    }
    if (orbital_dirty) {
        data.resize(int(tearfilm.size()));
        std::memcpy(data.ptrw(),tearfilm.data(),tearfilm.size());
        orbital_dirty=false;
    }
    return data;
}

Dictionary WoundMesh::eye_stats(int side) const {
    Dictionary d;
    if (side<0 || side>1) return d;
    auto &g=globe[side];
    int field=0,center=0,lower=0;
    if (!tearfilm.empty()) {
        for (int y=0;y<IRIS;y++) for (int x=0;x<IRIS;x++) {
            if (tearfilm[(2*y+side)*IRIS+x]<40) continue;
            float a=(x+.5f-IRIS*.5f)*(3.42f/IRIS),b=(y+.5f-IRIS*.5f)*(3.42f/IRIS);
            field++;
            if (a*a+b*b<.36f*.36f) center++;
            if (b>.186f && b<.36f && std::abs(a)<.71f) lower++;
        }
    }
    d["width"]=IRIS; d["contacts"]=g.contacts; d["runs"]=g.spilled;
    d["wet"]=field; d["central"]=center; d["lower"]=lower; d["origin"]=g.center;
    d["active"]=int(g.drops.size());
    return d;
}
} // namespace viscera
