extends RefCounted
## Transport the same surface film across the globe and both moving eyelids.
## Relative rotations avoid a one-frame slip under skeleton interpolation.
const SIZE:=160
var pose
var behavior
var root:int
var materials:Array[ShaderMaterial]=[]
var texture:ImageTexture
var last_image:Image
var centers:=PackedVector3Array()
var bones:=PackedInt32Array()
var turns:=PackedVector4Array()
var uploads:=0


func setup(actor:CharacterBody3D,skin:MeshInstance3D,visible:bool) -> void:
    pose=actor.pose
    behavior=actor.behavior
    root=pose.ids[&"Skull"]
    if not visible:return
    for i in 2:
        for part in ["Eye","LidUpper","LidLower"]:
            bones.append(pose.ids[part+str(i)])
        centers.append(pose.rest[bones[3*i]])
    turns.resize(6)
    for i in [1,2]:
        var material:ShaderMaterial=skin.get_surface_override_material(i)
        material.set_shader_parameter("sockets",centers)
        materials.append(material)


func step(surface:WoundMesh,dt:float) -> void:
    var skull:Basis=pose.frames[root].basis.orthonormalized().transposed()
    var mask:=surface.wash_eyes(skull*Vector3.DOWN,behavior.blink,dt)
    if materials.is_empty():return
    if not mask.is_empty():
        # A detached socket inherits this exact image. Keep the CPU copy
        # rather than making the entire render queue wait on a readback.
        last_image=Image.create_from_data(SIZE*2,SIZE,false,Image.FORMAT_R8,mask)
        if texture:RenderingServer.texture_2d_update(texture.get_rid(),last_image,0)
        else:
            texture=ImageTexture.create_from_image(last_image)
            for material in materials:
                material.set_shader_parameter("eye_film",texture)
                material.set_shader_parameter("eye_wet",true)
        uploads+=1
    if not texture or behavior.lost_eyes==3:return
    for i in 6:
        var rotation:Basis=skull*pose.frames[bones[i]].basis
        var q:=rotation.orthonormalized().get_rotation_quaternion()
        turns[i]=Vector4(q.x,q.y,q.z,q.w)
    for material in materials:material.set_shader_parameter("ocular_turn",turns)
