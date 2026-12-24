#include "wounds.hpp"
#include "pages.hpp"
#include <algorithm>
#include <queue>
#include <unordered_set>

namespace viscera {
namespace {
uint64_t edge_key(int a,int b) {
    return (uint64_t(std::min(a,b))<<32)|uint32_t(std::max(a,b));
}
// A generated point can be looked up dozens of times while skin
// triangles cancel. Preserve the original neighbour order and epsilon.
struct RimGrid {
    struct Node { int x,y,z,vertex,next; };
    size_t mask;
    std::vector<int> heads;
    std::vector<Node> nodes;
    explicit RimGrid(size_t count) {
        size_t n=8;
        while (n<count*2) n*=2;
        mask=n-1;
        heads.resize(n,-1);
        nodes.reserve(count);
    }
    int &head(int x,int y,int z) {
        size_t h=(uint32_t(x)*73856093u)^(uint32_t(y)*19349663u)^(uint32_t(z)*83492791u);
        return heads[h&mask];
    }
    int weld(int k,const std::vector<Vector3> &world) {
        const Vector3 p=world[k],bucket=(p*16000.f).floor();
        int a=int(bucket.x), b=int(bucket.y), c=int(bucket.z);
        int nearest=-1,order=27,occupied=-1;
        // A 3x3x3 stencil touches at most eight coarse cells. Within a
        // bucket, keep the same fine-cell tie order and replacement rule.
        for (int z=(c-1)>>3;z<=(c+1)>>3;++z)
            for (int y=(b-1)>>3;y<=(b+1)>>3;++y)
                for (int x=(a-1)>>3;x<=(a+1)>>3;++x) {
                    for (int id=head(x,y,z);id>=0;id=nodes[id].next) {
                        auto &n=nodes[id];
                        int dx=n.x-a+1,dy=n.y-b+1,dz=n.z-c+1;
                        if (unsigned(dx)>2 || unsigned(dy)>2 || unsigned(dz)>2) continue;
                        const int key=9*dz+3*dy+dx;
                        if (key==13) occupied=id;
                        if (key<order && world[n.vertex].distance_squared_to(p)<3.8e-9f) {
                            nearest=n.vertex;
                            order=key;
                        }
                    }
                }
        if (nearest>=0) return nearest;
        if (occupied>=0) nodes[occupied].vertex=k;
        else {
            auto &top=head(a>>3,b>>3,c>>3);
            nodes.push_back({a,b,c,k,top});
            top=int(nodes.size())-1;
        }
        return k;
    }
};
}

// The edge boundary of a transferred patch is the distal opening. XOR that
// boundary with the previous apertures and it gives the trunk's new opening.
// Keep the original UV splits on the surfaces but weld their geometric rim.
std::vector<WoundMesh::Lip> WoundMesh::border(const std::vector<Face> &faces,
                                               const std::vector<Lip> &flip) const {
    const size_t count=vertices.size()-flesh_count;
    RimGrid ids(std::min(count,faces.size()*3+flip.size()*2));
    std::vector<int> first(vertices.size(),-1);
    // Boundary edges are repeatedly inserted and cancelled. Recycle their
    // nodes locally so a torn cheek never hammers the global allocator.
    std::unordered_map<uint64_t,Lip> edges;
    std::vector<decltype(edges)::node_type> spare;
    spare.reserve(256);
    auto vertex=[&](int k) {
        if (k<flesh_count) return seam_ids[k];
        int &id=first[k];
        if (id<0) id=ids.weld(k,world);
        return id;
    };
    auto toggle=[&](int a,int b) {
        if (a==b) return;
        auto id=edge_key(a,b);
        if (spare.empty()) {
            auto hit=edges.try_emplace(id,Lip{a,b,false});
            if (!hit.second) spare.push_back(edges.extract(hit.first));
            return;
        }
        auto &node=spare.back();
        node.key()=id;
        node.mapped()=Lip{a,b,false};
        auto result=edges.insert(std::move(node));
        if (result.inserted) spare.pop_back();
        else {
            node=std::move(result.node);
            spare.push_back(edges.extract(result.position));
        }
    };
    for (const auto &f:faces) {
        int a=vertex(f.v[0]),b=vertex(f.v[1]),c=vertex(f.v[2]);
        toggle(a,b); toggle(b,c); toggle(c,a);
    }
    for (const auto &e:flip) toggle(vertex(e.a),vertex(e.b));
    // A clipped triangle may have a subdivided edge next to an unsplit
    // neighbour. Cancel the coincident subsegments before capping the seam.
    struct Adjacent {int k,next;};
    std::vector<Adjacent> around;
    std::vector<Lip> check;
    auto add=[&](int a,int b) {
        around.push_back({b,first[a]});
        first[a]=int(around.size())-1;
    };
    for (int pass=0;pass<14;pass++) {
        check.clear(); check.reserve(edges.size());
        for (const auto &pair:edges) {
            first[pair.second.a]=first[pair.second.b]=-1;
            check.push_back(pair.second);
        }
        around.clear(); around.reserve(edges.size()*2);
        // Prepend backwards to keep the deterministic split order.
        for (auto e=check.rbegin();e!=check.rend();++e) {
            add(e->a,e->b);
            add(e->b,e->a);
        }
        bool changed=false;
        for (const auto &e:check) {
            int a=e.a,b=e.b;
            if (changed && edges.find(edge_key(a,b))==edges.end()) continue;
            Vector3 p=world[a],ab=world[b]-p;
            float square=ab.length_squared();
            if (square<1.e-10f) continue;
            for (int from:{a,b}) {
                int split=-1;
                for (int j=first[from];j!=-1;j=around[j].next) {
                    int k=around[j].k;
                    if (k==a || k==b) continue;
                    float t=(world[k]-p).dot(ab)/square;
                    if (t<=0 || t>=1) continue;
                    if (world[k].distance_squared_to(p+t*ab)<4.e-10f+square*1.e-6f &&
                            (!changed || edges.find(edge_key(k,from))!=edges.end())) { split=k; break; }
                }
                if (split<0) continue;
                toggle(a,b);
                toggle(a,split);
                toggle(split,b);
                changed=true;
                break;
            }
        }
        if (!changed) break;
    }
    std::vector<Lip> rim;
    rim.reserve(edges.size());
    for (auto &item:edges) rim.push_back(item.second);
    return rim;
}

namespace {
constexpr float TAU_F=6.28318530718f;
struct Sector {
    Vector3 p,n;
    int a,b;
    float mix;
};
float sat(float v) { return std::clamp(v,0.f,1.f); }
float smooth(float v) {v=sat(v); return v*v*(3.f-2.f*v);}
float grain(float u,float v,float s) {
    return std::sin(6.41f*u+4.57f*v+s)*.39f+std::sin(9.37f*v-5.17f*u-s*.87f)*.34f+
            std::cos(13.71f*u+7.61f*v+s*2.39f)*.27f;
}
}

// Resolve the actual connected skin rims. The same palm can have two
// independently opened webs, and several apertures can meet at a vertex.
WoundMesh::Loops WoundMesh::rings(const std::vector<Lip> &rim,const std::vector<int> &original) const {
    // Loop orientation, neighbour ordering and equal-distance ties come
    // from the original mesh IDs, even when working on a copied border.
    std::unordered_map<int,int> order;
    std::vector<std::vector<int>> edges(original.size());
    auto attach=[&](int a,int b) {
        edges[a].push_back(b);
        edges[b].push_back(a);
    };
    for (const auto &e:rim) {
        order.emplace(original[e.a],e.a);
        order.emplace(original[e.b],e.b);
        attach(e.a,e.b);
    }
    std::vector<int> odd;
    for (const auto &p:order) if (edges[p.second].size()&1) odd.push_back(p.second);
    // Merged, previously deformed apertures may end a few tenths of a
    // millimetre apart. Do not span distant loops with a common triangle.
    // Keep the original vertex order as a tie-breaker. Each pending pair
    // is a lower bound for its row until one of its endpoints is retired.
    const int count=int(odd.size());
    if (count>1) {
        struct Pair {
            float distance;
            int a,b;
            bool operator<(const Pair &other) const {
                return distance==other.distance?a>other.a:distance>other.distance;
            }
        };
        std::priority_queue<Pair> pairs;
        std::vector<int> sweep(count),rank(count);
        Vector3 lo=world[odd[0]],hi=lo;
        for (int i=0;i<count;++i) {
            sweep[i]=i;
            lo=lo.min(world[odd[i]]);
            hi=hi.max(world[odd[i]]);
        }
        const int axis=(hi-lo).max_axis_index();
        std::sort(sweep.begin(),sweep.end(),[&](int i,int j) {
            return world[odd[i]][axis]<world[odd[j]][axis];
        });
        for (int i=0;i<count;++i) rank[sweep[i]]=i;
        auto nearest=[&](int i) {
            Pair best{.105f*.105f,i,-1};
            const auto &p=world[odd[i]];
            for (int direction:{-1,1}) {
                for (int q=rank[i]+direction;q>=0 && q<count;q+=direction) {
                    int j=sweep[q];
                    if (odd[j]<0) continue;
                    auto &candidate=world[odd[j]];
                    float delta=p[axis]-candidate[axis];
                    if (delta*delta>best.distance) break;
                    if (j<=i) continue;
                    float d=p.distance_squared_to(candidate);
                    if (d<best.distance || (d==best.distance && j<best.b)) best={d,i,j};
                }
            }
            if (best.b>=0) pairs.push(best);
        };
        for (int i=0;i<count;++i) nearest(i);
        while (!pairs.empty()) {
            auto pair=pairs.top();
            pairs.pop();
            if (odd[pair.a]<0) continue;
            if (odd[pair.b]<0) {
                nearest(pair.a);
                continue;
            }
            attach(odd[pair.a],odd[pair.b]);
            odd[pair.a]=odd[pair.b]=-1;
        }
    }
    // Split repeated vertices into simple closed walks before generating
    // tissue. Never stitch a single fan over touching, unrelated mouths.
    Loops loops;
    std::vector<int> path;
    std::vector<int> visited(original.size(),-1);
    for (const auto &p:order) while (!edges[p.second].empty()) {
        for (int k:path) visited[k]=-1;
        path.clear();
        int a=p.second;
        while (true) {
            if (visited[a]>=0) {
                int begin=visited[a];
                if (int(path.size())-begin>=3) loops.emplace_back(path.begin()+begin,path.end());
                while (int(path.size())>begin) {visited[path.back()]=-1; path.pop_back();}
                if (begin>0) continue;
                break;
            }
            visited[a]=int(path.size());
            path.push_back(a);
            auto &near=edges[a];
            if (near.empty()) break;
            int b=near.back();
            near.pop_back();
            auto &other=edges[b];
            auto it=std::find(other.begin(),other.end(),a);
            if (it==other.end()) break;
            *it=other.back();
            other.pop_back();
            a=b;
        }
    }
    return loops;
}

void WoundMesh::cap(Loops &loops,Vector3 outward,Part kind,int wound,int zone,
                    bool loose,std::vector<Face> &faces,const std::atomic<bool> &replaced) {
    int sequence=0;
    for (auto &loop:loops) {
        const int N=int(loop.size());
        Vector3 center,skin;
        std::vector<Vector3> rim_normals(N);
        for (int j=0;j<N;++j) rim_normals[j]=normal(vertices[loop[j]]);
        float perimeter=0;
        for (int j=0;j<N;j++) {
            int a=loop[j],b=loop[(j+1)%N];
            float len=world[a].distance_to(world[b]);
            center+=(world[a]+world[b])*(.5f*len);
            skin+=(rim_normals[j]+rim_normals[(j+1)%N])*(.5f*len);
            perimeter+=len;
        }
        if (perimeter<.00028f) continue;
        center/=perimeter;
        Vector3 plane;
        float reach=0;
        int anchor=loop.front();
        for (int j=0;j<N;j++) {
            int a=loop[j],b=loop[(j+1)%N];
            plane+=(world[b]-center).cross(world[a]-center)*.5f;
            float radius=world[a].distance_to(center);
            reach=std::max(reach,radius);
            if (radius<world[anchor].distance_to(center)) anchor=a;
        }
        if (reach<.00008f) continue;
        const bool plate=kind==SKULL || kind==SKIN;
        Vector3 axis=outward;
        if ((plate || skin.length()>perimeter*.68f) && skin.length_squared()>1.e-10f)
            axis=skin.normalized()*(loose?-1.f:1.f);
        if (axis.length_squared()<.01f) axis=Vector3(0,0,1);
        if (plane.dot(axis)<0.f) {
            std::reverse(loop.begin(),loop.end());
            std::reverse(rim_normals.begin(),rim_normals.end());
            plane=-plane;
        }
        if (plane.length_squared()>1.e-10f) axis=axis.lerp(plane.normalized(),.81f).normalized();
        Vector3 x=(std::abs(axis.y)<.86f?Vector3(0,1,0):Vector3(1,0,0)).cross(axis).normalized();
        Vector3 y=axis.cross(x);
        const float salt=.713f*wound+.321f*zone+float(sequence++)*1.173f;
        float radius=std::clamp(std::sqrt(plane.length()*.31831f),.29f*reach,reach);
        float scale=std::min(.228f,radius);
        float step=std::clamp(radius*.073f,.0041f,.024f);
        // Keep exact outer vertices, then resample by arc length. A short
        // new segment beside a long original edge cannot create a spike
        // running all the way from the epidermis to the central marrow.
        std::vector<float> spans(N+1);
        for (int j=0;j<N;j++)
            spans[j+1]=spans[j]+world[loop[j]].distance_to(world[loop[(j+1)%N]])/perimeter;
        spans[N]=1.f;
        auto at=[&](float u) {
            u-=std::floor(u);
            int k=std::clamp(int(std::upper_bound(spans.begin(),spans.end(),u)-spans.begin())-1,0,N-1);
            float mix=sat((u-spans[k])/std::max(1.e-7f,spans[k+1]-spans[k]));
            int a=loop[k],b=loop[(k+1)%N];
            return Sector{world[a].lerp(world[b],mix),rim_normals[k].lerp(rim_normals[(k+1)%N],mix),a,b,mix};
        };
        int samples=std::clamp(int(std::ceil(perimeter/step)),12,384);
        std::vector<Vector3> edge(samples);
        for (int j=0;j<samples;j++) edge[j]=at(float(j)/samples).p-center;
        auto filtered=[&](float u,float t) {
            float width=std::max(.666f,t*t*.096f*samples+t*1.78f);
            float pos=u*samples;
            int lo=int(std::floor(pos-width*2.34f));
            int hi=int(std::ceil(pos+width*2.34f));
            float sum=0;
            Vector3 p;
            int index=(lo+samples)%samples;
            for (int k=lo;k<=hi;k++) {
                float f=(k-pos)/width;
                float w=std::max(0.f,1.f-.179f*f*f);
                w*=w; w*=w;
                sum+=w;
                p+=edge[index]*w;
                if (++index==samples) index=0;
            }
            return p/std::max(.00001f,sum);
        };
        // The middle of a cervical stump follows Neck, never an arm or
        // a lost jaw accidentally sampled on the perimeter. The shoulder
        // and cheek influences fade over the outer muscle layers.
        int support=-1;
        if (!loose && radius>.121f && (kind==HEAD || kind==JAW || kind==SKULL)) {
            int target=kind==HEAD?4:1;
            for (int i=0;i<int(zones.size());i++) if (zones[i]==target) {support=i; break;}
        }
        if (support>=0) {
            Vertex pivot;
            pivot.bone[0]=support;
            pivot.weight[0]=1.f;
            anchor=add_vertex(projected(pivot,center,axis),center);
        }
        int first=int(vertices.size());
        size_t first_face=faces.size();
        // Each circular layer samples only the original boundary and
        // anchor. Assign its final vertex interval before parallel writes.
        const int rows=std::clamp(int(std::ceil(radius/step))+5,6,37);
        int start[38]={first,first+N};
        for (int j=1;j<rows;++j) {
            float t=float(j)/rows;
            start[j+1]=start[j]+std::max(7,int(samples*(1.f-t)));
        }
        int hub=start[rows];
        vertices.resize(hub+1);
        world.resize(hub+1);
        remap.resize(hub+1,-1);
        // Keep the vertex range stable for deterministic ID-based ties.
        // A later fracture owns the visible cap when this one was replaced.
        if (replaced.load(std::memory_order_relaxed)) continue;
        auto put=[&](int index,Sector node,float u,float t,int original) {
            float base=1.f-t;
            Vector3 radial=original>=0?node.p-center:filtered(u,t)*base;
            Vector2 uv(radial.dot(x),radial.dot(y));
            float a=uv.x/std::max(.0001f,radius), b=uv.y/std::max(.0001f,radius);
            float fibres=std::min(3.2f,.74f+radius*7.f);
            float drift=grain(a*.717f,b*.657f,salt*.77f);
            float rip=grain((a+.111f*drift)*fibres,(b+.103f*drift)*fibres,salt);
            float stria=grain(a*fibres*2.7f+.07f*rip,b*fibres*1.74f,salt*.66f);
            float fold=grain(a+.04f*rip,b-.06f*stria,salt*.87f);
            // The compact wall of the broken bone borders softer marrow.
            // The jaw has two rami. A plate of skull exposes its cortex
            // near the outside, while the neck has a separate airway.
            float bone=2.f, throat=0;
            if (kind==SKULL) bone=std::abs(t-.188f)*3.9f+.103f*rip+.05f*stria;
            else if (kind==JAW) bone=std::sqrt(std::pow((std::abs(a)-.57f)*.96f,2.f)+
                                                std::pow((b+.16f)*.87f,2.f));
            else if (kind!=SKIN) {
                float dx=a+.088f+.05f*fold;
                float dy=b-.103f+.042f*rip;
                if (kind==HEAD) {
                    dy=b-.18f;
                    throat=1.f-smooth((std::sqrt((a-.08f)*(a-.08f)+(b+.17f)*(b+.17f))-.079f)/.077f);
                }
                bone=std::sqrt(dx*dx+dy*dy*1.28f);
            }
            bone+=rip*.043f+stria*.017f;
            float osseous=kind==HEAD?.157f:kind==JAW?.143f:kind==SKULL?.206f:.233f;
            float hard=scale>.01f?smooth((osseous+.053f-bone)*11.25f):0.f;
            float groove=1.f-smooth(std::abs(fold-.26f*rip)*4.81f);
            float band=smooth((t-.012f)*11.3f);
            float seam=1.f-smooth(std::abs(t-.092f)*9.67f);
            float inward=plate?(loose?-.268f:.625f):kind==JAW?.374f:kind==HEAD?.528f:.235f;
            float h=-inward*(.421f*band+.579f*smooth(t*1.41f));
            h+=band*(.086f*fold+.052f*rip+.032f*stria-.043f*groove-.38f*throat);
            if (kind==HEAD || kind==JAW) h+=band*(.101f*drift-.053f*groove);
            h+=hard*(.192f+.092f*rip+.054f*stria)*band;
            h+=seam*stria*.038f;
            Vector3 p=center+radial+axis*(h*scale);
            if (t==0.f) p=world[original];
            else p-=node.n*(scale*seam*.039f);
            float membrane=std::max(seam*(.78f+.37f*rip),groove*(.74f+.22f*stria));
            float alpha=membrane>.536f?.328f+.137f*rip:.985f;
            float depth=.497f+.148f*fold-.129f*stria+.105f*groove+.442f*throat;
            if (kind==SKULL) depth+=.118f;
            if (hard>.501f && t>.086f) {
                bool marrow=bone<osseous*.61f && kind!=SKULL;
                alpha=marrow?.127f:.031f;
                depth=marrow?.459f:.157f+.152f*stria;
            }
            Vertex v;
            if (original>=0) v=vertices[original];
            else {
                float central=support>=0?smooth(t*1.72f):smooth(t);
                v=sample({{node.a,node.b,anchor}},
                        {(1.f-node.mix)*(1.f-central),node.mix*(1.f-central),central});
                v=projected(v,p,axis);
            }
            v.color=Color(sat(depth),sat(.582f+.413f*stria),sat(.437f+.443f*rip),alpha);
            v.uv=uv*4.56f+Vector2(.031f*rip,.014f*stria);
            v.uv2=uv*.57f+Vector2(.215f,-.41f)*h*scale;
            vertices[index]=v;
            world[index]=p;
        };
        auto tri=[&](int a,int b,int c) {
            Vector3 n=(world[c]-world[a]).cross(world[b]-world[a]);
            if (n.length_squared()<=1.e-21f) return;
            faces.push_back({{a,b,c},zone,wound});
        };
        process_pages(rows,hub-first>=640?7:38,[&](int j) {
            float t=float(j)/rows;
            int n=start[j+1]-start[j];
            for (int k=0;k<n;++k) {
                float u=j==0?spans[k]:float(k)/n;
                put(start[j]+k,at(u),u,t,j==0?loop[k]:-1);
            }
        });
        put(hub,at(0.f),0.f,1.f,-1);
        // Keep the original ring order and arc-length tie breaks.
        for (int j=1;j<rows;j++) {
            int m=start[j]-start[j-1],n=start[j+1]-start[j];
            int a=0,b=0;
            while (a<m || b<n) {
                int i=start[j-1]+a%m, k=start[j]+b%n;
                float ua=a+1>=m?1.f:(j==1?spans[a+1]:float(a+1)/m);
                float ub=b+1>=n?1.f:float(b+1)/n;
                if (b==n || (a<m && ua<=ub)) {++a;tri(i,start[j-1]+a%m,k);}
                else {++b;tri(i,start[j]+b%n,k);}
            }
        }
        int center_ring=start[rows-1],n=hub-center_ring;
        for (int j=0;j<n;j++) tri(center_ring+j,center_ring+(j+1)%n,hub);
        if (replaced.load(std::memory_order_relaxed)) continue;
        if (!loose && reach>.012f) {
            // Propagate the original rig weights through the new layers.
            // Copying one boundary bone along an entire radial column makes
            // an animated cheek or shoulder pull a strip across the opening.
            const int count=int(vertices.size())-first;
            std::vector<int> active,slot(roles.size(),-1);
            for (int j=first;j<first+count;j++) {
                const auto &v=vertices[j];
                for (int k=0;k<4;k++) if (v.weight[k]>0 && slot[v.bone[k]]<0) {
                    slot[v.bone[k]]=int(active.size());
                    active.push_back(v.bone[k]);
                }
            }
            int width=int(active.size());
            if (width>1) {
                // Keep four independent bone channels in one aligned
                // lane group. Edge reductions retain their original order.
                struct alignas(16) Lanes { float v[4]={}; };
                const int stride=(width+3)/4;
                std::vector<Lanes> prior(size_t(stride)*count),next(prior.size());
                std::vector<float> sum(count);
                for (int j=0;j<count;j++) {
                    const auto &v=vertices[first+j];
                    for (int k=0;k<4;k++) if (v.weight[k]>0) {
                        int col=slot[v.bone[k]];
                        prior[j*stride+col/4].v[col%4]+=v.weight[k];
                    }
                }
                struct Edge {int a,b;float w;};
                std::vector<Edge> connections;
                connections.reserve((faces.size()-first_face)*3);
                for (size_t j=first_face;j<faces.size();j++) {
                    const auto &f=faces[j];
                    for (int k=0;k<3;k++) {
                        int a=f.v[k],b=f.v[(k+1)%3];
                        if (a-first<N) continue;
                        float weight=1.f/(.016f+world[a].distance_to(world[b]));
                        connections.push_back({(a-first)*stride,(b-first)*stride,weight});
                        sum[a-first]+=weight;
                    }
                }
                for (int pass=0;pass<12;pass++) {
                    std::fill(next.begin()+N*stride,next.end(),Lanes{});
                    for (const auto &edge:connections) {
                        auto *to=next.data()+edge.a;
                        const auto *from=prior.data()+edge.b;
                        for (int k=0;k<stride;k++) for (int l=0;l<4;l++)
                            to[k].v[l]+=from[k].v[l]*edge.w;
                    }
                    for (int j=N;j<count;j++) if (sum[j]>.0f) {
                        float factor=.75f/sum[j];
                        auto *v=prior.data()+j*stride;
                        const auto *mean=next.data()+j*stride;
                        for (int k=0;k<stride;k++) for (int l=0;l<4;l++)
                            v[k].v[l]=.25f*v[k].v[l]+factor*mean[k].v[l];
                    }
                }
                for (int j=N;j<count;j++) {
                    auto &v=vertices[first+j];
                    auto *row=prior.data()+j*stride;
                    auto at=[&](int c)->float& {return row[c/4].v[c%4];};
                    float total=0;
                    for (int k=0;k<4;k++) {
                        int best=0;
                        for (int c=1;c<width;c++) if (at(c)>at(best)) best=c;
                        v.bone[k]=active[best];
                        total+=v.weight[k]=at(best);
                        at(best)=0;
                    }
                    for (float &weight:v.weight) weight/=total;
                    v=projected(v,world[first+j],axis);
                }
            }
        }
        // Shade the irregular cut itself, instead of reusing normals from
        // the largely perpendicular skin. Winding follows Godot's XY order.
        std::vector<Vector3> normals(vertices.size()-first);
        for (size_t j=first_face;j<faces.size();++j) {
            const auto &f=faces[j];
            const Vector3 &p=world[f.v[0]];
            Vector3 n=(world[f.v[2]]-p).cross(world[f.v[1]]-p);
            for (int k:f.v) normals[k-first]+=n;
        }
        for (int k=first;k<int(vertices.size());k++) {
            auto &v=vertices[k];
            Vector3 n=normals[k-first];
            if (n.length_squared()<1.e-20f) n=axis;
            n.normalize();
            auto basis=blend(v).basis;
            if (std::abs(basis.determinant())<.005f) basis=transforms[v.dominant()].basis;
            Vector3 right=x.slide(n);
            if (right.length_squared()<.001f) right=y.slide(n);
            auto inv=basis.inverse();
            v.n=inv.xform(n).normalized();
            v.t=inv.xform(right).normalized();
            v.sign=1.f;
        }
    }
}
}
