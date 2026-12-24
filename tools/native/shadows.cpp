#include "shadows.hpp"
#include <godot_cpp/classes/mesh.hpp>
#include <godot_cpp/core/class_db.hpp>

namespace viscera {
void LampReach::_bind_methods() {
    ClassDB::bind_method(D_METHOD("setup","data","moving"),&LampReach::setup);
    ClassDB::bind_method(D_METHOD("layers","bounds"),&LampReach::layers);
    ClassDB::bind_method(D_METHOD("watch","surface"),&LampReach::watch);
    ClassDB::bind_method(D_METHOD("forget","surface"),&LampReach::forget);
    ClassDB::bind_method(D_METHOD("update_moving"),&LampReach::update_moving);
    ClassDB::bind_method(D_METHOD("bind_section","index","data","binding"),&LampReach::bind_section);
    ClassDB::bind_method(D_METHOD("pose","current"),&LampReach::pose);
}

bool LampReach::setup(const PackedVector4Array &data,int moving) {
    mobile=all=moving;
    sources.clear();
    for (auto &item:moving_meshes) item.mask=0;
    int index=0;
    auto vec=[](Vector4 v) {return Vector3(v.x,v.y,v.z);};
    while (index+2<=data.size()) {
        auto center=data[index++],config=data[index++];
        int n=int(config.y);
        if (n<0 || n>(data.size()-index)/6) return false;
        Lamp lamp{vec(center),center.w*center.w,int(config.x),{}};
        all|=lamp.channel;
        for (int j=0;j<n;++j) {
            Blocker wall;
            Vector3 origin=vec(data[index++]);
            for (auto &edge:wall.edge) {
                auto p=data[index++];
                edge.n=vec(p);
                edge.distance=p.w+edge.n.dot(origin);
            }
            lamp.walls.push_back(wall);
        }
        sources.push_back(std::move(lamp));
    }
    return index==data.size() && !sources.empty();
}

bool LampReach::Blocker::covers(Vector3 c,Vector3 h) const {
    for (const auto &e:edge)
        if (e.n.dot(c)+e.n.abs().dot(h)>e.distance-.0005f) return false;
    return true;
}

int LampReach::layers(AABB box) const {
    const Vector3 c=box.get_center(),h=box.size*.5f+Vector3(.099f,.099f,.099f);
    int result=mobile;
    for (const Lamp &lamp:sources) {
        if (result&lamp.channel) continue;
        Vector3 delta=((lamp.position-c).abs()-h).max(Vector3());
        if (delta.length_squared()>lamp.range2) continue;
        bool blocked=false;
        for (const Blocker &wall:lamp.walls) {
            if (wall.covers(c,h)) { blocked=true; break; }
        }
        if (!blocked) result|=lamp.channel;
    }
    return result;
}

void LampReach::watch(MeshInstance3D *surface) {
    if (!surface) return;
    const auto id=surface->get_instance_id();
    for (const auto &entry:moving_meshes) if (entry.id==id) return;
    moving_meshes.push_back({id,{},0});
}

void LampReach::forget(MeshInstance3D *surface) {
    if (!surface) return;
    const auto id=surface->get_instance_id();
    for (auto it=moving_meshes.begin();it!=moving_meshes.end();++it) if (it->id==id) {
        moving_meshes.erase(it);
        return;
    }
}

void LampReach::update_moving() {
    // IDs survive the removal callback without retaining fragments. Read
    // both bounds and render transform: a resting drum can still deform.
    for (auto &entry:moving_meshes) {
        auto *surface=static_cast<MeshInstance3D *>(ObjectDB::get_instance(entry.id));
        if (!surface || !surface->is_visible_in_tree() || surface->get_mesh().is_null()) continue;
        const AABB box=surface->get_global_transform_interpolated().xform(surface->get_aabb());
        if (!entry.mask || box!=entry.previous) {
            entry.mask=layers(box);
            entry.previous=box;
        }
        if (surface->get_layer_mask()!=entry.mask) surface->set_layer_mask(entry.mask);
    }
}

void LampReach::bind_section(int index,const Array &data,const PackedInt32Array &binding) {
    if (index<0 || index>4096) return;
    if (index>=int(sections.size())) sections.resize(index+1);
    auto &list=sections[index].joints;
    list.clear();
    if (data.size()!=Mesh::ARRAY_MAX) return;
    PackedVector3Array positions=data[Mesh::ARRAY_VERTEX];
    PackedInt32Array ids=data[Mesh::ARRAY_BONES];
    PackedFloat32Array weights=data[Mesh::ARRAY_WEIGHTS];
    if (ids.size()!=positions.size()*4 || weights.size()!=ids.size()) return;
    const auto *bones=ids.ptr();
    const auto *w=weights.ptr();
    const auto *v=positions.ptr();
    std::vector<AABB> bounds(binding.size());
    std::vector<bool> live(binding.size());
    for (int i=0;i<ids.size();++i) if(w[i]>0.f) {
        int j=bones[i];
        if (j<0 || j>=binding.size()) return;
        if (live[j]) bounds[j].expand_to(v[i/4]);
        else { bounds[j].position=v[i/4]; live[j]=true; }
    }
    for (int j=0;j<binding.size();++j) if (live[j])
        list.push_back({binding[j],bounds[j].get_center(),bounds[j].size*.5f});
}

PackedInt32Array LampReach::pose(const Array &current) {
    frames.resize(current.size());
    for (int i=0;i<current.size();++i) frames[i]=current[i];
    skin_masks.resize(int(sections.size()));
    auto *mask=skin_masks.ptrw();
    for (auto &section:sections) {
        Vector3 lo,hi;
        bool first=true;
        // A weighted vertex stays inside the convex hull of all its
        // bone transforms, so their union box also encloses the blend.
        for (const Joint &joint:section.joints) {
            if (joint.id<0 || joint.id>=int(frames.size())) {first=true; break;}
            const auto &xf=frames[joint.id];
            Vector3 c=xf.xform(joint.center),h;
            for (int k=0;k<3;++k) h[k]=xf.basis.rows[k].abs().dot(joint.half);
            lo=first?c-h:lo.min(c-h);
            hi=first?c+h:hi.max(c+h);
            first=false;
        }
        if (first) { *mask++=all; continue; }
        AABB box(lo,hi-lo);
        *mask++=layers(section.has_previous?box.merge(section.previous):box);
        section.previous=box;
        section.has_previous=true;
    }
    return skin_masks;
}
} // namespace viscera
