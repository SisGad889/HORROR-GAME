#include "film.hpp"
#include "pages.hpp"
#include <godot_cpp/classes/image.hpp>
#include <godot_cpp/classes/rendering_server.hpp>
#include <cstring>

namespace viscera {
namespace {
float roughness(int x,int y) {
    // Short-range variations in the porosity of concrete.
    float p = float(x)*.324f + float(y)*.845f;
    return .5f + .29f*std::sin(p*3.13f + std::cos(y*.871f)) + .205f*std::sin(x*1.354f-y*.12f);
}
float spread_threshold(float grain,float mobility) {
    return .09f+.23f*grain+.69f*(1.f-mobility);
}
float downhill(float depth,float slope,float grain,float gravity) {
    float speed=.8f*gravity*depth+.072f*slope;
    return speed-(.048f+grain*.084f);
}
int tile_coordinate(int cell) {
    return cell>=0 ? cell/128 : (cell-127)/128;
}
}

void Film::clear() {
    encoded=false;
    planes.clear();
    tiles.clear();
    heads.fill(0);
    clock = accumulator = 0;
    retired_ml = 0;
    stepping = 0;
}

int Film::plane_id(const Vector3 &p,const Vector3 &normal) {
    const float h = normal.dot(p);
    for (size_t i=0;i<planes.size();++i) {
        const Plane &plane = planes[i];
        if (plane.n.dot(normal)>.99999f && std::abs(plane.offset-h)<.002f) return int(i);
    }
    const Vector3 u = std::abs(normal.y)>.86f
        ? Vector3(1,0,0).slide(normal).normalized()
        : Vector3(0,1,0).cross(normal).normalized();
    planes.push_back({u,normal.cross(u),normal,h});
    return int(planes.size())-1;
}

void Film::link_tile(int index) {
    Tile &a = *tiles[index];
    for (int k=0;k<int(tiles.size());++k) {
        Tile &b = *tiles[k];
        int x=b.x-a.x, y=b.y-a.y;
        if (a.plane!=b.plane || std::abs(x)>1 || std::abs(y)>1) continue;
        a.adjacent[4+y*3+x] = k;
        b.adjacent[4-y*3-x] = index;
        b.dirty = true;
    }
}

int Film::tile_id(int plane,int x,int y,bool allocate) {
    const int key=bucket(plane,x,y);
    for (int link=heads[key];link;link=next[link-1]) {
        const Tile &t=*tiles[link-1];
        if (t.x==x && t.y==y && t.plane==plane) return link-1;
    }
    if (!allocate) return -1;
    int index=int(tiles.size());
    if (index>=MAX_TILES) {
        if (stepping) return -1;
        // Eviction still observes the original time and slot ordering.
        int oldest=-1, floor=-1;
        for (int i=0;i<MAX_TILES;++i) {
            const Tile &t=*tiles[i];
            if (t.last>clock-.25f) continue;
            if (oldest<0 || t.last<tiles[oldest]->last) oldest=i;
            if (planes[t.plane].n.y>.69f && t.last<clock-1.6f && (floor<0 || t.last<tiles[floor]->last)) floor=i;
        }
        if (oldest<0) return -1;
        index=floor>=0?floor:oldest;
        const auto &previous=*tiles[index];
        int *link=&heads[bucket(previous.plane,previous.x,previous.y)];
        while (*link && *link!=index+1) link=&next[*link-1];
        if (*link) *link=next[index];
        retired_ml+=previous.volume();
        for (auto &tile:tiles)
            for (int &other:tile->adjacent)
                if (other==index) other=-1;
        tiles[index]=std::make_unique<Tile>();
    } else {
        tiles.emplace_back(std::make_unique<Tile>());
    }
    Tile &t=*tiles[index];
    t.x=x; t.y=y; t.plane=plane;
    next[index]=heads[key];
    heads[key]=index+1;
    t.last=clock;
    link_tile(index);
    return index;
}

void Film::apply_amount(int plane,int x,int y,float amount) {
    const int tx=tile_coordinate(x), ty=tile_coordinate(y);
    int k=tile_id(plane,tx,ty,true);
    if (k<0) {
        retired_ml+=amount;
        return;
    }
    Tile &t=*tiles[k];
    int i=x-tx*N, j=y-ty*N;
    t.cells[i+j*N].depth+=amount/ML;
    t.include(i,j);
    t.dirty=true;
    t.last=clock;
    t.dormant=0;
}

void Film::stain(const Vector3 &p,const Vector3 &n,const Vector3 &velocity,float ml) {
    if (ml<=0.f) return;
    const int plane=plane_id(p,n);
    const Plane &surface=planes[plane];
    const Vector3 tangential=velocity.slide(n);
    const float x=p.dot(surface.u)/CELL, y=p.dot(surface.v)/CELL;
    const float speed=tangential.length();
    const float width=std::clamp(std::sqrt(ml)*1.32f+.65f,.7f,9.5f);
    const float length=width*(1.f+std::min(speed*.264f,2.1f));
    const float u=speed>.001f ? tangential.dot(surface.u)/speed : 1.f;
    const float v=speed>.001f ? tangential.dot(surface.v)/speed : 0.f;
    const int cx=int(std::floor(x)), cy=int(std::floor(y));
    const int r=int(std::ceil(length))+1;
    struct Portion { int x,y; float weight; };
    std::vector<Portion> portions;
    portions.reserve(96);
    float sum=0;
    for (int j=cy-r;j<=cy+r;++j) for (int i=cx-r;i<=cx+r;++i) {
        float dx=(i+.5f)-x, dy=(j+.5f)-y;
        float a=(dx*u+dy*v)/length;
        float b=(dy*u-dx*v)/width;
        float distance=a*a+b*b;
        if (distance>1.17f) continue;
        float value=1.f-distance+(roughness(i,j)-.5f)*.38f;
        if (value<=0.f) continue;
        portions.push_back({i,j,value});
        sum+=value;
    }
    if (portions.empty()) apply_amount(plane,cx,cy,ml);
    else for (const auto &portion:portions) apply_amount(plane,portion.x,portion.y,ml*portion.weight/sum);
}

void Film::exchange(Tile &src,int i,int j,int dx,int dy,float gravity) {
    Cell &c=src.cells[i+j*N];
    int x=i+dx,y=j+dy;
    const int tx=(x>=N)-(x<0), ty=(y>=N)-(y<0);
    if (src.defer && (tx || ty)) {
        src.edges.push_back({i+j*N,dx,dy,gravity});
        return;
    }
    int target=src.adjacent[4+tx+ty*3];
    x-=tx*N; y-=ty*N;
    const float h=target<0 ? 0.f : tiles[target]->cells[x+y*N].depth;
    const float slope=c.depth-h;
    float flux=0;
    if (gravity>.05f) {
        flux=std::min(.552f*c.depth,std::max(0.f,downhill(c.depth,slope,c.grain,gravity)));
    } else {
        const float mobility=std::abs(planes[src.plane].n.y);
        float threshold=spread_threshold(c.grain,mobility);
        if (slope<=threshold || gravity<-.05f) return;
        flux=std::min(c.depth*(.068f+.129f*mobility),(slope-threshold)*.158f);
    }
    if (flux<.0009f) return;
    if (target<0) target=tile_id(src.plane,src.x+tx,src.y+ty,true);
    if (target<0) return;
    Tile &dst=*tiles[target];
    src.add_flux(i,j,-flux);
    // On a painted wall surface tension guides small runs into existing
    // grooves. Transfer a portion of the same downward flux, once only.
    if (dy==-1 && gravity>.99f && x>0 && x<N-1) {
        // The channel is fixed in the concrete. Cache one sample per three
        // rows in world coordinates, including tiles that straddle a group.
        if (dst.grooves.empty()) dst.grooves.resize(N*(N/3+2));
        const int row=(dst.y*N+y)/3;
        float *grooves=dst.grooves.data()+(row-dst.y*N/3)*N;
        auto affinity=[&](int a) {
            const Cell &d=dst.cells[a+y*N];
            float capillary=std::min(d.depth+.74f*d.absorbed,1.3f);
            if (!grooves[a]) grooves[a]=roughness(dst.x*N+a,row);
            return capillary+.19f*grooves[a];
        };
        float l=affinity(x-1), r=affinity(x+1);
        float guide=std::max(l,r)-affinity(x);
        if (guide>.053f) {
            int side=x+(l>r?-1:1);
            float draw=flux*std::min(.653f,.091f+guide*.939f);
            dst.add_flux(side,y,draw);
            dst.include(side,y);
            flux-=draw;
        }
    }
    dst.add_flux(x,y,flux);
    dst.include(x,y);
    dst.dirty=true;
    src.dirty=true;
    if (src.plane==dst.plane && &src!=&dst) dst.dormant=0;
}

void Film::advance(float dt) {
    encoded=false;
    clock+=dt;
    accumulator+=dt;
    constexpr float step=1.f/30.f;
    if (accumulator<step) return;
    accumulator-=step;
    stepping=1;
    const int count=int(tiles.size());
    // Flux depends on previous depths. Each worker changes its own tile
    // and leaves an ordered list of transfers touching a shared rim.
    auto solve=[&](Tile &t) {
        t.defer=true;
        const Plane &p=planes[t.plane];
        const float mobility=std::abs(p.n.y);
        const bool wall=p.u.y==0.f && p.v.y>.05f;
        t.visit_wet([&](int i,int j,Cell &c) {
            if (c.depth<.055f) return;
            if (c.grain<0.f) c.grain=roughness(t.x*N+i,t.y*N+j);
            const float threshold=spread_threshold(c.grain,mobility);
            if (wall && c.depth<=threshold) {
                // A dry neighbour gives the steepest possible slope.
                // This layer can only move downhill if gravity beats pinning.
                if (downhill(c.depth,c.depth,c.grain,p.v.y)>=.0009f)
                    exchange(t,i,j,0,-1,p.v.y);
                return;
            }
            if (mobility>.99999f && i>0 && j>0 && i<N-1 && j<N-1) {
                // The four neighbours of an interior floor cell share its
                // plane. Retain the directional flux and accumulation order.
                const float limit=c.depth*(.068f+.129f*mobility);
                if (c.depth<=threshold) return;
                auto flow=[&](int x,int y) {
                    Cell &d=t.cells[y*N+x];
                    float difference=c.depth-d.depth;
                    if (difference<=threshold) return;
                    const float f=std::min(limit,(difference-threshold)*.158f);
                    if (f<.0009f) return;
                    c.change-=f; t.add_flux(x,y,f);
                    t.include(x,y); t.dirty=true;
                };
                flow(i+1,j); flow(i-1,j); flow(i,j+1); flow(i,j-1);
                return;
            }
            exchange(t,i,j,1,0,-p.u.y);
            exchange(t,i,j,-1,0,p.u.y);
            exchange(t,i,j,0,1,-p.v.y);
            exchange(t,i,j,0,-1,p.v.y);
        });
        t.defer=false;
    };
    process_pages(count,12,[&](int k) {
        Tile &t=*tiles[k];
        t.processed=t.dormant<14.f;
        if (t.processed) solve(t);
    });
    for (int k=0;k<count;++k) {
        Tile &t=*tiles[k];
        if (t.dormant>=14.f) continue;
        if (!t.processed) solve(t); // Woken by an earlier page.
        t.dormant+=step;
        for (const Edge &edge:t.edges) {
            if (edge.dx || edge.dy)
                exchange(t,edge.cell%N,edge.cell/N,edge.dx,edge.dy,edge.value);
            else t.cells[edge.cell].change+=edge.value;
        }
        t.edges.clear();
    }
    // Only the bottom rows of walls can send water onto the floor.
    // The serial solver adds these before or after absorption according
    // to the receiver's position in the slot list. Keep that ordering.
    int floor=-1;
    late.clear();
    for (int k=0;k<int(tiles.size());++k) {
        Tile &t=*tiles[k];
        if (t.y>0 || (t.dormant>=14.f && !t.dirty)) continue;
        const Plane p=planes[t.plane];
        if (std::abs(p.n.y)>=.2f) continue;
        for (int j=0;j<N && (t.y*N+j+.5f)*CELL<.011f;++j) {
            for (int i=0;i<N;++i) {
                Cell &c=t.cells[i+j*N];
                const float depth=c.depth+c.change;
                if (depth<=.008f) continue;
                if (floor<0) floor=plane_id(Vector3(),Vector3(0,1,0));
                const Vector3 drop=p.n*(p.offset+.017f)+p.u*((t.x*N+i+.5f)*CELL);
                const int x=int(std::floor(drop.x/CELL)), y=int(std::floor(-drop.z/CELL));
                const int target=tile_id(floor,tile_coordinate(x),tile_coordinate(y),false);
                if (target>=0 && target<k) late.push_back({x,y,depth*ML});
                else apply_amount(floor,x,y,depth*ML);
                c.depth=0.f;
                c.change=0.f;
            }
        }
    }
    process_pages(int(tiles.size()),12,[&](int k) {
        Tile &t=*tiles[k];
        if (t.dormant>=14.f && !t.dirty) return;
        t.visit_wet([&](int i,int j,Cell &c) {
            if (c.change==0.f && c.depth<=.00001f) {
                t.dry(i,j);
                return;
            }
            c.depth=std::max(0.f,c.depth+c.change);
            c.change=0;
            const float caught=std::min(c.depth,.00082f+.0042f*c.depth);
            c.depth-=caught;
            c.absorbed+=caught;
            if (c.depth<=.00001f) t.dry(i,j);
        });
        // Once the shape has settled, coarsen only the rate of texture
        // uploads for the gradual change from glossy to coagulated.
        if (t.stained && t.dormant<14.f && (int(clock*30.f)%9)==k%9) t.dirty=true;
    });
    for (const auto &d:late) apply_amount(floor,d.x,d.y,d.amount);
    stepping=0;
}

const Film::Cell &Film::sample(const Tile &t,int x,int y) const {
    static const Cell dry{};
    int tx=(x>=N)-(x<0), ty=(y>=N)-(y<0);
    int adjacent=t.adjacent[4+tx+3*ty];
    if (adjacent<0) return dry;
    return tiles[adjacent]->cells[(x-tx*N)+N*(y-ty*N)];
}

void Film::encode() {
    uploads.clear();
    for (int k=0;k<int(tiles.size());++k) if (tiles[k]->dirty) uploads.push_back(k);
    process_pages(int(uploads.size()),10,[&](int i) {
        Tile &t=*tiles[uploads[i]];
        // Keep the full-resolution image. Repack mobile and just-dried
        // cells only. Gutters can change independently in a neighbour.
        bool changed=t.pixels.is_empty();
        if (scatter && !t.edits) t.edits=std::make_unique<Edits>();
        if (changed) {
            t.pixels.resize(STRIDE*STRIDE*2);
            t.pixels.fill(0);
        }
        uint8_t *pixel=t.pixels.ptrw();
        auto encode=[&](int x,int y,const Cell &c) {
            uint8_t *dst=pixel+2*((y+1)*STRIDE+x+1);
            uint8_t total=uint8_t(std::clamp((c.depth+c.absorbed)*520.f,0.f,255.f));
            uint8_t fresh=uint8_t(std::clamp(c.depth*245.f,0.f,255.f));
            bool different=(total!=dst[0])|(fresh!=dst[1]);
            if (different && t.edits) t.edits->touch((y+1)*STRIDE+x+1);
            changed|=different;
            dst[0]=total; dst[1]=fresh;
        };
        for (int j=0;j<int(t.wet.size());++j) {
            uint64_t bits=t.wet[j]|t.settled[j];
            t.settled[j]=0;
            for (;bits;bits&=bits-1) {
                int idx=j*64+__builtin_ctzll(bits);
                encode(idx%N,idx/N,t.cells[idx]);
            }
        }
        for (int x=-1;x<=N;++x) {
            encode(x,-1,sample(t,x,-1));
            encode(x,N,sample(t,x,N));
        }
        for (int y=0;y<N;++y) {
            encode(-1,y,sample(t,-1,y));
            encode(N,y,sample(t,N,y));
        }
        // A second physics step may start before this page is presented.
        // Keep its upload pending even when this particular step is dry.
        t.pending|=changed;
        if (changed && scatter) t.edits->assemble(uploads[i],pixel);
    });
    encoded=true;
}

// A workgroup carries the layer number once and up to 64 texel writes.
// The bitset combines multiple simulation steps without competing stores.
void Film::Edits::assemble(int layer,const uint8_t *map) {
    chunks.clear();
    int lane=lanes;
    for (int j=0;j<int(queued.size());++j) {
        for (uint64_t bits=queued[j];bits;bits&=bits-1) {
            if (lane==lanes) {
                chunks.push_back(layer);
                lane=0;
            }
            int offset=j*64+__builtin_ctzll(bits);
            uint32_t value=(uint32_t(map[offset*2+1])<<24)|(uint32_t(map[offset*2])<<16);
            chunks.push_back(value|uint32_t(offset));
            ++lane;
        }
    }
    chunks.resize(chunks.size()+lanes-lane,0xffff);
}

// Render-only path. Keep authoritative mass and flux in the same CPU solver.
// The header lists newly assigned slots. Operations on their texels follow a
// separate clear dispatch, in one command list with an image memory barrier.
PackedByteArray Film::dispatch(const FilmView &view,godot::RID patches) {
    constexpr int HEADER=4+MAX_TILES;
    static_assert(STRIDE*STRIDE<65535);
    auto *rs=godot::RenderingServer::get_singleton();
    if (!encoded) encode();
    PackedByteArray packet;
    uploads.clear();
    int count=0;
    for (int k=0;k<int(tiles.size());++k) {
        Tile &t=*tiles[k];
        t.dirty=false;
        if (!t.pending) continue;
        const Plane &plane=planes[t.plane];
        if (t.presented) {
            const Vector3 center=plane.n*(plane.offset+.00165f)+plane.u*((t.x+.5f)*SPAN)+plane.v*((t.y+.5f)*SPAN);
            if (!view.sees(center,(plane.u.abs()+plane.v.abs())*(SPAN*.5f))) continue;
        }
        uploads.push_back(k);
        count+=int(t.edits->chunks.size());
    }
    if (uploads.empty()) return packet;
    packet.resize(HEADER*4+count*4);
    int32_t *head=reinterpret_cast<int32_t *>(packet.ptrw());
    std::fill_n(head,HEADER,0);
    head[0]=(count/Edits::words)*Edits::lanes;
    head[2]=int(tiles.size());
    head[3]=int(uploads.size());
    auto *out=reinterpret_cast<uint32_t *>(head+HEADER);
    for (int k:uploads) {
        Tile &t=*tiles[k];
        if (!t.presented) {
            head[4+head[1]++]=k;
            const Plane &plane=planes[t.plane];
            const Vector3 center=plane.n*(plane.offset+.00165f)+plane.u*((t.x+.5f)*SPAN)+plane.v*((t.y+.5f)*SPAN);
            rs->multimesh_instance_set_transform(patches,k,Transform3D(Basis(plane.u*SPAN,plane.v*SPAN,plane.n*SPAN),center));
        }
        t.pending=false;
        t.presented=true;
        t.edits->queued.fill(0);
        auto &chunks=t.edits->chunks;
        if (!chunks.empty()) {
            std::memcpy(out,chunks.data(),chunks.size()*4);
            out+=chunks.size();
        }
    }
    return packet;
}

Array Film::collect(const FilmView &view,godot::RID layers,godot::RID patches) {
    Array result;
    auto *rs=layers.is_valid()?godot::RenderingServer::get_singleton():nullptr;
    // Keep the original absorption/texture clocks in sync offscreen.
    // Only the upload itself is deferred until the camera can see it.
    if (!encoded) encode();
    for (int k=0;k<int(tiles.size());++k) {
        Tile &t=*tiles[k];
        t.dirty=false;
        if (!t.pending) continue;
        const Plane &plane=planes[t.plane];
        const Vector3 center=plane.n*(plane.offset+.00165f)+plane.u*((t.x+.5f)*SPAN)+plane.v*((t.y+.5f)*SPAN);
        // A newly allocated slot can replace an older visible plane.
        if (t.presented && !view.sees(center,(plane.u.abs()+plane.v.abs())*(SPAN*.5f))) continue;
        bool first=!t.presented;
        t.presented=true;
        t.pending=false;
        if (rs) {
            // Fixed layer = instance ID. Slot recycling resets presented,
            // so transforms only change on initial use or reassignment.
            if (first) rs->multimesh_instance_set_transform(patches,k,
                Transform3D(Basis(plane.u*SPAN,plane.v*SPAN,plane.n*SPAN),center));
            rs->texture_2d_update(layers,godot::Image::create_from_data(
                STRIDE,STRIDE,false,godot::Image::FORMAT_RG8,t.pixels),k);
            continue;
        }
        Dictionary msg;
        msg["slot"]=k;
        msg["transform"]=Transform3D(Basis(plane.u,plane.v,plane.n),center);
        msg["span"]=SPAN;
        // PackedByteArray detaches on the next write if an image still
        // owns the last frame. Most pages need no extra transfer copy.
        msg["data"]=t.pixels;
        msg["pixels"]=STRIDE;
        result.push_back(msg);
    }
    return result;
}

float Film::stored_ml() const {
    double ml=0;
    for (auto &t:tiles) ml+=t->volume();
    return float(ml);
}
} // namespace viscera
