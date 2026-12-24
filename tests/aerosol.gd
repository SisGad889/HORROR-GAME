extends SceneTree
## Light-off and moving-light controls sample the same smoke in place.
const GALLERY=preload("res://combat/Gallery.tscn")
var failed:=0
var checks:=0

func check(ok:bool,what:String) -> void:
    checks+=1
    if not ok:failed+=1
    print("PASS " if ok else "FAIL ",what)


func _initialize() -> void:
    await process_frame
    var lab:=GALLERY.instantiate()
    root.add_child(lab)
    var player=lab.get_node("Player")
    var actor=lab.get_node("Hunter")
    var rig=lab.get_node("Weapons")
    var fx=lab.get_node("Ballistics").powder
    var a=lab.get_node("Acoustics")
    var options:=OS.get_cmdline_user_args()
    var folder:="res://.work/fumes"+options[-1]+"/"
    var visible:=DisplayServer.get_name()!="headless"
    var snapshots:=visible and options.has("--stills")
    if snapshots:DirAccess.make_dir_recursive_absolute(folder)
    player.position.z=-1.38
    player.set_physics_process(false)
    player.set_lamp(true)
    rig.reseed(1567)
    var first_mass:=.0
    var one_big:=.0
    var centroid:=Vector3.ZERO
    var first:=Vector3.ZERO
    var fired_at:=Vector3.ZERO
    for i in (323 if visible else 701):
        await physics_frame
        if i==12:
            actor.set_physics_process(false)
            player.enabled=false
        if i==68:rig.select(2)
        if i in [31,105,143,169,196]:
            rig.squeeze(true)
            rig.squeeze(false)
            fired_at=player.camera.global_position
        if i==44:first_mass=fx.plume.mass
        if i==118:one_big=fx.plume.mass-first_mass
        if i==151:player.set_lamp(false)
        if i==184:player.set_lamp(true)
        if i==209:
            check(fx.plume.shots==5 and fx.plume.overlap==9,"Four cylinder jets, five muzzle jets")
            check(one_big>first_mass*1.67,"Fog distribution %.3f after pistol, %.3f from revolver"%[first_mass,one_big])
            check(fx.plume.mass>first_mass*4.,"Repeated shots accumulate %.2f"%fx.plume.mass)
            first=player.camera.global_position
            centroid=fx.plume.active.back().origin
        if i>=214 and i<=271:
            var u:=smoothstep(214.,271.,i)
            player.position.x=1.04*u
            player.camera.rotation.y=.624*u
        if i==273:
            check(centroid.distance_to(fx.plume.active.back().origin)<.72 and player.camera.global_position.distance_to(first)>.95,
                "Fumes remain behind after the player moves")
        if i==294:player.set_lamp(false)
        if i==300:check(not fx.plume.active.is_empty() and not fx.lamp.visible,"Smoke outlives the light flash")
        if snapshots and i in [29,33,37,44,55,98,106,108,113,119,127,139,145,151,162,171,179,187,198,202,210,217,225,249,271,281,300,318]:
            await RenderingServer.frame_post_draw
            root.get_texture().get_image().save_png(folder+"f%03d.png"%i)
    if not visible:check(fx.plume.active.size()==0 and fx.puffs.is_empty() and fx.embers.is_empty(),"Drained after last shot")
    print("Aerosol ",checks-failed,"/",checks)
    await a.stop_and_drain()
    for i in 12:await physics_frame
    lab.free()
    quit(1 if failed else 0)

