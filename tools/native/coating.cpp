#include "coating.hpp"
#include <godot_cpp/classes/image.hpp>
#include <godot_cpp/classes/rendering_server.hpp>
#include <cstring>

namespace viscera {
namespace {
constexpr float TAU_F=6.28318530718f;
constexpr float PIXEL=.008f;
float grain(int x,int y) {
    uint32_t v=uint32_t(x)*73856093u ^ uint32_t(y)*19349663u;
    return float((v^(v>>9))&255)/255.f;
}
}

void Coating::Chart::add(int k,float amount) {
    if (k<0) return;
    Cell &c=grid[k];
    if (!c.active) {
        active.push_back(k);
        c.active=true;
    }
    c.change+=amount;
}
int Coating::Chart::address(int i,int j) const {
    if (curved) i=(i+width)%width;
    if (i<0 || j<0 || i>=width || j>=height) return -1;
    if (disc) {
        const float x=(i+.5f)*2.f/width-1.f, y=(j+.5f)*2.f/height-1.f;
        if (x*x+y*y>1.f) return -1;
    }
    return i+j*width;
}
Vector3 Coating::Chart::surface(int i,int j) const {
    const Vector3 x=curved?normals[i]*dx*(float(width)/TAU_F):u*((i+.5f-width*.5f)*dx);
    return center+x+v*((j+.5f-height*.5f)*dy);
}

Coating::Coating(const Vector3 &radii,bool cylinder):half(radii),round(cylinder) {
    for (int id=0;id<6;id++) {
        Chart &c=charts[id];
        int axis=id/2;
        c.curved=round && id==0;
        c.disc=round && axis==1;
        if (round && !c.curved && !c.disc) continue;
        c.n[axis]=(id&1)?-1.f:1.f;
        c.u[axis==0?2:0]=1.f;
        c.v[axis==1?2:1]=1.f;
        c.center=c.curved?Vector3():c.n*half[axis];
        const float len=c.curved?TAU_F*half.x:2.f*c.u.dot(half);
        const float rise=2.f*c.v.dot(half);
        c.width=std::clamp(int(std::ceil(len/PIXEL)),3,320);
        c.height=std::clamp(int(std::ceil(rise/PIXEL)),3,320);
        c.dx=len/c.width;
        c.dy=rise/c.height;
        c.row=height+1;
        c.ml_per_mm=c.dx*c.dy*1000.f;
        c.grid.resize(c.width*c.height);
        height+=c.height+2;
        width=std::max(width,c.width+2);
        if (c.curved) for (int i=0;i<c.width;++i) {
            float angle=TAU_F*((i+.5f)/c.width-.5f);
            c.normals.emplace_back(std::cos(angle),0,std::sin(angle));
        }
    }
}

int Coating::face(const Vector3 &n) const {
    if (round) return std::abs(n.y)>.707f?(n.y>=0?2:3):0;
    int axis=n.abs().max_axis_index();
    return axis*2+(n[axis]<0);
}

void Coating::stain(const Vector3 &p,const Vector3 &n,const Vector3 &incident,float ml) {
    Chart &c=charts[face(n)];
    float x=c.curved?(std::atan2(p.z,p.x)/TAU_F+.5f)*c.width:p.dot(c.u)/c.dx+c.width*.5f;
    float y=p.dot(c.v)/c.dy+c.height*.5f;
    const Vector3 planar=incident.slide(n);
    const float speed=planar.length();
    const float w=std::clamp(.004f+.0096f*std::sqrt(ml),.004f,.055f);
    const float l=w*(1.f+std::min(speed*.185f,1.56f));
    const Vector3 u=c.curved?Vector3(-n.z,0,n.x):c.u;
    const float dx=speed>.001f?planar.dot(u)/speed:1.f,dy=speed>.001f?planar.dot(c.v)/speed:0.f;
    float total=0;
    std::vector<std::pair<int,float>> splat;
    const int rx=std::min(c.width,int(l/c.dx)+2);
    const int ry=std::min(c.height,int(l/c.dy)+2);
    for (int j=int(y)-ry;j<=int(y)+ry;++j) for (int i=int(x)-rx;i<=int(x)+rx;++i) {
        int k=c.address(i,j);
        if (k<0) continue;
        const float a=(i+.5f-x)*c.dx, b=(j+.5f-y)*c.dy;
        const float s=(a*dx+b*dy)/l,t=(b*dx-a*dy)/w;
        float value=.85f-s*s-t*t+grain(i,j)*.32f;
        if (value<=0) continue;
        total+=value;
        splat.emplace_back(k,value);
    }
    if (splat.empty()) {
        // At a rim, move the deposit to the nearest wetted texel.
        int i=std::clamp(int(x),0,c.width-1),j=std::clamp(int(y),0,c.height-1);
        while (c.address(i,j)<0) {
            if (i!=c.width/2) i+=(i<c.width/2)?1:-1;
            if (j!=c.height/2) j+=(j<c.height/2)?1:-1;
        }
        c.add(c.address(i,j),ml);
    } else for (auto [k,f]:splat) c.add(k,ml*f/total);
    dirty=true;
    idle=0;
}

void Coating::runoff(int id,int k,const Vector3 &q,const Vector3 &n,float amount) {
    // Surface tension collects a small hanging bead before it detaches.
    int bin=id*8+(k&7);
    Bead &b=edges[bin];
    b.amount+=amount;
    b.point=q;
    b.normal=n;
}

// Transfers depend on the old film only. New splashes add to change,
// never to wet. Solve the previous depths during the flight step, then
// commit in the same order as the scalar solver (splashes before flow).
void Coating::prepare(const Vector3 &down) {
    if (idle>16.f || prepared) return;
    prepared=true;
    for (int id=0;id<6;++id) {
        Chart &c=charts[id];
        if (c.active.empty()) continue;
        const int count=int(c.active.size());
        const float fall=down.dot(c.v);
        for (int a=0;a<count;++a) {
            int k=c.active[a];
            Cell &p=c.grid[k];
            const float depth=p.wet/c.ml_per_mm;
            if (depth<.047f) continue;
            const int i=k%c.width,j=k/c.width;
            const Vector3 n=c.normal(i);
            const Vector3 u=c.curved?Vector3(-n.z,0,n.x):c.u;
            const float pull=down.dot(n);
            const float run=down.dot(u);
            const float pin=.036f+grain(i,j)*.057f;
            float remaining=p.wet;
            if (pull>.42f && depth>.205f) {
                const float f=std::min(remaining*.72f,(depth-.205f)*c.ml_per_mm*.677f*pull);
                remaining-=f;
                runoff(id,k,c.surface(i,j),n,f);
            }
            for (int dir=0;dir<4;++dir) {
                int dx=(dir==0)-(dir==1),dy=(dir==2)-(dir==3);
                const float slope=run*dx+fall*dy;
                // A dry neighbour gives the greatest possible drive.
                if (depth*.081f+depth*.542f*slope-pin<.003f) continue;
                const int to=c.address(i+dx,j+dy);
                const float other=to<0?0:c.grid[to].wet/c.ml_per_mm;
                float f=std::max(.0f,(depth-other)*.081f+depth*.542f*slope-pin);
                if (f<.003f) continue;
                float flux=std::min(remaining,std::min(p.wet*.58f,c.ml_per_mm*f));
                if (flux<=0) continue;
                remaining-=flux;
                if (to>=0) c.flow.push_back({to,flux});
                else {
                    Vector3 over=(u*dx+c.v*dy);
                    Vector3 edge=c.surface(i,j)+over*((dx?c.dx:c.dy)*.56f);
                    runoff(id,k,edge,(over+n*.36f).normalized(),flux);
                }
            }
            if (remaining!=p.wet) c.flow.push_back({k,remaining-p.wet});
        }
    }
}

void Coating::advance(const Vector3 &down,float dt,std::vector<Release> &out) {
    if (idle>16.f) return;
    if (!prepared) prepare(down);
    prepared=false;
    idle+=dt;
    ++tick;
    for (Chart &c:charts) {
        if (c.active.empty()) continue;
        dirty|=!c.flow.empty();
        for (const auto &f:c.flow) c.add(f.target,f.amount);
        c.flow.clear();
        for (int k:c.active) {
            Cell &p=c.grid[k];
            p.wet=std::max(.0f,p.wet+p.change);
            p.change=0;
            const float dry=std::min(p.wet,(round?.0024f:.0046f)*p.wet+c.ml_per_mm*.0012f);
            p.fixed+=dry;
            p.wet-=dry;
        }
    }
    if ((tick&7)==0) dirty=true;
    for (Bead &b:edges) {
        if (b.amount>=.12f || (idle>1.8f && b.amount>.018f)) {
            out.push_back({b.point,b.normal,b.amount});
            b.amount=0;
        }
    }
}

void Coating::encode() {
    bool changed=pixels.is_empty();
    if (changed) {
        pixels.resize(width*height*2);
        pixels.fill(0);
    }
    uint8_t *out=pixels.ptrw();
    for (int id=0;id<6;++id) {
        const Chart &c=charts[id];
        if (!c.width) continue;
        // A chart can cover a whole pipe even if a single drop touched it.
        // Match the sampling gutter at its seam, including wrap-around.
        for (int k:c.active) {
            int j=k/c.width,i=k%c.width;
            const Cell &p=c.grid[k];
            uint8_t a=uint8_t(std::clamp((p.wet+p.fixed)*828.f/c.ml_per_mm,0.f,255.f));
            uint8_t b=uint8_t(std::clamp(p.wet*355.f/c.ml_per_mm,0.f,255.f));
            auto store=[&](int x){
                int dst=2*((c.row+j)*width+x+1);
                changed|=(a!=out[dst])|(b!=out[dst+1]);
                out[dst]=a; out[dst+1]=b;
            };
            store(i);
            if (i==0) store(c.curved?c.width:-1);
            if (i==c.width-1) store(c.curved?-1:c.width);
        }
        for (int i=0;i<2;++i) {
            int row=c.row+(i?c.height:-1),src=row+(i?-1:1);
            std::copy_n(out+2*width*src,2*width,out+2*width*row);
        }
    }
    dirty=false;
    pending|=changed;
}

void Coating::upload() {
    pending=false;
    godot::RenderingServer::get_singleton()->texture_2d_update(destination,
        godot::Image::create_from_data(width,height,false,godot::Image::FORMAT_RG8,pixels),0);
}

Dictionary Coating::collect(int surface) {
    pending=false;
    godot::PackedVector4Array rects;
    rects.resize(6);
    for (int id=0;id<6;++id) {
        const Chart &c=charts[id];
        if (!c.width) continue;
        rects.set(id,godot::Vector4(1.f/width,float(c.row)/height,float(c.width)/width,float(c.height)/height));
    }
    Dictionary data;
    data["shape"]=surface;
    data["rects"]=rects;
    data["half_size"]=half;
    data["data"]=pixels;
    data["width"]=width;
    data["height"]=height;
    return data;
}

double Coating::stored() const {
    double total=0;
    for (const Chart &c:charts) for (int k:c.active) {
        const Cell &p=c.grid[k];
        total+=p.wet+p.change+p.fixed;
    }
    for (const Bead &b:edges) total+=b.amount;
    return total;
}
}
