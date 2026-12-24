extends SceneTree
## --fixed-fps 60 --script res://tests/limewash.gd -- --test [--breach] [--walk]
## Keep the normal Player camera, optics, flashlight, fog, GI and exposure.
const GALLERY=preload("res://combat/Gallery.tscn")
const MAIN=preload("res://Main.tscn")
var lab:Node3D
var player:CharacterBody3D
var folder:String
var args:=OS.get_cmdline_user_args()
var errors:=0


func _initialize() -> void:
    await process_frame
    if DisplayServer.get_name()=="headless" or not args.has("--test"):
        push_error("Use Forward+ and -- --test for native captures.")
        quit(1)
        return
    var breach:=args.has("--breach")
    folder="res://.work/limewash/"+("breach/" if breach else "corridor/")
    DirAccess.make_dir_recursive_absolute(folder)
    lab=(GALLERY if breach else MAIN).instantiate()
    root.add_child(lab)
    player=lab.get_node("Player")
    for frame in 5:await physics_frame
    player.enabled=false
    lab.get_node("Hunter").set_physics_process(false)
    if breach:
        await pose("far",Vector3(0.,0.,-.75),.0,-.04)
        await pose("number",Vector3(-.2,0.,-4.),-.22,-.084)
        await pose("right",Vector3(.32,0.,-5.),.54,-.22)
    else:
        await pose("far",Vector3(0.,0.,2.15),.0,-.11)
        await pose("right",Vector3(.0,0.,1.95),-.81,-.115)
        await pose("foot",Vector3(.37,0.,1.66),-1.08,-.555)
        await pose("raking",Vector3(1.37,0.,2.14),-.45,-.18)
        await pose("pipe",Vector3(.17,0.,-1.07),1.22,-.07)
        await pose("elbow",Vector3(3.12,0.,7.53),-1.59,-.106)
        await pose("near",Vector3(.23,0.,-4.34),.016,-.095)
        await pose("torn",Vector3(.34,0.,-5.3),-1.11,.124)
        await pose("layer",Vector3(.8,0.,.61),-1.445,.181)
        if args.has("--walk"):
            await pose("start",Vector3(.84,0.,2.1),-.83,-.116)
            player.enabled=true
            player.test_input=Vector2(-sin(.83),-cos(.83))
            for i in 84:
                await physics_frame
                await capture("walk_%03d"%i)
    await lab.get_node("Acoustics").stop_and_drain()
    for i in 8:await physics_frame
    lab.free()
    quit(1 if errors else 0)


func pose(tag:String,p:Vector3,yaw:float,pitch:float) -> void:
    player.position=p
    player.rotation.y=yaw
    player.camera.rotation.x=pitch
    player.reset_physics_interpolation()
    for i in 16:await physics_frame
    await capture(tag)


func capture(tag:String) -> void:
    await RenderingServer.frame_post_draw
    var image:=root.get_texture().get_image()
    var result:=image.save_png(folder+tag+".png")
    if result!=OK:
        errors+=1
        push_error(error_string(result))
    print(tag," ",player.camera.global_position," ",image.get_size())
