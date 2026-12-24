#include "wounds.hpp"
#include <algorithm>
#include <unordered_map>

namespace viscera {
namespace {
float stria(Vector3 p) {
    return .39f*std::sin(34.f*p.x-29.54f*p.y+11.72f*p.z)
          +.36f*std::cos(59.3f*p.y+28.6f*p.x-46.14f*p.z)
          +.25f*std::sin(93.7f*p.z+131.6f*p.y-23.4f*p.x);
}
uint64_t seam(Vector3 p) {
    auto part=[](float val){return uint64_t(int64_t(std::llround(val*65536.f))&0x1fffff);};
    return part(p.x)|(part(p.y)<<21)|(part(p.z)<<42);
}
}

void WoundMesh::orbital(Operation &op) {
    if (op.eye>=0) op.lost|=1<<op.eye;
    if (op.tooth) return;
    for (const Cell &tile:cells) {
        if (tile.material!=EYE || tile.faces.empty()) continue;
        int eye=tile.faces.front().zone-50;
        if (op.lost&(1<<eye)) continue;
        // The socket has to be opened first. A glancing impact on a brow
        // does not destroy the moving eyeball underneath an intact lid.
        auto q=op.local(tile.bounds.get_center());
        if (q.z+.069f<op.front || q.z-.069f>op.back) continue;
        float x=q.x/(op.rx+.046f),y=q.y/(op.ry+.046f);
        if (x*x+y*y>1.17f) continue;
        int clipped=0,samples=0;
        for (size_t j=0;j<tile.faces.size();j+=7) {
            q=op.local(world[tile.faces[j].v[0]]);
            float r=q.x*q.x/(op.rx*op.rx)+q.y*q.y/(op.ry*op.ry);
            if (r<1.f && q.z>op.front && q.z<op.back) ++clipped;
            ++samples;
        }
        if (clipped*9>=samples) op.lost|=1<<eye;
    }
}

// Blind wounds preserve a negative impression of the excised surface.
// Every mouth of a merged wound keeps its own walls. No triangles span
// the entire fossa, even after cutting a crescent around a cheekbone.
void WoundMesh::bed(Operation &op) {
    auto &tile=cells[cavity];
    tile.dirty=true;
    const bool osseous=op.zone==1 || op.zone==2;
    const bool brain=op.zone==1 && op.entry.node.p.y>1.557f;
    const float span=std::min(.404f,std::max(.031f,op.depth));
    const auto offset=Vector3(.191f,-.317f,.147f);
    struct Layer {
        Vector3 inward;
        int edge=-1,rind=-1,deglove=-1,fat=-1,muscle=-1,connect=-1,base=-1,tip=-1;
    };
    std::unordered_map<uint64_t,Layer> bank;
    bank.reserve(op.floor.size()+op.lips.size());
    auto key=[&](int k) {return seam(world[k]-op.origin);};
    for (const auto &lip:op.lips) {
        auto n=(normal(vertices[lip.a])+normal(vertices[lip.b])).normalized();
        auto tangent=world[lip.b]-world[lip.a];
        auto dir=tangent.cross(n);
        bank[key(lip.a)].inward+=dir;
        bank[key(lip.b)].inward+=dir;
    }
    const int first=int(vertices.size());
    std::vector<Vector3> normals;
    normals.reserve(op.floor.size()+op.lips.size()*8);
    auto grow=[&](int k, Vector3 pos, Vector3 n,float z,float layer,float t,float kind) {
        auto v=projected(vertices[k],pos,n.normalized());
        // Aligned rest-space coordinates remain stable across skinning and
        // texture seams. Texture direction distinguishes muscle from bone.
        Vector3 u=vertices[k].p;
        v.uv=Vector2(u.y*.91f+u.z*.716f,u.x-u.z*.617f)*4.56f;
        v.uv2=Vector2(u.x+.47f*u.z,u.y-.39f*u.z);
        v.color=Color(std::clamp(z,.0f,1.f),std::clamp(layer,.0f,1.f),.51f+t*.464f,kind);
        normals.push_back(normal(v));
        return add_vertex(v,pos);
    };
    auto face=[&](int a,int b,int c) {
        if (a==b || b==c || c==a) return;
        auto n=(world[c]-world[a]).cross(world[b]-world[a]);
        if (n.length_squared()<=1.e-19f) return;
        if (n.dot(normals[a-first]+normals[b-first]+normals[c-first])<0.f) std::swap(b,c);
        tile.faces.push_back({{a,b,c},op.zone,op.id});
    };
    auto floor_at=[&](int k) {
        Layer &row=bank[key(k)];
        if (row.base>=0) return row.base;
        Vector3 p=world[k],outward=normal(vertices[k]);
        Vector3 skin=vertices[k].p;
        float band=stria(skin*.79f+offset), rip=stria(skin*1.336f);
        auto facing=op.path;
        if (outward.dot(op.path)>-.035f) facing=(op.path-outward*.673f).normalized();
        float z=span*(.745f+.194f*band+.074f*rip);
        if (brain) z*=.886f+.043f*std::cos((skin.y+.037f*rip)*237.f);
        Vector3 bottom=p+facing*z;
        Vector3 n=outward*.41f-op.path*.79f+op.x*(band*.73f)+op.y*(rip*.63f);
        row.base=grow(k,bottom,n,.84f+.088f*rip+.031f*band,.413f+.29f*band,rip,brain?.116f:1.f);
        return row.base;
    };
    for (const auto &f:op.floor) {
        int a=floor_at(f.v[0]),b=floor_at(f.v[1]),c=floor_at(f.v[2]);
        face(a,b,c);
    }
    auto side=[&](int k) {
        int below=floor_at(k);
        Layer &row=bank.at(key(k));
        if (row.edge>=0) return row;
        Vector3 top=world[k],root=world[below],coat=normal(vertices[k]),u=vertices[k].p;
        Vector3 inward=row.inward.normalized();
        if (inward.length_squared()<.91f) inward=(op.origin-top).slide(coat).normalized();
        Vector3 tangent=coat.cross(inward).normalized();
        float grain=stria(u*.783f+offset),fold=stria(u*1.13f),pull=stria(u*1.32f-offset);
        float scale=std::min(.041f,std::min(op.ry*.448f,span*.166f));
        auto n=inward*.51f+coat*.77f;
        row.edge=grow(k,top,n,.016f,.62f+.25f*grain,fold,1.f);
        auto lip=top.lerp(root,.018f)+inward*scale*(.472f+.371f*pull)
                +coat*scale*(.191f+.397f*fold)+tangent*scale*(.19f*pull);
        row.rind=grow(k,lip,coat*.793f+inward*(.42f+.66f*grain)+tangent*pull,
                .047f+.034f*grain,.57f+.361f*grain,pull,.943f);
        auto layer=top.lerp(root,.088f+.042f*grain)+inward*scale*(.614f+.378f*fold);
        row.deglove=grow(k,layer,inward+coat*(.16f+.57f*pull),.121f+.087f*fold,
                 .726f+.14f*pull,grain,.79f);
        auto fat=top.lerp(root,.176f+.077f*fold)+inward*scale*(.352f+.42f*pull);
        row.fat=grow(k,fat,inward+coat*(.36f+.38f*grain)+tangent*fold,.219f+.066f*grain,
                    .87f+.11f*fold,pull,osseous && fold>-.31f?.057f:.651f);
        auto muscle=top.lerp(root,.298f+.129f*fold)+inward*scale*(.687f+.558f*grain);
        row.muscle=grow(k,muscle,inward+coat*(.45f+.33f*grain)+tangent*(.43f*fold),
                    .353f+.09f*pull,.43f+.41f*pull,fold,osseous && fold>.06f?.072f:.846f);
        auto fascia=top.lerp(root,.643f+.143f*grain)+inward*scale*(.961f+.57f*fold);
        row.connect=grow(k,fascia,inward+coat*(.55f-.34f*fold)-tangent*grain,
                    .627f+.093f*fold,.572f+.234f*grain,pull,brain?.127f:.962f);
        if (grain+.433f*pull>.297f) {
            auto end=lip+inward*(scale*(.33f+.486f*grain))+coat*(scale*pull)+tangent*scale*.41f*fold;
            row.tip=grow(k,end,inward+coat*.73f+tangent*.66f*grain,.08f+.049f*fold,.71f,grain,.74f);
        }
        return row;
    };
    for (const auto &e:op.lips) {
        auto a=side(e.a),b=side(e.b);
        auto strip=[&](int a0,int b0,int a1,int b1){
            face(a0,b0,a1); face(b0,b1,a1);
        };
        strip(a.edge,b.edge,a.rind,b.rind);
        strip(a.rind,b.rind,a.deglove,b.deglove);
        strip(a.deglove,b.deglove,a.fat,b.fat);
        strip(a.fat,b.fat,a.muscle,b.muscle);
        strip(a.muscle,b.muscle,a.connect,b.connect);
        strip(a.connect,b.connect,a.base,b.base);
        if (a.tip>=0 && b.tip>=0) strip(a.rind,b.rind,a.tip,b.tip);

    }
}
}

