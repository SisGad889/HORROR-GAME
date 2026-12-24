extends SceneTree
## A paired exposure changes an existing ceiling bulb at the same instant.
## Subtract the unoccluded background and leave the hand light off.
const GALLERY=preload("res://combat/Gallery.tscn")
var failed:=0
var checks:=0
var folder:=""
var save:=false

func check(ok:bool,what:String) -> void:
    checks+=1
    if not ok:failed+=1
    print("PASS " if ok else "FAIL ",what)


func sample(label:String) -> Vector3:
    for i in 12:await RenderingServer.frame_post_draw
    var image:=root.get_texture().get_image()
    if save:image.save_png(folder+label+".png")
    var area:=image.get_size()
    var total:=Vector3.ZERO
    var count:=0
    for y in range(int(.318*area.y),int(.63*area.y),3):
        for x in range(int(.382*area.x),int(.626*area.x),3):
            var c:=image.get_pixel(x,y)
            total+=Vector3(c.r,c.g,c.b)
            count+=1
    print(label," mean ",total/count)
    return total/count


func _initialize() -> void:
    if DisplayServer.get_name()=="headless":
        push_error("Use Forward+ and a display to measure the rendered colors")
        quit(2)
        return
    await process_frame
    var lab:=GALLERY.instantiate()
    root.add_child(lab)
    var player=lab.get_node("Player")
    var actor=lab.get_node("Hunter")
    var rig=lab.get_node("Weapons")
    var fx=lab.get_node("Ballistics").powder
    var a=lab.get_node("Acoustics")
    var lamp:OmniLight3D=lab.get_node("Corridor/Luminaires/Tungsten2")
    var args:=OS.get_cmdline_user_args()
    save=args.has("--stills")
    folder="res://.work/scatter"+args[-1]+"/"
    if save:DirAccess.make_dir_recursive_absolute(folder)
    player.position.z=-5.32
    player.position.x=-.708
    player.set_physics_process(false)
    player.set_lamp(false)
    rig.reseed(1567)
    for i in 136:
        await physics_frame
        if i==5:
            actor.set_physics_process(false)
            player.enabled=false
        if i==12:rig.select(2)
        if i in [51,91]:
            rig.squeeze(true)
            rig.squeeze(false)
    check(fx.plume.active.size()==4 and not fx.lamp.visible and not player.lamp_on,"Only ceiling sources remain")
    paused=true
    var ambient:Vector3
    var tungsten:Vector3
    var daylight:Vector3
    var fine:Vector3
    var warm:=lamp.light_color
    var other:=Color(.197,.486,1.)
    var count:int=fx.suspended.visible_instance_count
    for mode in ["none","warm","cold"]:
        lamp.visible=mode!="none"
        lamp.light_color=other if mode=="cold" else warm
        lamp.get_node("Bulb").material_override.emission=lamp.light_color
        fx.suspended.visible_instance_count=0
        for cloud in fx.plume.active:cloud.node.hide()
        var wall:=await sample(mode+"-empty")
        for cloud in fx.plume.active:cloud.node.show()
        var field:=await sample(mode+"-volume")-wall
        fx.suspended.visible_instance_count=count
        var full:=await sample(mode+"-all")-wall
        if mode=="none":ambient=field
        if mode=="warm":
            tungsten=field
            fine=full
        if mode=="cold":
            daylight=field
            check(full.z-fine.z>0.02 and fine.x-full.x>0.02,"Wisps and fog pick up source color")
    print("Pure cloud minus background ",ambient," tungsten ",tungsten," blue bulb ",daylight)
    check(tungsten.x-ambient.x>.015 and tungsten.x-tungsten.z>.009,"Warm bulb lights volume with torch off")
    check(daylight.z-ambient.z>.015 and daylight.z-daylight.x>.009,"Swapping the same bulb lights cloud in blue")
    print("Scattering ",checks-failed,"/",checks)
    paused=false
    await a.stop_and_drain()
    for i in 12:await physics_frame
    lab.free()
    quit(1 if failed else 0)
