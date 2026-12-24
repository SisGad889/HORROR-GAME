extends SceneTree
## Inspect the imported meshes with the gameplay materials, pose and skeletons.
## godot --resolution 1280x720 --script tests/grip_views.gd -- --test Revolver fit-revolver
const ARMS:=preload("res://combat/arms.gd")
const RIG:=preload("res://combat/rig.gd")
const DT:=1./60.
var stage:=Node3D.new()
var held:=Node3D.new()
var camera:=Camera3D.new()
var rig:=RIG.new()
var arms:=rig.arms
var action:=rig.action
var passed:=true

class StowedLamp extends Node3D:
    var stow:=.0


func check(ok:bool,message:String) -> void:
    if ok:return
    passed=false
    push_error(message)


func light(where:Vector3,tint:Color,energy:float,radius:float) -> void:
    var lamp:=OmniLight3D.new()
    lamp.light_color=tint
    lamp.light_energy=energy*.288
    lamp.light_size=radius
    lamp.light_specular=.38
    lamp.position=where
    lamp.omni_range=2.1
    lamp.omni_attenuation=2.
    lamp.shadow_enabled=true
    lamp.shadow_blur=1.28
    lamp.shadow_bias=.013
    lamp.shadow_normal_bias=.214
    stage.add_child(lamp)


func studio() -> void:
    root.add_child(stage)
    stage.add_child(held)
    held.physics_interpolation_mode=Node.PHYSICS_INTERPOLATION_MODE_OFF
    root.msaa_3d=Viewport.MSAA_4X
    var env:=Environment.new()
    env.background_mode=Environment.BG_COLOR
    env.background_color=Color("25272a")
    # Broad, neutral reflection for the polished cylinder and blade.
    var reflection:=ProceduralSkyMaterial.new()
    reflection.sky_top_color=Color("858b91")
    reflection.sky_horizon_color=Color("aaa8a3")
    reflection.ground_horizon_color=Color("47494c")
    reflection.ground_bottom_color=Color("2a2825")
    env.sky=Sky.new()
    env.sky.sky_material=reflection
    env.reflected_light_source=Environment.REFLECTION_SOURCE_SKY
    env.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR
    env.ambient_light_color=Color("dddee5")
    env.ambient_light_energy=.152
    env.tonemap_mode=Environment.TONE_MAPPER_ACES
    env.ssao_enabled=true
    env.ssao_radius=.046
    env.ssao_intensity=2.86
    env.ssao_light_affect=.76
    env.ssao_detail=1.56
    var world:=WorldEnvironment.new()
    world.environment=env
    stage.add_child(world)
    light(Vector3(-.264,.402,.043),Color("fff1e0"),.603,.083)
    light(Vector3(.274,.202,.366),Color("e1eaff"),.281,.116)
    light(Vector3(.031,.641,-.54),Color("ffefda"),1.12,.151)
    light(Vector3(-.198,-.267,.237),Color("ffebd4"),.115,.107)
    stage.add_child(camera)
    camera.near=.006
    camera.far=3.
    camera.current=true
    camera.physics_interpolation_mode=Node.PHYSICS_INTERPOLATION_MODE_OFF


func prepare(slot:int) -> void:
    rig.slot=slot
    arms.prepare(held,null)
    arms.torch=StowedLamp.new()
    held.add_child(arms.torch)
    arms.torch.position=Vector3(-.62,-.48,-.41)
    action.attach(arms)
    action.carrier=rig.motion.body
    var hand:=arms.avatar
    check(hand.glove.get_shader_parameter("diffuse_map") is Texture2D,"Missing glove albedo")
    check(hand.metal.get_shader_parameter("normal_map") is Texture2D,"Missing pistol normals")
    check(hand.mesh.skin.get_bind_count()==81,"Missing hand weights")
    check(hand.mesh.material_override==hand.glove,"Missing glove material")
    check(hand.skeleton.get_bone_count()==hand.LIB.nodes.size(),"Incomplete skeleton")
    var paint:ShaderMaterial=[hand.metal,arms.edge,arms.revolver][slot]
    for mesh:MeshInstance3D in arms.models[slot].find_children("*","MeshInstance3D",true,false):
        if mesh==action.speed_loader:
            check(mesh.material_override==arms.steel,"Incorrect loader finish")
            continue
        var expected:=arms.live_round if str(mesh.name).begins_with("Round") else paint
        check(mesh.material_override==expected,"Incorrect weapon material on "+str(mesh.name))


func settle(paired:bool,pull:float,aim:float,loading_at:float) -> void:
    var slot:=rig.slot
    rig.aim=aim
    rig._support=1. if paired else .0
    rig.motion.lift.offset.y=rig._support
    # Sample a fixed instant. No reload event crosses a tick in the studio.
    action.trigger=pull
    action.age=.0 if pull>.0 else 1.
    action.loading=loading_at>.0
    action.handling=1. if action.loading else .0
    action.load_time=loading_at
    action.previous=loading_at
    arms.phase=.0
    arms.primary.initialized=false
    arms.assisting.initialized=false
    for k in 24:
        arms.begin(DT,slot,rig._support,aim,.0,.0,action.age,action.loading,action.reload_key,
            loading_at,action.handling)
        var pose:=rig._idle()
        held.transform=pose.affine_inverse()
        action.drive(slot,pose)
        arms.present(slot,pose,.8,pull,aim,DT)
        arms.help(rig._support,action.handling)
        arms._follow_lamp(DT)
    if slot!=1:
        check(absf(action.triggers[slot].rotation.x)>.1 if pull>.0 else absf(action.triggers[slot].rotation.x)<.001,
            "Trigger pivot failed to follow the finger")
    if paired:
        var wrist:=arms.models[slot].transform*arms.hold[28]
        check(arms.assisting.wrist.distance_to(wrist.origin)<.00001,"Support wrist disconnected")
        check(arms.avatar.current[28].basis.determinant()>.99,"Reflected support hand")
    check(arms.primary.wrist.distance_to(arms.avatar.current[56].origin)<.00001,"Wrist disconnected")


func _initialize() -> void:
    await process_frame
    var args:=OS.get_cmdline_user_args()
    var slot:=["Pistol","Knife","Revolver"].find(args[-2]) if args.size()>=2 else -1
    if slot<0 or not args[-1].is_valid_filename():
        push_error("Specify Pistol, Knife or Revolver and a plate directory name")
        rig.free()
        stage.free()
        camera.free()
        held.free()
        quit(1)
        return
    var folder:="res://.work/plates/"+args[-1]+"/"
    check(DirAccess.make_dir_recursive_absolute(folder)==OK,"Cannot create "+folder)
    studio()
    prepare(slot)
    # Profile, solo grip, braced grip, knuckles, supporting thumb and wrist.
    var z:=-.065 if slot==2 else -.069
    var views:=[
        [Vector3(-.631,-.068,z),Vector3(.0,-.068,z),.248],
        [Vector3(-.124,.077,.376),Vector3(.0,-.061,-.028),36.],
        [Vector3(-.124,.077,.376),Vector3(.0,-.061,-.028),36.],
        [Vector3(.296,-.043,.238),Vector3(.032,-.075,.045),28.4],
        [Vector3(-.283,-.039,.174),Vector3(-.012,-.066,.019),28.3],
        [Vector3(.0,.424,.016),Vector3(.0,-.044,.017),32.]
    ]
    if slot==1:
        views=[
            [Vector3(-.631,.0,-.029),Vector3(.0,.0,-.029),.249],
            [Vector3(-.168,.135,.317),Vector3(.008,.0,.074),32.],
            [Vector3(.253,.202,.202),Vector3(.0,.0,.037),33.],
            [Vector3(.311,.064,-.048),Vector3(.037,.0,.079),27.],
            [Vector3(-.292,.041,.088),Vector3(-.017,.0,.063),23.],
            [Vector3(.0,.376,.052),Vector3(.0,.0,.052),35.]
        ]
    else:
        var finger:=Vector3(.0,-.053,-.097) if slot==0 else Vector3(.0,-.046,-.036)
        var detail:=[finger+Vector3(-.229,-.017,.014),finger,17.]
        views.append(detail)
        views.append(detail)
        # Test magazine withdrawal and cartridge insertion in the live reload pose.
        if slot==0:
            views.append([Vector3(-.588,-.105,-.134),Vector3(.0,-.142,-.013),44.])
            views.append([Vector3(.538,-.123,-.129),Vector3(.0,-.132,-.023),39.])
        else:
            views.append([Vector3(-.387,.128,.281),Vector3(-.04,-.032,-.048),31.])
            views.append([Vector3(-.303,-.136,.247),Vector3(-.04,-.037,-.035),35.])
    if slot!=1:
        # Match the supplied solo side, dorsal, three-quarter rear and right
        # hand-over-hand references. Equal framing preserves the silhouettes.
        var centre:=Vector3(.0,-.074,z)
        var span:=1.22 if slot==2 else 1.
        views.append([centre+Vector3(-.392,.102,.159)*span,centre,32.])
        views.append([centre+Vector3(.429,.018,-.012)*span,centre,32.])
        views.append([Vector3(-.083,.063,.335),Vector3(.0,-.041,-.027),38.])
        views.append([centre+Vector3(.456,.013,.047)*span,centre,32.])
        views.append([centre+Vector3(.447,-.018,-.158)*span,centre,32.])
    var rest:=Vector3.ZERO
    for j in views.size():
        var paired:=j in [2,4,5,8,9,12,13,14] and slot!=1
        var pull:=1. if j==7 else .0
        var loading_at:=.0
        if j==8:loading_at=.917 if slot==0 else 1.243
        if j==9:loading_at=1.078 if slot==0 else 1.387
        settle(paired,pull,1. if j in [2,12] and paired else .0,loading_at)
        camera.projection=Camera3D.PROJECTION_ORTHOGONAL if j==0 else Camera3D.PROJECTION_PERSPECTIVE
        camera.global_position=views[j][0]
        if j==0:camera.size=views[j][2]
        else:camera.fov=views[j][2]
        camera.look_at(views[j][1],Vector3.FORWARD if j==5 else Vector3.UP)
        for k in 5:await process_frame
        await RenderingServer.frame_post_draw
        var image:=root.get_texture().get_image()
        check(image.save_png(folder+"v%02d.png"%j)==OK,"Could not save plate "+str(j))
        if j==6:rest=arms.avatar.tip(false,0)
        if j==7:
            var travel:=rest.distance_to(arms.avatar.tip(false,0))*1000.
            var limit:=Vector2(1.58,1.98) if slot==2 else Vector2(3.2,9.)
            check(travel>limit.x and travel<limit.y,"Trigger fingertip moved %.2f mm"%travel)
            print("Fingertip travel %.2f mm"%travel)
        print("VIEW ",j," size ",image.get_size()," support ",paired," pull ",pull," reload ",loading_at)
    rig.free()
    stage.free()
    quit(0 if passed else 1)
