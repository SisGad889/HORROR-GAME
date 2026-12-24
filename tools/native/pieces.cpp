#include "wounds.hpp"
#include <algorithm>
#include <unordered_map>
#include <numeric>
#include <godot_cpp/classes/worker_thread_pool.hpp>

namespace viscera {
namespace {
// Quantization is local to an impact. Two UV islands and both sides of
// an old cut can hold different indices for the same topological vertex.
uint64_t weld(Vector3 d) {
    auto part=[](float val) {
        return uint64_t(int64_t(std::llround(val*65536.f))&0x1fffff);
    };
    return part(d.x)|(part(d.y)<<21)|(part(d.z)<<42);
}
float fibre(Vector3 p) {
    return std::sin(p.x*57.f+p.y*59.f-p.z*41.f)*.51f+
           std::cos(p.y*94.f+p.z*81.f)*.31f+std::sin(p.x*161.f+p.z*115.f)*.18f;
}
}

// The torn half of each clipped triangle moves as a solid object. The
// backing is an inset duplicate of the actual surface. Close its perimeter
// with two ragged layers so tumbling never reveals a paper-thin shell.
Dictionary WoundMesh::carve(const Fragment &fragment) {
    const auto &faces=fragment.faces;
    const auto &direction=fragment.direction;
    if (faces.empty()) return {};
    const int scratch=int(vertices.size());
    Vector3 mass,average;
    float area=0.f;
    for (const auto &f:faces) {
        const auto &a=world[f.v[0]], &b=world[f.v[1]], &c=world[f.v[2]];
        float weight=(b-a).cross(c-a).length()*.5f;
        mass+=(a+b+c)*(weight/3.f);
        average+=(c-a).cross(b-a)*.5f;
        area+=weight;
    }
    if (area<.00021f || !std::isfinite(area)) return {};
    mass/=area;
    if (average.dot(direction)<0.f) average=-average;
    Vector3 outward=(average.normalized()*.76f+direction*.48f).normalized();
    if (outward.length_squared()<.91f) outward=direction;
    Vector3 east=outward.cross(std::abs(outward.y)<.79f?Vector3(0,1,0):Vector3(1,0,0)).normalized();
    Vector3 north=outward.cross(east);
    float span=std::sqrt(area*.318309886f);
    float depth=std::min(fragment.thickness,std::max(.011f,.827f*span));
    Vector3 center=mass-outward*(depth*.412f);
    std::unordered_map<uint64_t,int> ids;
    std::unordered_map<uint64_t,Lip> rim;
    struct Slice { int cap,a=-1,b=-1,c=-1; };
    std::unordered_map<int,Slice> back;
    std::vector<Face> core;
    auto lining=[&](int k, Vector3 p,Vector3 n,float z,float layer,float t) {
        auto body=projected(vertices[k],p,n.normalized());
        Vector3 u=p-center;
        body.uv2=Vector2(u.dot(east),u.dot(north));
        body.uv=body.uv2/std::max(.017f,span);
        body.color=Color(z,layer,.51f+t*.412f,.91f);
        return add_vertex(body,p);
    };
    auto bind=[&](int original) {
        Vector3 p=world[original],delta=p-mass;
        auto found=ids.emplace(weld(delta),original);
        int k=found.first->second;
        if (!found.second) return k;
        float t=fibre(p);
        Vector3 n=normal(vertices[k]);
        Vector3 inside=(outward*.76f+n*.24f).normalized();
        Vector3 end=mass+delta*(.671f+.113f*t)-inside*(depth*(.918f+.31f*t));
        int bottom=lining(k,end,-inside+east*t*.56f,.281f+t*.132f,.547f+.33f*t,t);
        back[k]={bottom};
        return k;
    };
    for (const auto &f:faces) {
        int corners[3];
        for (int j=0;j<3;++j) corners[j]=bind(f.v[j]);
        for (int j=0;j<3;++j) {
            int a=corners[j],b=corners[(j+1)%3];
            if (a==b) continue;
            // Preserve the parent index ordering across local workspaces.
            int i=fragment.original[a],k=fragment.original[b];
            uint64_t edge=uint64_t(std::min(i,k))<<32|uint32_t(std::max(i,k));
            if (!rim.erase(edge)) rim.emplace(edge,Lip{a,b,false});
        }
        core.push_back({{back[corners[2]].cap,back[corners[1]].cap,back[corners[0]].cap},f.zone,-1});
    }
    auto side=[&](int k) {
        auto &row=back.at(k);
        if (row.a>=0) return row;
        Vector3 start=world[k],end=world[row.cap];
        Vector3 n=(start-center).slide(outward).normalized();
        if (n.length_squared()<.91f) n=east;
        float t=fibre(start);
        Vector3 layer=start.lerp(end,.36f+t*.13f)+n*(depth*(.049f+.115f*t));
        row.a=lining(k,start,n+outward*.147f,.019f,.61f,t);
        row.b=lining(k,layer,n-outward*t*.376f,.116f+t*.078f,.73f+t*.257f,t);
        row.c=lining(k,end,n-outward*.423f,.26f,.429f+.274f*t,t);
        return row;
    };
    for (const auto &pair:rim) {
        auto a=side(pair.second.a),b=side(pair.second.b);
        core.push_back({{b.a,a.a,a.b},0,-1}); core.push_back({{b.a,a.b,b.b},0,-1});
        core.push_back({{b.b,a.b,a.c},0,-1}); core.push_back({{b.b,a.c,b.c},0,-1});
    }
    Dictionary d;
    d["center"]=center; d["normal"]=outward;
    d["radius"]=span; d["depth"]=depth; d["area"]=area; d["rear"]=fragment.rear;
    // Work on a private copy. Positions on the actor are also used by
    // the neighbouring cut and must remain exact even at a shared rim.
    std::unordered_map<int,int> copies;
    for (auto f:faces) {
        for (auto &k:f.v) {
            auto cp=copies.emplace(k,-1);
            if (cp.second) {
                auto src=vertices[k];
                auto it=ids.find(weld(world[k]-mass));
                src.color.a=(it!=ids.end() && back[it->second].a>=0)?.22f:1.f;
                cp.first->second=add_vertex(src,world[k]);
            }
            k=cp.first->second;
        }
        f.wound=-2;
        core.push_back(f);
    }
    round_tissue(core,0,scratch,true);
    auto border=std::partition(core.begin(),core.end(),[](const Face &f){return f.wound!=-2;});
    std::vector<Face> shell(border,core.end());
    core.erase(border,core.end());
    d["surface"]=mesh_data(shell,true,center);
    d["core"]=mesh_data(core,true,center);
    d["anchor"]=fragment.id;
    return d;
}

void WoundMesh::pieces(const Operation &op,Batch &batch) {
    if (op.harvest.empty() || op.blade==1) return;
    const auto &skin=op.harvest;
    int count=int(skin.size());
    const bool heavy=op.energy>1.63f;
    const int sectors=op.blade==2?3:(heavy?4:2);
    // Offset split planes leave unequal lobes. Connected components keep
    // disjoint parts of the far side from orbiting the main plug.
    std::array<std::unordered_map<uint64_t,int>,8> sets;
    std::vector<int> parent(count);
    std::vector<bool> rear(count);
    std::iota(parent.begin(),parent.end(),0);
    auto root=[&](int i) {
        while (parent[i]!=i) {parent[i]=parent[parent[i]];i=parent[i];}
        return i;
    };
    for (int i=0;i<count;++i) {
        const auto &f=skin[i];
        Vector3 center=(world[f.v[0]]+world[f.v[1]]+world[f.v[2]])/3.f;
        Vector3 q=op.local(center);
        float t=fibre(center);
        float x=q.x/op.rx+.143f*t+.227f*std::cos(op.id+.4f),y=q.y/op.ry-.121f*t-.164f;
        float a=std::atan2(y,x)+.863f*op.id+.23f;
        int sector=int(std::floor(a*(sectors*.15915494f)+1024.f*sectors))%sectors;
        if (op.blade) sector=std::clamp(int((x+1.f)*1.5f),0,2);
        rear[i]=op.through && q.z>op.depth*.5f;
        auto &bank=sets[sector+(rear[i]?4:0)];
        for (int k:f.v) {
            auto it=bank.emplace(weld(world[k]-op.origin),i);
            if (!it.second) parent[root(i)]=root(it.first->second);
        }
    }
    struct Chunk { std::vector<Face> faces; bool back; float area=0; };
    std::unordered_map<int,int> index;
    std::vector<Chunk> groups;
    for (int i=0;i<count;++i) {
        auto inserted=index.emplace(root(i),int(groups.size()));
        if (inserted.second) groups.emplace_back();
        auto &group=groups[inserted.first->second];
        const auto &f=skin[i];
        group.faces.push_back(f);
        const auto &a=world[f.v[0]],&b=world[f.v[1]],&c=world[f.v[2]];
        group.area+=(b-a).cross(c-a).length()*.5f;
        group.back=rear[i];
    }
    std::stable_sort(groups.begin(),groups.end(),[](const Chunk &a,const Chunk &b){return a.area>b.area;});
    auto &jobs=batch.fragments;
    const size_t limit=heavy?8:5;
    jobs.reserve(std::min(limit,groups.size()));
    for (auto &group:groups) {
        if (jobs.size()>=limit || group.area<.00021f) break;
        // These triangles are now separate rigid pieces. A fragment owns
        // just the vertices that it reads, plus its new underside and rim.
        // No worker reads the parent while later cuts grow its buffers.
        auto &job=jobs.emplace_back();
        job.surface.instantiate();
        auto &dst=*job.surface.ptr();
        dst.transforms=transforms;
        job.faces=std::move(group.faces);
        job.rear=group.back;
        job.direction=group.back?op.path:-op.path;
        job.thickness=op.blade?.0283f:(heavy?.091f:.054f);
        if (op.through) job.thickness=std::min(job.thickness,op.depth*.433f);
        job.id=op.id+int(group.back);
        size_t room=job.faces.size()*5+128;
        dst.vertices.reserve(room); dst.world.reserve(room); dst.remap.reserve(room);
        job.original.reserve(job.faces.size()+32);
        for (auto &f:job.faces) for (int &k:f.v) {
            if (remap[k]<0) {
                job.original.push_back(k);
                remap[k]=dst.add_vertex(vertices[k],world[k]);
            }
            k=remap[k];
        }
        for (int k:job.original) remap[k]=-1;
    }
    if (jobs.empty()) return;
    auto build=[](void *data,uint32_t k) {
        auto &job=static_cast<Fragment *>(data)[k];
        job.data=job.surface->carve(job);
    };
    auto *pool=WorkerThreadPool::get_singleton();
    int n=int(jobs.size());
    if (pool) batch.task=pool->add_native_group_task(build,jobs.data(),n,std::min(3,n),true);
    if (batch.task<0) for (int k=0;k<n;++k) build(jobs.data(),k);
}

void WoundMesh::Batch::finish() {
    if (task>=0) {
        WorkerThreadPool::get_singleton()->wait_for_group_task_completion(task);
        task=-1;
    }
}

Array WoundMesh::collect(Batch &batch) {
    batch.finish();
    Array result;
    for (const auto &job:batch.fragments) if (!job.data.is_empty()) {
        result.push_back(job.data);
        ++peeled;
        area_removed+=double(job.data["area"]);
    }
    return result;
}
}
