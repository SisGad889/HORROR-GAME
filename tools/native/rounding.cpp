#include "wounds.hpp"
#include "pages.hpp"
#include <algorithm>

namespace viscera {
namespace {
uint64_t position_key(Vector3 p) {
    auto part=[](float v) {return uint64_t(int64_t(std::llround(v*65536.f))&0x1fffff);};
    return part(p.x)|(part(p.y)<<21)|(part(p.z)<<42);
}
uint64_t edge_key(int a,int b) {
    return (uint64_t(std::min(a,b))<<32)|uint32_t(std::max(a,b));
}
}

// Round a patch while the hit pose is still current. UV seams have independent
// attributes, but use the same geometric stencil. The outside row of a socket
// is an exact copy of the live skin and must never move or be subdivided.
void WoundMesh::round_tissue(std::vector<Face> &faces,size_t start,int first,bool loose,
                             const std::atomic<bool> *replaced) {
    if (start>=faces.size()) return;
    auto fixed=[&](int k) {return !loose && vertices[k].color.r<=.019f;};
    size_t count=faces.size()-start;
    int passes=count<104 && loose?2:1;
    while (passes--) {
        const size_t last=faces.size();
        VertexIndex edges((last-start)*3);
        // Emit indices in face order. Attributes depend only on this
        // pass's input vertices and can be evaluated independently.
        struct Mid { Face face; int side; };
        std::vector<Mid> midpoints;
        midpoints.reserve((last-start)*2);
        faces.reserve(start+(last-start)*4);
        const int base=int(vertices.size());
        for (size_t i=start;i<last;++i) {
            Face f=faces[i];
            int mid[3],shortest=-1,split=-1,num=0;
            for (int j=0;j<3;++j) {
                int a=f.v[j],b=f.v[(j+1)%3];
                float length=world[a].distance_squared_to(world[b]);
                bool pin=fixed(a) && fixed(b);
                bool deep=!loose && vertices[a].color.r>.74f && vertices[b].color.r>.74f;
                float min_edge=loose?(count>3150?.013f:.0031f):(deep?.034f:.0085f);
                if (pin || length<min_edge*min_edge) {mid[j]=-1;shortest=j;continue;}
                auto &index=edges[edge_key(a,b)];
                if (index<0) {
                    index=int(world.size());
                    world.push_back((world[a]+world[b])*.5f);
                    midpoints.push_back({f,j});
                }
                mid[j]=index;
                ++num;
                split=j;
            }
            if (!num) continue;
            auto emit=[&](int a,int b,int c) {faces.push_back({{a,b,c},f.zone,f.wound});};
            if (num==3) {
                for (int j=0;j<3;++j) emit(f.v[j],mid[j],mid[(j+2)%3]);
                faces[i]={{mid[0],mid[1],mid[2]},f.zone,f.wound};
            } else if (num==1) {
                int c=f.v[(split+2)%3];
                faces[i]={{f.v[split],mid[split],c},f.zone,f.wound};
                emit(mid[split],f.v[(split+1)%3],c);
            } else {
                int a=f.v[shortest],b=f.v[(shortest+1)%3],c=f.v[(shortest+2)%3];
                int x=mid[(shortest+1)%3],y=mid[(shortest+2)%3];
                faces[i]={{x,c,y},f.zone,f.wound};
                if (world[a].distance_squared_to(world[x])<world[b].distance_squared_to(world[y])) {
                    emit(a,b,x); emit(a,x,y);
                } else {
                    emit(a,b,y); emit(b,x,y);
                }
            }
        }
        vertices.resize(world.size());
        remap.resize(world.size(),-1);
        process_pages(int((midpoints.size()+95)/96),10,[&](int page) {
            int end=std::min(int(midpoints.size()),(page+1)*96);
            for (int i=page*96;i<end;++i) {
                const auto &m=midpoints[i];
                Vector3 blend;
                blend[m.side]=.5f; blend[(m.side+1)%3]=.5f;
                vertices[base+i]=projected(sample(m.face,blend),world[base+i],{});
            }
        });
    }

    // Vertex numbering must be deterministic after a severance. Subdivide
    // fully, but skip smoothing once this surface has no surviving faces.
    auto discarded=[&]() {return replaced && replaced->load(std::memory_order_relaxed);};
    if (discarded()) return;
    struct Node {
        Vector3 p,prior,sum,n;
        float weight=0;
        bool pin=false;
    };
    std::vector<int> index(vertices.size()-first,-1);
    VertexIndex welded(index.size());
    std::vector<Vector3> normals(index.size());
    std::vector<Node> field;
    field.reserve(index.size());
    auto get=[&](int k) {
        int &id=index[k-first];
        if (id<0) {
            auto &slot=welded[position_key(world[k])];
            if (slot<0) {
                slot=int(field.size());
                field.emplace_back();
                field.back().p=world[k];
            }
            id=slot;
            field[id].pin|=fixed(k);
            normals[k-first]=normal(vertices[k]);
            field[id].prior+=normals[k-first];
        }
        return id;
    };
    struct Link {int a,b;float w;};
    std::vector<Link> links;
    links.reserve((faces.size()-start)*3);
    for (size_t i=start;i<faces.size();++i) {
        const auto &f=faces[i];
        for (int j=0;j<3;++j) {
            int a=get(f.v[j]), b=get(f.v[(j+1)%3]);
            if (a==b) continue;
            float w=1.f/(.0045f+field[a].p.distance_to(field[b].p));
            links.push_back({a,b,w});
            field[a].weight+=w;
            field[b].weight+=w;
        }
    }
    // A small inverse step after relaxation keeps the volume of narrow folds.
    for (float lambda:{.64f,.58f,-.27f,.53f,.47f,-.24f}) {
        if (discarded()) return;
        for (auto e:links) {
            auto d=(field[e.b].p-field[e.a].p)*e.w;
            field[e.a].sum+=d;
            field[e.b].sum-=d;
        }
        for (auto &v:field) {
            if (!v.pin && v.weight>.0001f) v.p+=v.sum*(lambda/v.weight);
            v.sum={};
        }
    }
    for (size_t i=start;i<faces.size();++i) {
        auto &f=faces[i];
        auto &a=field[index[f.v[0]-first]], &b=field[index[f.v[1]-first]], &c=field[index[f.v[2]-first]];
        auto n=(c.p-a.p).cross(b.p-a.p);
        if (n.dot(a.prior+b.prior+c.prior)<0) n=-n;
        n/=std::sqrt(n.length()+.00000001f);
        a.n+=n; b.n+=n; c.n+=n;
    }
    if (discarded()) return;
    process_pages(int((index.size()+95)/96),10,[&](int page) {
        int end=std::min(int(index.size()),(page+1)*96);
        for (int i=page*96;i<end;++i) {
            if (index[i]<0) continue;
            auto &g=field[index[i]];
            int k=first+i;
            Vector3 n=normals[i];
            if (g.n.length_squared()>1.e-13f)
                n=n.lerp(g.n.normalized(),loose?.81f:g.pin?.19f:.54f).normalized();
            if (n.length_squared()<.95f) n=normals[i];
            Vector3 p=g.pin?world[k]:g.p;
            auto v=projected(vertices[k],p,n);
            // Keep the skin normal map aligned with its original UV islands.
            auto t=vertices[k].t.slide(v.n);
            if (t.length_squared()>.0001f) {v.t=t.normalized();v.sign=vertices[k].sign;}
            vertices[k]=v;
            world[k]=p;
        }
    });
}
}

