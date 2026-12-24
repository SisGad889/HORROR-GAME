extends SceneTree
## Fixed exposure, optics and positions for repeatable art reviews.
## -- --test --stills NAME [--breach] [--detail] [--hero]
const MAIN=preload("res://Main.tscn")
const RANGE=preload("res://combat/Gallery.tscn")
var lab:Node3D
var h:CharacterBody3D
var p:CharacterBody3D
var camera:Camera3D
var out:String
var bad:=0
var count:=0
var args:=OS.get_cmdline_user_args()


func snap(label:String) -> void:
    await RenderingServer.frame_post_draw
    var im:=root.get_texture().get_image()
    var path:=out+label+".png"
    var saved:=im.save_png(path)
    count+=1
    if saved!=OK:
        bad+=1
        push_error(error_string(saved))
    print("Capture ",label," view ",camera.global_position," mouth ",h.behavior.mouth)


func stand(at:Vector3,yaw:float,pitch:float) -> void:
    p.position=Vector3(at.x,.002,at.z)
    p.rotation.y=yaw
    camera.position=Vector3(.0,at.y,.0)
    camera.rotation=Vector3(pitch,.0,.0)
    p.reset_physics_interpolation()


func view(label:String,at:Vector3,yaw:float,pitch:float) -> void:
    stand(at,yaw,pitch)
    for i in 19:await physics_frame
    await snap(label)


func tour() -> void:
    await view("start",Vector3(.0,1.444,1.69),.0,-.045)
    await view("right",Vector3(.08,1.402,.77),-.859,-.109)
    await view("plaster",Vector3(.867,1.569,.665),-.76,-.099)
    await view("floor",Vector3(.158,1.074,.96),.084,-.441)
    await view("edge",Vector3(1.05,.674,.841),-.525,-.481)
    await view("pipe",Vector3(-.292,1.332,-.53),.826,.312)
    await view("ceiling",Vector3(.06,1.612,1.98),-.008,.536)
    await view("corner",Vector3(-.93,1.44,6.91),-1.355,-.081)
    await view("narrows",Vector3(4.44,1.411,7.577),-1.578,-.099)
    p.set_lamp(false)
    await view("lamp",Vector3(.0,1.444,1.69),.0,-.045)
    p.set_lamp(true)


func closeups() -> void:
    h.reset_at(Transform3D(Basis.IDENTITY,Vector3(.0,.0,-6.84)))
    h.frenzy.next_roar=1.89
    h.frenzy.next_burst=30.
    h.frenzy.next_spit=28.
    h.rush.next_rush=27.
    h.assault.next_grab=27.
    h.assault.next_jump=26.
    h.set_physics_process(true)
    for i in 240:
        await physics_frame
        var distance:=lerpf(4.4,3.54,smoothstep(36.,121.,i))
        stand(Vector3(.03,1.175,h.position.z+distance),.0,.019)
        if i==83 and args.has("--detail"):
            h.set_physics_process(false)
            var key:=h.position.z
            await view("reference",Vector3(.1,.94,key+3.683),.044,.013)
            await view("low",Vector3(.15,.834,key+3.847),.021,.096)
            h.set_physics_process(true)
            stand(Vector3(.03,1.175,h.position.z+distance),.0,.019)
            continue
        if i in [31,83,115,131,144,157,175,187,209,222,239]:
            await snap("action%03d"%i)
    h.set_physics_process(false)
    var z:=h.position.z
    await view("portrait",Vector3(.12,1.188,z+3.46),.017,.064)
    await view("wide",Vector3(.055,1.22,z+3.99),.011,.036)
    await view("live",Vector3(.0,1.444,z+3.761),.0,-.054)
    if args.has("--detail"):
        await view("eyes",Vector3(.61,1.59,z+2.782),.289,-.015)
        await view("grasp",Vector3(-.82,.748,z+3.35),.229,-.235)
        await view("cheek",Vector3(-1.28,1.49,z+2.56),-.694,-.164)


func _initialize() -> void:
    await process_frame
    if DisplayServer.get_name()=="headless" or not args.has("--stills") or not args.has("--test"):
        push_error("Use Forward+ with -- --test --stills NAME")
        quit(1)
        return
    out="res://.work/look/"+args[args.find("--stills")+1]+"/"
    DirAccess.make_dir_recursive_absolute(out)
    var breach:=args.has("--breach")
    lab=(RANGE if breach else MAIN).instantiate()
    root.add_child(lab)
    p=lab.get_node("Player")
    camera=p.camera
    h=lab.get_node("Hunter")
    h.set_physics_process(false)
    p.enabled=false
    var env:Environment=lab.get_node("World").environment
    if not env.volumetric_fog_enabled or not env.ssr_enabled or not env.ssil_enabled or not env.ssao_enabled:
        push_error("Required environments disabled")
        bad+=1
    if breach:
        await view("break",Vector3(.0,1.444,-.8),.0,-.038)
        await view("stamp",Vector3(-.21,1.4,-3.91),-.133,-.125)
    else:
        if not args.has("--hero"):await tour()
        if not args.has("--empty"):await closeups()
    await lab.get_node("Acoustics").stop_and_drain()
    for i in 12:await physics_frame
    lab.free()
    print("Look ",count," frames, ",bad," errors")
    quit(1 if bad else 0)

