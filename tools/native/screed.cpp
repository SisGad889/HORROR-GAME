#include "screed.hpp"
#include <godot_cpp/core/class_db.hpp>
#include <algorithm>
#include <godot_cpp/templates/hash_map.hpp>
#include <godot_cpp/templates/hash_set.hpp>
namespace viscera {
void ScreedBed::_bind_methods() {
    ClassDB::bind_method(D_METHOD("setup","image","floor"),&ScreedBed::setup);
    ClassDB::bind_method(D_METHOD("grate","point","turn","end","margin"),&ScreedBed::grate);
    ClassDB::bind_method(D_METHOD("wet_hits","events","floor_ids","level","turn","end"),&ScreedBed::wet_hits);
    ClassDB::bind_method(D_METHOD("depth","point","level","turn","end"),&ScreedBed::depth);
}

void ScreedBed::setup(const Ref<Image> &image,const Array &floor) {
    slabs.clear();
    for (int i=0;i<floor.size();++i) slabs.push_back(floor[i]);
    erosion=image;
    if (erosion.is_null()) return;
    width=image->get_width();
    height=image->get_height();
    channels=0;
    switch (image->get_format()) {
        case Image::FORMAT_RG8: channels=2; break;
        case Image::FORMAT_RGB8: channels=3; break;
        case Image::FORMAT_RGBA8: channels=4; break;
        default: break;
    }
    pixels=channels?image->get_data():PackedByteArray();
}

Color ScreedBed::sample(Vector2 uv) const {
    const auto xy=uv*Vector2(width,height)-Vector2(.5,.5);
    const auto base=xy.floor();
    auto wrap=[](int x,int span) { int r=x%span; return r<0?r+span:r; };
    int x=wrap(int(base.x),width),y=wrap(int(base.y),height);
    int nx=(x+1)%width,ny=(y+1)%height;
    auto read=[&](int i,int j) {
        if (!channels) return erosion->get_pixel(i,j);
        const uint8_t *p=pixels.ptr()+(j*width+i)*channels;
        return Color(p[0]/255.f,p[1]/255.f,0.f);
    };
    Color a=read(x,y).lerp(read(nx,y),xy.x-base.x);
    Color b=read(x,ny).lerp(read(nx,ny),xy.x-base.x);
    return a.lerp(b,xy.y-base.y);
}

bool ScreedBed::grate(Vector3 p,double turn,double end,double margin) const {
    if (std::abs(p.y)>.06) return false;
    if (std::abs(p.x)<.124+margin && p.z<turn+.116+margin) return true;
    if (std::abs(p.z-turn)<.124+margin && p.x>.121-margin && p.x<=end+margin) return true;
    const double r=.41+margin;
    return std::max(std::abs(p.x+.69),std::abs(p.z+12.1))<r ||
           std::max(std::abs(p.x-.65),std::abs(p.z-5.3))<r ||
           std::max(std::abs(p.x-15.),std::abs(p.z-turn-.68))<r;
}

// Keep the strongest physical contact in each patch, in first-impact
// order. A centroid between two splashes could fall on a dry stone.
PackedInt32Array ScreedBed::wet_hits(const PackedVector3Array &events,const PackedInt32Array &floors,
                                     double level,double turn,double end) const {
    HashMap<Vector2i,int> patches;
    HashSet<Vector2i> dry;
    PackedInt32Array selected;
    const auto *v=events.ptr();
    auto momentum=[&](int i) { return double(v[i+1].x)*v[i+1].y; };
    for (int i=0;i+1<events.size();i+=2) {
        const Vector3 p=v[i];
        if (!p.is_finite() || std::abs(p.y)>.018 || !floors.has(int(v[i+1].z))) continue;
        Vector2i patch(int(std::floor(p.x*6.)),int(std::floor(p.z*6.)));
        int *slot=patches.getptr(patch);
        if (slot && momentum(selected[*slot])>=momentum(i)) continue;
        // The small dry cache cannot cross the edge of a grate or a thin film.
        Vector2i cell(int(std::floor(p.x*250.)),int(std::floor(p.z*250.)));
        if (dry.has(cell) || grate(p,turn,end,0.)) continue;
        double d=depth(Vector2(p.x,p.z),level,turn,end);
        if (d>=.012) {
            if (slot) selected.set(*slot,i);
            else { patches.insert(patch,selected.size()); selected.push_back(i); }
        } else if (d<-.018 && d>-.5) dry.insert(cell);
    }
    return selected;
}

// Same bilinear samples, tiling and world-space channels as the screed
// material. Only the contact centre determines if a splash reaches water.
double ScreedBed::depth(Vector2 p,double level,double turn,double end) const {
    if (!width || !height || !p.is_finite()) return -.5;
    bool inside=false;
    for (const Rect2 &slab:slabs) if (slab.has_point(p)) { inside=true; break; }
    if (!inside) return -.5;
    double drain=std::min(Vector2(p.x,std::max(p.y-turn,0.)).length(),
        Vector2(p.x-std::clamp(double(p.x),0.,end),p.y-turn).length());
    Vector2 uv=p/3.38f;
    double broad=sample(Vector2(.63*uv.x-.36*uv.y,.36*uv.x+.63*uv.y)+Vector2(.90,.85)).r;
    double macro=sample(uv*.483f+Vector2(.63,.98)).r;
    auto scab=sample(uv);
    double chips=sample(uv*4.73f+Vector2(.91,.18)).r;
    double shoulder=1.-Math::smoothstep(.39,1.83,drain);
    double settle=.141*Math::smoothstep(.43,1.28,drain)*Math::smoothstep(.49,.738,double(sample(p*.155f).r));
    return level+settle-(.42*broad+.23*macro+.137*scab.r+.142*scab.g+.071*chips+.061-.191*shoulder);
}
}
