extends RefCounted

const CROWNS:=preload("res://combat/geometry/Enamel.json")
const EYE_RIGHT:=50
const EYE_LEFT:=51
const CROWN_FIRST:=100


static func zone(name:String) -> int:
    if name.begins_with("A") and name.length()>3 and name[2]=="_":
        var pair:=int(name[1])
        if name.ends_with("Palm"):return 20+pair
        if name[3]=="D":return 30+pair
        return 10+pair
    if name.begins_with("Eye"):return EYE_RIGHT+int(name[-1])
    if name.begins_with("Lid"):return 60+int(name[-1])
    if name.begins_with("Brow") or name.begins_with("Ear") or name in ["Skull","LipSuperior"]:return 1
    if name in ["Jaw","Chin","LipInferior"]:return 2
    if name.begins_with("Tongue"):return 3
    if name=="Neck":return 4
    return 0


static func bind_surface(actor:CharacterBody3D,surface:MeshInstance3D,damage:WoundMesh) -> bool:
    var bindings:=PackedInt32Array()
    var anatomy:=PackedInt32Array()
    var names:=PackedStringArray()
    var regions:=PackedVector4Array()
    for i in surface.skin.get_bind_count():
        var name:=surface.skin.get_bind_name(i)
        var bone:int=actor.skeleton.find_bone(name)
        if bone<0:return false
        bindings.append(bone)
        anatomy.append(zone(name))
        names.append(name)
    for k in CROWNS.data.size():
        var centers:Array=CROWNS.data[k].triangles
        for i in range(0,centers.size(),3):
            regions.append(Vector4(centers[i]*.00001,centers[i+1]*.00001,centers[i+2]*.00001,CROWN_FIRST+k))
    var arrays:=[]
    for i in surface.mesh.get_surface_count():
        arrays.append(surface.mesh.surface_get_arrays(i))
    if not damage.configure(arrays,bindings,anatomy,regions):return false
    if not damage.set_skeleton(actor.pose.rest,names):return false
    var spheres:=PackedVector4Array()
    for i in 2:
        var center:Vector3=actor.pose.rest[actor.pose.ids["Eye%d"%i]]
        var radius:float=(.10128 if i==0 else .09982)*actor.pose.size
        spheres.append(Vector4(center.x,center.y,center.z,radius))
    damage.set_globes(spheres)
    return true

