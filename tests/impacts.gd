extends SceneTree
## Aiming at the wall and floor uses the real muzzle, triggers, ray query,
## spall geometry, collision shapes and sound events from the active game.
const GALLERY=preload("res://combat/Gallery.tscn")
var failed:=0
var reports:Array[Dictionary]=[]
var contacts:Dictionary={}
var count:=0


func check(success:bool,message:String) -> void:
    if not success:failed+=1
    count+=1
    print("PASS " if success else "FAIL ",message)


func _initialize() -> void:
    await process_frame
    var lab:=GALLERY.instantiate()
    root.add_child(lab)
    var h=lab.get_node("Hunter")
    var p=lab.get_node("Player")
    var camera:Camera3D=p.camera
    var b=lab.get_node("Ballistics")
    var rig=lab.get_node("Weapons")
    var audio=lab.get_node("Acoustics")
    b.resolved.connect(func(report:Dictionary):reports.append(report))
    lab.get_node("Events").contact.connect(func(cue:String,_at:Vector3):contacts[cue]=1+contacts.get(cue,0))
    var active:=DisplayServer.get_name()!="headless"
    var args:=OS.get_cmdline_user_args()
    var captures:=active and args.has("--stills")
    var path:="res://.work/spall"+str(args[-1])+"/"
    if captures:DirAccess.make_dir_recursive_absolute(path)
    rig.reseed(21571)
    p.set_physics_process(false)
    p.position=Vector3(.17,.0,-1.91)
    p.set_lamp(true)
    h.frenzy.next_roar=22.
    h.frenzy.next_spit=22.
    var targets:=[Vector3(1.86,1.301,-3.18),Vector3(1.86,1.391,-3.597),Vector3(.831,0.,-3.48),Vector3(-1.86,2.01,-3.28)]
    var times:=[43,125,214,306]
    var pointing:Vector3=targets.front()
    var lane:=0
    var marks:=PackedInt32Array()
    for i in 387:
        await physics_frame
        if i==14:h.set_physics_process(false)
        if i==74:rig.select(2)
        if i==78 or i==166 or i==262:lane+=1
        pointing=pointing.lerp(targets[lane],.144)
        camera.look_at(pointing)
        if i in times:
            rig.squeeze(true)
            rig.squeeze(false)
        if i-3 in times:marks.append(b.spall.chips)
        if captures and (i in [40,89,116,176,251,303,351] or i-1 in times or i-5 in times or i-13 in times or i-27 in times):
            await RenderingServer.frame_post_draw
            root.get_texture().get_image().save_png(path+"f%03d.png"%i)
    check(reports.size()==4 and b.shots==4 and b.powder.detonations==4,"Four real discharges")
    check(b.hard_hits==4 and b.creature_hits==0,"All rounds stopped at world geometry")
    for j in reports.size():
        var report:=reports[j]
        if not report.has("point"):
            check(false,"Impact %d missing"%j)
            continue
        var axis:Vector3=(targets[j]-report.origin).normalized()
        var distance:float=(report.point-report.origin).slide(axis).length()
        if j==3:check(report.point.x>targets[j].x+.2,"The pipe occludes the wall behind it")
        check(distance<.232 and report.surface==("steel" if j==3 else "concrete"),
            "Surface %s at %s, aim error %.3f m"%[report.surface,report.point,distance])
    check(marks.size()==4 and marks[1]-marks[0]>marks[0],"Heavy spall exceeds light %s"%str(marks))
    check(b.spall.landings>0 and contacts.get("chipstone",0)>0,"%d physical contacts"%b.spall.landings)
    check(contacts.get("spall",0)==3 and b.spall.dings==4 and b.spall.dust_calls==3,"Separate concrete and metal responses")
    check(b.powder.max_clouds<=b.powder.MAX_PUFFS and b.powder.burning>39,"Smoke pool and metal sparks")
    if active:
        check(b.spall.stickers.size()==4,"Four live decals")
        for j in mini(b.spall.stickers.size(),reports.size()):
            var print_at:Vector3=b.spall.stickers[j].global_position
            check(print_at.distance_to(reports[j].point)<.003,"Surface mark within 3 mm")
    await audio.stop_and_drain()
    for i in 12:await physics_frame
    lab.free()
    print("Impacts ",count-failed,"/",count)
    quit(1 if failed else 0)

