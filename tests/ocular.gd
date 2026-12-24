extends SceneTree
## Close pass over an intact eye after a hit in the brow; then a direct hit.
const LAB=preload("res://combat/Gallery.tscn")
var errors:=0
var checks:=0

func check(ok:bool,what:String) -> void:
    checks+=1
    if not ok:errors+=1
    print("PASS " if ok else "FAIL ",what)


func _initialize() -> void:
    await process_frame
    var lab:=LAB.instantiate()
    root.add_child(lab)
    var h=lab.get_node("Hunter")
    var p=lab.get_node("Player")
    var d=lab.get_node("Trauma")
    var a=lab.get_node("Acoustics")
    var args:=OS.get_cmdline_user_args()
    var folder:="res://.work/orbit"+args[-1]+"/"
    var visible:=DisplayServer.get_name()!="headless"
    var stills:=visible and args.has("--stills")
    if stills:DirAccess.make_dir_recursive_absolute(folder)
    var side:=1 if args.has("--left") else 0
    var eye:Camera3D=p.camera
    var lamp=eye.get_node("Grip")
    lamp.visible=false
    lamp.set_southpaw(true)
    lamp.directed=1.
    eye.physics_interpolation_mode=Node.PHYSICS_INTERPOLATION_MODE_OFF
    h.frenzy.next_spit=55.
    h.frenzy.next_roar=52.
    h.frenzy.next_burst=30.
    h.rush.next_rush=16.
    h.assault.next_grab=35.
    h.assault.next_jump=17.
    p.set_physics_process(false)
    var center:Vector3=d.mesh.eye_stats(side).origin
    var first:=-1
    var blink:=.0
    var target:=Vector3.ZERO
    var gone:=false
    for i in 200:
        await physics_frame
        p.position=h.position+Vector3(.0,.0,3.98)
        var mat:Transform3D=h.pose.frames[h.pose.ids[&"Skull"]]
        var focus:=center+Vector3(.0,.038,.023)
        var where:=mat*(center+Vector3(-.14 if side==0 else .19,.11,2.38))
        if i<2:target=mat*focus
        target=target.lerp(mat*focus,.91)
        eye.global_position=where
        eye.look_at(target)
        eye.fov=13.8
        var stats:Dictionary=d.mesh.eye_stats(side)
        if i==29:
            check(stats.wet==0 and stats.contacts==0,"No coating before a wound")
            var aim:=center+Vector3(.013 if side else -.026,.142,.094)
            var hit:Dictionary=d.damage(where,(mat*aim-where).normalized(),12.,0,1.,eye.global_basis.x)
            lab.get_node("Events").emit_at("discharge",where-eye.global_basis.z*.38,-2.)
            check(not hit.is_empty() and hit.eye<0 and h.behavior.lost_eyes==0,"Bullet cuts brow, globe survives")
            if hit:print("Brow ",hit.rest," center ",center," region ",hit.zone)
        if i>29 and i<126:
            blink=maxf(blink,h.behavior.blink)
            if first<0:first=stats.wet
        if i in [30,39,50,81,126]:print("Film ",i," ",stats)
        if i==126:
            check(stats.contacts>0 and stats.runs>0,"Blood reaches the orbital margin")
            check(stats.wet>first and stats.central>18 and stats.lower>10,"Front advances onto sclera and lower lid")
            check(d.mesh.eye_stats(1-side).wet==0,"Opposite eye clean")
            check(blink>.11,"Lid moved over a live globe")
            if visible:check(d.cornea.uploads>3,"Film uploaded as it moved")
        if i>=143 and i<168 and not gone:
            var shot:Dictionary=d.aim_test(50+side,where)
            if not shot.is_empty():
                var cut:Dictionary=d.damage(where,(shot.point-where).normalized(),12.,0,1.,eye.global_basis.x)
                lab.get_node("Events").emit_at("discharge",where-eye.global_basis.z*.38,-2.)
                gone=not cut.is_empty() and cut.eye==side
        if stills and i in [27,29,30,31,34,37,42,45,48,53,61,73,81,92,118,129,141,148,161,182]:
            await RenderingServer.frame_post_draw
            root.get_texture().get_image().save_png(folder+"f%03d.png"%i)
    check(gone and h.behavior.lost_eyes==1<<side,"Only the targeted globe destroyed")
    check(d.mesh.eye_stats(side).wet==0 and d.mesh.eye_stats(side).active==0,"No film on empty socket")
    check(d.mesh.eye_stats(1-side).wet==0,"No spill across nose")
    print("Ocular ",checks-errors,"/",checks)
    h.set_physics_process(false)
    await a.stop_and_drain()
    for i in 12:await physics_frame
    lab.free()
    quit(1 if errors else 0)
