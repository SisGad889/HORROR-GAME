extends RefCounted
## One continuous skin throughout carry, firing, reloading and grip changes.
const Data=preload("res://combat/view/fps_data.gd")
const LIB:Data=preload("res://combat/models/fps/Hands.res")
const SURFACE=preload("res://combat/view/fps_surface.gdshader")
const HAND=28
const RIGHT=56
const BIND=90
const DISTAL:=[4,9,14,19,23]
const LENGTH:=.296183
const UPPER:=.199642
var skeleton:Skeleton3D
var mesh:MeshInstance3D
var glove:=ShaderMaterial.new()
var metal:=ShaderMaterial.new()
var by_node:=PackedInt32Array()
var current:Array[Transform3D]=[]


func material(target:ShaderMaterial,cloth:bool,stage:Node) -> void:
    target.shader=SURFACE
    target.set_shader_parameter("fabric",cloth)
    if cloth:
        target.set_shader_parameter("diffuse_map",preload("res://combat/models/fps/arms_diffuse.png"))
        target.set_shader_parameter("normal_map",preload("res://combat/models/fps/arms_normal.png"))
        target.set_shader_parameter("reflectance_map",preload("res://combat/models/fps/arms_specularGlossiness.png"))
        target.set_shader_parameter("cavity_map",preload("res://combat/models/fps/arms_occlusion.png"))
        target.set_shader_parameter("spatters",preload("res://combat/effects/Spatter.png"))
    else:
        target.set_shader_parameter("diffuse_map",preload("res://combat/models/fps/Material_diffuse.png"))
        target.set_shader_parameter("normal_map",preload("res://combat/models/fps/Material_normal.png"))
        target.set_shader_parameter("reflectance_map",preload("res://combat/models/fps/Material_specularGlossiness.png"))
    if stage:stage.get_node("Reflections").register(target)


func pistol(parent:Node3D) -> Node3D:
    var weapon:=Node3D.new()
    weapon.name="Pistol"
    parent.add_child(weapon)
    for label:String in ["Frame","Trigger","Slide","Magazine"]:
        var part:=MeshInstance3D.new()
        part.name=label
        part.mesh=LIB.parts[label]
        part.layers=2
        part.material_override=metal
        weapon.add_child(part)
    return weapon


func setup(parent:Node3D,stage:Node) -> void:
    skeleton=Skeleton3D.new()
    mesh=MeshInstance3D.new()
    material(glove,true,stage)
    material(metal,false,stage)
    skeleton.name="PlayerSkeleton"
    by_node.resize(BIND)
    by_node.fill(-1)
    current.resize(BIND)
    current.fill(Transform3D.IDENTITY)
    for k in LIB.nodes.size():
        var node:=LIB.nodes[k]
        by_node[node]=k
        skeleton.add_bone(LIB.names[k])
        skeleton.set_bone_parent(k,LIB.parents[k])
        var rest:=LIB.frame("Idle",.0,node)
        if node in [12,13,14,15,16,17,19,20,21,22,23,24]:
            rest=LIB.frame("Idle",.0,node-1).affine_inverse()*rest
        skeleton.set_bone_rest(k,rest)
    skeleton.reset_bone_poses()
    parent.add_child(skeleton)
    mesh.name="Gloves"
    mesh.layers=2
    mesh.mesh=LIB.parts.Skin
    mesh.material_override=glove
    mesh.skin=LIB.skin
    mesh.skeleton=NodePath("..")
    mesh.custom_aabb=AABB(Vector3(-1.,-1.6,-1.62),Vector3(2.,2.8,2.4))
    skeleton.add_child(mesh)


func lantern_only() -> void:
    # Both sleeves live on one surface. Its disconnected triangles keep
    # the original vertex data, skin weights, normals and bone indices.
    var arrays:Array=LIB.parts.Skin.surface_get_arrays(0)
    var bones:PackedInt32Array=arrays[Mesh.ARRAY_BONES]
    var weights:PackedFloat32Array=arrays[Mesh.ARRAY_WEIGHTS]
    var faces:PackedInt32Array=arrays[Mesh.ARRAY_INDEX]
    var left:=PackedInt32Array()
    var stride:int=bones.size()/arrays[Mesh.ARRAY_VERTEX].size()
    for k in range(0,faces.size(),3):
        var index:=faces[k]*stride
        while weights[index]==.0:index+=1
        var node:=LIB.nodes[LIB.skin.get_bind_bone(bones[index])]
        if (node>=11 and node<=17) or (node>=HAND and node<=HAND+24):
            left.append(faces[k])
            left.append(faces[k+1])
            left.append(faces[k+2])
    arrays[Mesh.ARRAY_INDEX]=left
    var sleeve:=ArrayMesh.new()
    sleeve.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
    mesh.mesh=sleeve


func apply_chain(first:int,pose:Transform3D,values:Array[Transform3D]) -> void:
    # Drive the independent IK control through a rigid wrist transform.
    # Finger joint positions and scales are immutable for the life of the rig.
    var wrist:=pose*values[first]
    skeleton.set_bone_pose(by_node[first],wrist)
    current[first]=wrist
    for i in range(first+1,first+25):
        var joint:=by_node[i]
        var b:=values[i].basis
        skeleton.set_bone_pose_rotation(joint,b.get_rotation_quaternion())
        current[i]=current[LIB.nodes[LIB.parents[joint]]]*Transform3D(b,skeleton.get_bone_rest(joint).origin)


func arm(first:int,pose:Transform3D,values:Array[Transform3D]) -> void:
    var prev:=Transform3D.IDENTITY
    for i in range(first,first+7):
        var at:=pose*values[i]
        skeleton.set_bone_pose(by_node[i],prev.affine_inverse()*at)
        current[i]=at
        prev=at


func sample(key:String,t:float) -> Array[Transform3D]:
    var set_:Array[Transform3D]=[]
    set_.resize(BIND)
    for i in BIND:set_[i]=LIB.frame(key,t,i)
    return set_


func tip(left:bool,digit:int) -> Vector3:
    var root:=HAND if left else RIGHT
    var joint:int=root+DISTAL[digit]
    return skeleton.global_transform*current[joint+1].origin

