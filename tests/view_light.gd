extends SceneTree
## Forward+ regression. Run with --script tests/view_light.gd -- --test --combat --stills
## The first plates retain the game camera and optics. The remaining plates
## isolate the view models on black, without fog, bounce from VoxelGI or HUD.
const GALLERY=preload("res://combat/Gallery.tscn")
const BASEMENT=preload("res://Main.tscn")
const Mirrors=preload("res://combat/reflections.gd")
const Rig=preload("res://combat/rig.gd")
var lab:Node3D
var player:CharacterBody3D
var mirrors:Mirrors
var rig:Rig
var folder:=""
var failures:=0


func check(ok:bool,message:String) -> void:
    if ok:return
    failures+=1
    push_error(message)


func step(frames:int) -> void:
    for i in frames:await physics_frame


func capture(tag:String) -> Image:
    await RenderingServer.frame_post_draw
    var image:=root.get_texture().get_image()
    if folder!="":check(image.save_png(folder+tag+".png")==OK,"Save "+tag)
    return image


func place(at:Vector3,yaw:=.0) -> void:
    player.position=at
    player.rotation.y=yaw
    player.reset_physics_interpolation()
    await step(25)


func start(scene:PackedScene) -> void:
    lab=scene.instantiate()
    root.add_child(lab)
    player=lab.get_node("Player")
    await step(8)
    player.enabled=false
    lab.get_node("Hunter").set_physics_process(false)
    await step(24)


func finish() -> void:
    var audio=lab.get_node("Acoustics")
    await audio.stop_and_drain()
    await step(12)
    lab.free()


# Mean byte luminance over the lower half of the frame. Isolating the
# view models removes scene details, film grain and bulb flares.
func luminance(tag:String) -> float:
    var image:=await capture(tag)
    print("Light energy ",tag," ",measure(false)," room ",measure(true)," beam")
    var sum:=.0
    var white:=0
    var count:=0
    for y in range(roundi(image.get_height()*.5),image.get_height(),5):
        for x in range(0,image.get_width(),5):
            var luma:=image.get_pixel(x,y).get_luminance()*255.
            if luma>235.:white+=1
            sum+=luma
            count+=1
    print(tag," mean %.3f, white samples %d"%[sum/count,white])
    check(white<count*.005,tag+" has a blown-out flashlight or cuff")
    return sum/count


func measure(beam:bool) -> float:
    var energy:=.0
    for i in mirrors.patches.size():
        if (i>=Mirrors.PATCHES.size())!=beam:continue
        var lamp:=mirrors.patches[i].lamp
        if lamp.is_visible_in_tree():energy+=lamp.light_energy
    return energy


func original() -> void:
    await start(BASEMENT)
    var grip:=player.get_node("Eyes/Grip")
    check(grip.glove.is_visible_in_tree(),"Original flashlight glove")
    await capture("original")
    player.set_lamp(false)
    await step(6)
    await capture("original-off")
    await finish()


func isolation() -> void:
    for layer:CanvasLayer in lab.find_children("*","CanvasLayer",true,false):layer.hide()
    lab.get_node("Irradiance").hide()
    for item:GeometryInstance3D in lab.find_children("*","GeometryInstance3D",true,false):
        if not (item.layers&Mirrors.VIEW_MODELS):item.hide()
    var env:Environment=lab.get_node("World").environment.duplicate()
    env.volumetric_fog_enabled=false
    env.ssil_enabled=false
    env.ssr_enabled=false
    lab.get_node("World").environment=env
    var bulbs:Node3D=lab.get_node("Corridor/Luminaires")
    bulbs.hide()
    player.set_lamp(false)
    await place(Vector3.ZERO)
    var black:=await luminance("dark")
    check(black<.24,"Unlit hands or weapon emit light")
    check(measure(false)==.0 and measure(true)==.0,"Disabled sources still contribute")
    player.set_lamp(true)
    await step(25)
    var beam:=await luminance("beam")
    check(measure(true)>.0,"Beam footprint")
    check(beam>black+.1,"No visible light from the flashlight footprint")
    var far:=measure(true)
    await place(Vector3.ZERO,PI*.5)
    var wall:=await luminance("near-wall")
    check(absf(measure(true)-far)>.015 and absf(wall-beam)>.1,"Flashlight ignores wall distance")
    player.set_lamp(false)
    bulbs.show()
    var lamp:OmniLight3D=bulbs.get_node("Tungsten3")
    for item in bulbs.get_children():item.visible=item==lamp
    await place(Vector3.ZERO)
    # Compare identical pixels. The two poses otherwise differ with breathing
    # and sway, which can hide the entire indirect term on a dark glove.
    rig.set_physics_process(false)
    rig.arms.torch.set_physics_process(false)
    await step(3)
    var room:=await luminance("bulb")
    check(measure(false)>.0 and measure(true)==.0,"Static room source")
    check(room>black+.1,"No visible light from the tungsten bulb")
    # Only physics rays can see this box. The real bulb still casts its
    # direct light while the six sampled room paths are all occluded.
    var body:=StaticBody3D.new()
    var collider:=CollisionShape3D.new()
    var box:=BoxShape3D.new()
    box.size=Vector3.ONE*.6
    collider.shape=box
    body.add_child(collider)
    lab.add_child(body)
    body.global_position=lamp.global_position
    await step(25)
    var blocked:=await luminance("occluded")
    check(measure(false)==.0 and blocked<room,"Blocker failed to stop the reflected light")
    body.free()
    rig.arms.torch.set_physics_process(true)
    rig.set_physics_process(true)
    bulbs.hide()
    await step(25)
    rig.squeeze(true)
    rig.squeeze(false)
    var fired:=false
    for tick in 9:
        await physics_frame
        var flash=rig.arms.avatar.glove.get_shader_parameter("flash_at")
        if flash is Vector4 and flash.w>.0:
            fired=true
            check(await luminance("shot")>black+.1,"No light during shot")
            break
    check(fired,"Muzzle never illuminated the hand")
    await step(27)
    var after=rig.arms.avatar.glove.get_shader_parameter("flash_at")
    check(after is Vector4 and after.w==.0,"Muzzle light did not switch off")
    check(await luminance("after-shot")<black+.24,"Shot left persistent light on the hands")


func _initialize() -> void:
    await process_frame
    var args:=OS.get_cmdline_user_args()
    if DisplayServer.get_name()=="headless":
        print("SKIP view_light requires a rendered frame")
        quit()
        return
    if not args.has("--combat"):
        push_error("view_light needs --combat")
        quit(1)
        return
    if args.has("--stills"):
        folder="res://.work/plates/fit-light/"
        DirAccess.make_dir_recursive_absolute(folder)
    if args.has("--original"):
        await original()
        quit(1 if failures>0 else 0)
        return
    await start(GALLERY)
    mirrors=lab.get_node("Reflections")
    rig=lab.get_node("Weapons")
    rig.reseed(1567)
    await capture("spawn")
    await place(Vector3(.0,.0,2.7))
    await capture("tungsten")
    await place(Vector3(.31,.0,8.48))
    await capture("mercury")
    await isolation()
    await finish()
    print("View light failures ",failures)
    quit(1 if failures>0 else 0)
