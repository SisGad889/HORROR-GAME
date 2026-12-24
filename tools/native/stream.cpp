#include "stream.hpp"
#include <godot_cpp/variant/variant.hpp>
#include <algorithm>
#include <cmath>
#if defined(__SSE2__) && !defined(REAL_T_IS_DOUBLE)
#include <emmintrin.h>
#endif

namespace viscera {
namespace {
// Crossing edges of the eight possible corner signs, in the same x,y,z
// order as the scalar evaluation. Interior edges need no interpolation.
struct Crossing {
    unsigned char a,b,axis;
};
struct Pattern {
    int count=0;
    Crossing edges[12]{};
};
constexpr auto intersections() {
    std::array<Pattern,256> result{};
    for (int mask=0;mask<256;++mask) {
        auto &p=result[mask];
        for (unsigned char axis=0;axis<3;++axis) {
            unsigned char step=1u<<axis;
            for (unsigned char a=0;a<8;++a) {
                unsigned char b=a|step;
                if (((mask>>a)^(mask>>b))&1) p.edges[p.count++]={a,b,axis};
            }
        }
    }
    return result;
}
constexpr auto patterns=intersections();
}
void StreamMesh::reset() {
    if (table.empty()) table.resize(HASH_SIZE);
    if (++version==0) {
        for (auto &cell:table) cell.version=0;
        version=1;
    }
    count=0;
    used.clear();
    vertices.clear();
    normals.clear();
    indices.clear();
}

uint64_t StreamMesh::encode(const Grid &g) {
    constexpr int BIAS=1<<19;
    return uint64_t(g.x+BIAS)+(uint64_t(g.y+BIAS)<<20)+(uint64_t(g.z+BIAS)<<40);
}

int StreamMesh::locate(uint64_t key) const {
    // All coordinates are packed additively, so neighbouring samples only
    // cost an integer addition. Generation tags avoid clearing empty space.
    // A compact 3D neighbourhood maps to short contiguous rows instead
    // of scattering each of the eight corner reads across the whole cache.
    constexpr uint64_t hash=(1ULL<<40)+(53ULL<<20)+5291;
    int j=int((key*hash)>>40)&(HASH_SIZE-1);
    while (table[j].version==version && table[j].key!=key)
        j=(j+7919)&(HASH_SIZE-1);
    return j;
}

void StreamMesh::add(const Point &center,float radius,float magnitude) {
    if (count>HASH_SIZE/2 || magnitude<.024f) return;
    Point c=center/STEP;
    float r=std::clamp(radius/STEP,1.35f,5.86f), scale=1.f/(r*r);
    const int x0=int(std::ceil(c.x-r)), y0=int(std::ceil(c.y-r)), z0=int(std::ceil(c.z-r));
    const int x1=int(std::floor(c.x+r)), y1=int(std::floor(c.y+r)), z1=int(std::floor(c.z+r));
    for (int z=z0;z<=z1;++z) for (int y=y0;y<=y1;++y) {
        float dz=z-c.z,dy=y-c.y;
        float yz=dz*dz+dy*dy;
        if (yz>=r*r) continue;
        for (int x=x0;x<=x1;++x) {
            float dx=x-c.x;
            float q=1.f-(dx*dx+yz)*scale;
            if (q<=.0f) continue;
            const Grid g(x,y,z);
            const uint64_t key=encode(g);
            const int j=locate(key);
            Cell &s=table[j];
            if (s.version!=version) {
                s=Cell{key,version};
                ++count;
            }
            float w=q*q*magnitude;
            const float previous=s.field[3];
            const float grad=w*scale;
#if defined(__SSE2__) && !defined(REAL_T_IS_DOUBLE)
            const auto term=_mm_mul_ps(_mm_set_ps(q,dz,dy,dx),_mm_set_ps(w,grad,grad,grad));
            _mm_store_ps(s.field,_mm_add_ps(_mm_load_ps(s.field),term));
#else
            s.field[0]+=dx*grad; s.field[1]+=dy*grad; s.field[2]+=dz*grad; s.field[3]+=q*w;
#endif
            if (previous<ISO && s.field[3]>=ISO) used.push_back({j,g});
        }
    }
}

int StreamMesh::vertex(uint64_t key,const Grid &corner) {
    Cell &cell=table[locate(key)];
    if (cell.version==version && cell.vertex>=0) return cell.vertex;
    if (cell.version!=version) {
        cell=Cell{key,version};
        ++count;
    }
    float d[8];
    Point n[8];
    int mask=0;
    for (int i=0;i<8;++i) {
        auto id=key+(i&1)+((i&2)?stride[1]:0)+((i&4)?stride[2]:0);
        const auto &s=i?table[locate(id)]:cell;
        d[i]=(s.version==version?s.field[3]:0.f)-ISO;
        if (s.version==version) n[i]=s.normal();
        mask|=(d[i]<0.f)<<i;
    }
    Point mean,gradient;
    const auto &pattern=patterns[mask];
    const int edges=pattern.count;
    for (int j=0;j<edges;++j) {
        const auto &edge=pattern.edges[j];
        const int i=edge.a,k=edge.b;
        float t=d[i]/(d[i]-d[k]);
        Point p(float(i&1),float((i>>1)&1),float((i>>2)&1));
        p[edge.axis]=t;
        mean+=p;
        gradient+=n[i].lerp(n[k],t);
    }
    cell.vertex=int(vertices.size());
    vertices.push_back((Point(corner)+mean/float(std::max(edges,1)))*STEP);
    normals.push_back(gradient.length_squared()>1.e-10f?gradient.normalized():Point(0,1,0));
    return cell.vertex;
}

void StreamMesh::boundary(uint64_t key,const Grid &origin,int axis,int direction) {
    const auto &next=table[locate(key+direction*stride[axis])];
    if (next.version==version && next.field[3]>=ISO) return;
    int u=(axis+1)%3, v=(axis+2)%3;
    Grid c=origin;
    if (direction<0) { --c[axis]; key-=stride[axis]; }
    int a=vertex(key,c);
    --c[u];
    int b=vertex(key-stride[u],c);
    --c[v];
    int m=vertex(key-stride[u]-stride[v],c);
    ++c[u];
    int e=vertex(key-stride[v],c);
    // Godot uses clockwise front faces.
    if (direction>0) std::swap(b,e);
    indices.insert(indices.end(),{a,b,m,m,e,a});
}

void StreamMesh::polygonize() {
    for (const auto &node:used) {
        uint64_t key=table[node.address].key;
        if (count>HASH_SIZE*3/4) break;
        for (int i=0;i<3;++i) {
            boundary(key,node.grid,i,1);
            boundary(key,node.grid,i,-1);
        }
    }
}

godot::Array StreamMesh::pack() const {
    godot::Array result;
    if (indices.empty()) return result;
    godot::PackedVector3Array pts,ns;
    godot::PackedInt32Array ids;
    pts.resize(vertices.size()); ns.resize(normals.size()); ids.resize(indices.size());
    std::copy(vertices.begin(),vertices.end(),pts.ptrw());
    std::copy(normals.begin(),normals.end(),ns.ptrw());
    std::copy(indices.begin(),indices.end(),ids.ptrw());
    result.push_back(pts);
    result.push_back(ns);
    result.push_back(ids);
    return result;
}
}
