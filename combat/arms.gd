extends RefCounted
## The same two skinned arms serve all items. A grip is a rigid wrist
## target and a sequence of joint rotations, never a resized hand.
const Stride=preload("res://combat/stride.gd")
const Avatar=preload("res://combat/view/avatar.gd")
const Arm=preload("res://combat/view/limb.gd")
const Recoil=preload("res://combat/recoil.gd")
const LIB=Avatar.LIB
const BLADE=preload("res://combat/models/Knife.glb")
const WHEEL=preload("res://combat/models/Revolver.glb")
const CASE=preload("res://combat/models/Case.glb")
const STEEL=preload("res://combat/models/tempered.gdshader")
const FOREARM:=Avatar.LENGTH
const UPPER:=Avatar.UPPER
var avatar:=Avatar.new()
var primary:=Arm.new(1.)
var assisting:=Arm.new(-1.)
var camera:Camera3D
var torch:Node3D
var models:Array[Node3D]=[]
var edge:=ShaderMaterial.new()
var steel:=ShaderMaterial.new()
var revolver:=ShaderMaterial.new()
var live_round:=ShaderMaterial.new()
var case_mesh:Mesh
var displaying:=false
var active:=-1
var blood:=.0
var blade_length:=.0
var age:=.0
var handshake:=.0
var hold:Array[Transform3D]=[]
var lamp:Array[Transform3D]=[]
var left_pose:Array[Transform3D]=[]
var carry:=Transform3D.IDENTITY
var solo_lead:=Vector3.ZERO
var phase:=.0
var stride:=.0
var _right_load:=Vector3.ZERO
var _left_load:=Vector3.ZERO
var _yield:=Vector3.ZERO
var _support:=.0
var _working:=.0
var _joint_heat:=.0
var _pending:=false


func _steel(target:ShaderMaterial,stage:Node) -> void:
    target.shader=STEEL
    target.set_shader_parameter("hide_normal",preload("res://assets/player/hide_normal.jpg"))
    target.set_shader_parameter("worn",preload("res://assets/player/Abrasion.jpg"))
    if stage:stage.get_node("Reflections").register(target)


func _metal(target:ShaderMaterial,stage:Node,cartridge:bool) -> void:
    target.shader=preload("res://combat/models/ordnance.gdshader")
    target.set_shader_parameter("wear",preload("res://assets/player/Abrasion.jpg"))
    target.set_shader_parameter("cartridge",cartridge)
    target.set_shader_parameter("base_map",preload("res://combat/models/maps/python_d.png"))
    target.set_shader_parameter("metalwork",preload("res://combat/models/maps/python_n.png"))
    if stage:stage.get_node("Reflections").register(target)


func prop(source:PackedScene,parent:Node3D,metal:ShaderMaterial) -> Node3D:
    var body:Node3D=source.instantiate()
    parent.add_child(body)
    for part:MeshInstance3D in body.find_children("*","MeshInstance3D",true,false):
        part.layers=2
        part.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_ON
        if str(part.name).begins_with("Round"):
            part.material_override=live_round
        else:
            part.material_override=metal
    return body


func prepare(parent:Node3D,stage:Node) -> void:
    displaying=DisplayServer.get_name()!="headless"
    avatar.setup(parent,stage)
    _steel(steel,stage)
    _steel(edge,stage)
    _metal(revolver,stage,false)
    _metal(live_round,stage,true)
    var casing:=CASE.instantiate()
    case_mesh=casing.get_node("Brass").mesh
    casing.free()
    models.append(avatar.pistol(parent))
    if stage and stage.has_node("Loadout"):
        # Keep the Gallery's slot indices without mounting its knife.
        var empty:=Node3D.new()
        parent.add_child(empty)
        models.append(empty)
        avatar.lantern_only()
        avatar.mesh.hide()
    else:
        models.append(prop(BLADE,parent,edge))
    models.append(prop(WHEEL,parent,revolver))
    for model in models:model.hide()
    var neutral:=avatar.sample("Idle",.0)
    lamp=avatar.sample("LanternHand",.0)
    left_pose=neutral.duplicate()
    hold=neutral.duplicate()


func setup(stage:Node) -> void:
    camera=stage.get_node("Player/Eyes")
    torch=camera.get_node("Grip")
    torch.set_southpaw(true)
    torch.glove.visible=false
    torch.lens_rest=Vector3(-.153,-.086,-.452)
    torch.barrel.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_ON
    torch.beam.shadow_caster_mask=1
    torch.placed.connect(_follow_lamp)
    prepare(camera,stage)


func contact(_amount:float,handling:float) -> float:
    return handshake*(1.-handling)


func _cycle(key:String,time:float,node:int) -> Transform3D:
    var length:=LIB.duration(key)
    var t:=fposmod(time,length)
    var sample:=LIB.frame(key,t,node)
    # The author exported the last distinct key instead of duplicating
    # the initial frame. Close the loop over the last two samples.
    if t<length-.0333:return sample
    return sample.interpolate_with(LIB.frame(key,.0,node),smoothstep(length-.0333,length,t))


func begin(dt:float,id:int,support:float,aim:float,speed:float,step:float,shot_time:float,
           reloading:bool,reload_key:String,t:float,handling:float,weight:=1.) -> void:
    phase+=dt
    stride=step/TAU*LIB.duration("Walk")
    _support=smoothstep(.04,.956,support)
    _working=handling
    if id<0:return
    var idle:=_cycle("Idle",phase,0)
    var solo:=_cycle("Solo_Idle",phase,0)
    var gait:=_cycle("Walk",stride,0)
    var enter:=smoothstep(.0,.69,speed)
    var walk:=solo.interpolate_with(idle,_support).interpolate_with(gait,enter)
    # The donor rotates almost five degrees around its own arm. The
    # shooter compensates at the wrist, more closely as sights align.
    # Retain this arc as translation, reserving bore lag for the solver.
    var factor:=.815*(1.-aim)*(1.-handling)*weight
    var arc:=Vector3(.0,.072,-.194)
    var impulse:=walk.basis*arc-arc
    var steady:=lerpf(.089,.72,maxf(_support,enter))
    var guide:=Basis.IDENTITY.slerp(walk.basis,factor*steady)
    carry=Transform3D(guide,(walk.origin+impulse*(1.-steady))*factor)
    solo_lead=_cycle("Solo_Idle",phase,1).origin
    if shot_time<LIB.duration("Solo_Fire"):
        var pull:=LIB.frame("Solo_Fire",shot_time,1)
        solo_lead=solo_lead.lerp(pull.origin,1.-smoothstep(.21,.41,shot_time))
    if id==0:
        if reloading:
            hold=avatar.sample(reload_key,t)
            carry=hold[0]
        elif shot_time<LIB.duration("Fire"):
            # Fire contains forearm and grip articulation. Its global pitch
            # and translation were removed at import to avoid doubling kick.
            hold=avatar.sample("Fire",shot_time)
        else:
            hold=avatar.sample("Idle",fposmod(phase,LIB.duration("Idle")))
            if enter>.0:
                for i in [11,12,13,14,15,16,17,18,19,20,21,22,23,24,28,56]:
                    hold[i]=hold[i].interpolate_with(_cycle("Walk",stride,i),enter)
    else:
        hold=avatar.sample("Knife" if id==1 else "Wheel",.0)


func present_offset(id:int,pose:Transform3D,grip:float,lower:float,put_away:bool) -> Transform3D:
    if id!=0:return pose
    var result:=pose*carry
    if lower>.0 and grip<1.:
        var key:="Solo_Hide" if put_away else "Solo_Unhide"
        var t:=(lower if put_away else 1.-lower)*LIB.duration(key)
        var sweep:=LIB.frame(key,t,0)
        # A longer slide and a different pivot in the donor motion require
        # only a rigid wrist-frame transfer. No donor mesh or bone is used.
        result=result.interpolate_with(result*sweep,(1.-grip)*.71)
    return result


func react(motion:Recoil,id:int,stride_motion:Stride=null) -> void:
    var load:=motion.elbow.offset
    var lean:=Vector3(-motion.balance.x,-.4*absf(motion.balance.x),motion.balance.z)*.027
    var bias:=motion.trunk.offset
    var sway:=Vector3(-bias.y,-bias.x,bias.y*.58)
    primary.shoulder_shift=load*.64+sway*.18+lean
    assisting.shoulder_shift=load*(.53*motion.held)+sway*.16+lean
    primary.bend=sway*1.52+Vector3(load.z*2.7,-load.y*1.5,load.x*1.7)
    assisting.bend=sway*1.19-Vector3(load.z*2.4,-load.y*1.61,load.x*1.6)*motion.held
    if stride_motion:
        primary.shoulder_shift+=stride_motion.shoulder.offset
        assisting.shoulder_shift+=stride_motion.shoulder.offset
        primary.bend+=stride_motion.right_pole
        assisting.bend+=stride_motion.left_pole
    _right_load=motion.body.main_force if id!=1 else Vector3.ZERO
    _left_load=motion.body.off_force
    _yield=motion.wrist.offset if id!=1 else Vector3.ZERO
    _joint_heat=motion.slip


func squeeze(id:int,pressure:float,shot_time:float) -> float:
    if id!=0 or shot_time>=LIB.duration("Solo_Fire"):return pressure
    var joint:=LIB.frame("Solo_Fire",shot_time,1)
    var pull:=clampf(absf(joint.basis.get_euler().z)/.416,.0,1.)
    return maxf(pressure,pull*(1.-_support))


func _press(id:int,pull:float) -> void:
    if id==1:return
    var key:="PistolPull" if id==0 else "WheelPull"
    for i in [58,59,60]:
        hold[i].basis=hold[i].basis.slerp(LIB.frame(key,.0,i).basis,pull)


func present(id:int,pose:Transform3D,tension:float,pull:float,reach:float,dt:float) -> void:
    if active!=id:
        if active!=-1:models[active].hide()
        elif avatar.mesh.mesh!=LIB.parts.Skin:avatar.mesh.mesh=LIB.parts.Skin
        models[id].show()
        active=id
        models[id].reset_physics_interpolation()
    models[id].transform=pose
    _press(id,pull)
    var goal:=primary.resist(dt,pose*hold[56],_right_load,_yield)
    var solo:=((pose.basis*solo_lead)-Vector3(.32,-.15,.84))*.59*(1.-_support)*(1.-_working)
    if id!=0:solo=Vector3.ZERO
    var pressure:=maxf(.0,1.-tension)
    primary.bend.y-=.088*pressure*(1.-reach)
    primary.bend.x+=.028*_joint_heat*(1.-_support)
    primary.solve(dt,avatar,hold,goal,_support,solo)
    age+=dt
    if displaying:
        avatar.glove.set_shader_parameter("smear",clampf(blood,.0,1.))
        if id==1 and blade_length>.0:
            edge.set_shader_parameter("age",age)
            edge.set_shader_parameter("cut_length",blade_length)
            edge.set_shader_parameter("edge_wet",clampf(1.0-(age-25.)*.002,.687,1.))


func help(support:float,handling:float) -> void:
    var lower:=maxf(support,handling)
    torch.stow=smoothstep(.0,.55,lower)
    _pending=true


func _follow_lamp(dt:float) -> void:
    if not _pending:return
    _pending=false
    var contact_pose:=models[active].transform if active>=0 else Transform3D.IDENTITY
    var clip:=torch.transform.orthonormalized()
    # Move the palm only after reaching the chest clip. During a reload
    # the left wrist follows the captured magazine hand all the way down.
    var joining:=smoothstep(.16,1.,_support)
    var handling:=smoothstep(.0,.77,_working)
    var u:=maxf(joining,handling)
    var goal:=contact_pose*hold[28]
    var start:=clip*lamp[28]
    var target:=start.interpolate_with(goal,u)
    var amount:=4.*u*(1.-u)
    target.origin+=Vector3(-.061,-.024,-.054)*amount
    var hand_offset:=lamp[28].affine_inverse()
    var grab_offset:=hold[28].affine_inverse()
    if active==2:grab_offset=LIB.frame("Wheel",.0,28).affine_inverse()
    for i in range(11,18):
        left_pose[i]=(hand_offset*lamp[i]).interpolate_with(grab_offset*hold[i],u)
    left_pose[28]=Transform3D.IDENTITY
    for i in range(29,53):
        var joint:=lamp[i]
        joint.basis=joint.basis.slerp(hold[i].basis,u)
        left_pose[i]=joint
    var gap:=target.origin.distance_to(goal.origin)
    handshake=(1.-smoothstep(.001,.036,gap))*joining*(1.-handling)
    var wrist:=assisting.resist(dt,target,_left_load*handshake,_yield*handshake*.64)
    assisting.solve(dt,avatar,left_pose,wrist,handshake,Vector3.ZERO)
    if not avatar.mesh.visible:avatar.mesh.show()


func wet_blade(depth:float,power:float) -> void:
    blade_length=maxf(blade_length,clampf(depth+.017,.041,.219))
    blood=clampf(blood+power*.239,.0,1.21)
    age=.0

