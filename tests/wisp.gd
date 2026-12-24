extends SceneTree
## --test --combat [--stills]. Real shots in Gallery. Track the hot-bore
## effect independently from the immediate powder and cylinder clouds.
const GALLERY=preload("res://combat/Gallery.tscn")
const FOLDER:="res://.work/wisp/burst/"
var failed:=0
var checks:=0


func check(ok:bool,what:String) -> void:
    checks+=1
    if not ok:failed+=1
    print("PASS " if ok else "FAIL ",what)


func sample(fx:Node,label:String,save:bool) -> Vector3:
    var camera:Camera3D=fx.rig.arms.camera
    var delta:=Vector3.ZERO
    for visible in [false,true]:
        fx.visible=visible
        for n in 8:await RenderingServer.frame_post_draw
        var image:=root.get_texture().get_image()
        if save:image.save_png(FOLDER+label+("-on.png" if visible else "-off.png"))
        var total:=Vector3.ZERO
        var count:=0
        for gas in fx.active:
            if gas.age<.09 or gas.age>.31:continue
            var point:=camera.unproject_position(gas.drawn)/root.get_visible_rect().size
            var center:=Vector2i(point*Vector2(image.get_size()))
            for dy in range(-2,3):
                for dx in range(-2,3):
                    var c:=image.get_pixel(center.x+dx,center.y+dy)
                    total+=Vector3(c.r,c.g,c.b)
                    count+=1
        delta+=total/maxi(count,1)*(1. if visible else -1.)
    print(label," smoke contribution ",delta)
    return delta


func light_check(lab:Node,fx:Node,save:bool) -> void:
    # Freeze all parcels. Subtract the same frame without the wisp to
    # exclude light on the wall and on the separate powder cloud.
    paused=true
    var gameplay:=await sample(fx,"gameplay",save)
    check(gameplay.length()>.035,"Visible against the complete powder cloud")
    # Keep the real lamps and hand geometry, but exclude the wall and
    # powder for the following radiometry. Against a bright cloud the
    # measured difference includes both scatter and extinction.
    var camera:Camera3D=fx.rig.arms.camera
    var far:=camera.far
    var environment:Environment=lab.get_node("World").environment
    var fog:=environment.volumetric_fog_enabled
    var haze:MultiMesh=lab.get_node("Ballistics").powder.suspended
    var billows:=haze.visible_instance_count
    haze.visible_instance_count=0
    camera.far=camera.global_position.distance_to(fx.active.back().drawn)+.28
    environment.volumetric_fog_enabled=false
    # Select the actual lamp above this muzzle. The corridor has several
    # tungsten fixtures, including one beyond the range of this light probe.
    var lamp:OmniLight3D
    var at:Vector3=fx.active.back().drawn
    for bulb:OmniLight3D in lab.get_node("Corridor/Luminaires").get_children():
        if lamp==null or bulb.global_position.distance_squared_to(at)<lamp.global_position.distance_squared_to(at):
            lamp=bulb
    var original:=lamp.light_color
    var beam:SpotLight3D=lab.get_node("Player/Eyes/Beam")
    var was_visible:=beam.visible
    beam.hide()
    lamp.light_color=Color(1.,.532,.235)
    var warm:=await sample(fx,"tungsten",save)
    var reflections:Node3D=lab.get_node("Reflections")
    reflections.hide()
    var direct:=await sample(fx,"direct",save)
    reflections.show()
    check(warm.y>direct.y+.001,"Reflected light reaches the gas around the gun")
    lamp.light_color=Color(.19,.46,1.)
    var blue:=await sample(fx,"blue",save)
    lamp.light_color=original
    check(warm.x-blue.x>.018 and blue.z-warm.z>.018,"Warm and blue bulbs change the wisp's color")
    # Reuse the tail of the flash, then swing the real spot across it.
    var ambient:=await sample(fx,"ambient",save)
    var flash:OmniLight3D=lab.get_node("Ballistics").powder.lamp
    var energy:=flash.light_energy
    flash.light_energy=.17
    flash.show()
    var fired:=await sample(fx,"flash",save)
    flash.hide()
    flash.light_energy=energy
    check(fired.x>ambient.x+.03,"Muzzle light illuminates suspended smoke")
    var rest:=beam.global_transform
    beam.show()
    beam.look_at(fx.active[-10].drawn)
    beam.reset_physics_interpolation()
    var spot:=await sample(fx,"spot",save)
    beam.global_transform=rest
    beam.reset_physics_interpolation()
    check(spot.y>ambient.y+.03 and spot.y<.59,"Aimed beam catches the plume without clipping it white")
    beam.visible=was_visible
    haze.visible_instance_count=billows
    camera.far=far
    environment.volumetric_fog_enabled=fog
    paused=false


func _initialize() -> void:
    if not OS.get_cmdline_user_args().has("--combat"):
        push_error("Use --combat to enable the weapon rig")
        quit(2)
        return
    await process_frame
    var lab:=GALLERY.instantiate()
    root.add_child(lab)
    var player=lab.get_node("Player")
    var actor=lab.get_node("Hunter")
    var rig=lab.get_node("Weapons")
    var ballistics=lab.get_node("Ballistics")
    var fx=ballistics.wisp
    var a=lab.get_node("Acoustics")
    var args:=OS.get_cmdline_user_args()
    var display:=DisplayServer.get_name()!="headless"
    var stills:=display and args.has("--stills")
    if stills:DirAccess.make_dir_recursive_absolute(FOLDER)
    player.position.z=-1.38
    player.set_physics_process(false)
    player.set_lamp(true)
    rig.reseed(1567)
    var count:=0
    var error:=.0
    var peak:=.0
    var trail
    var initial:=Vector3.ZERO
    var vents:Array[Vector2i]=[]
    var interrupted:=0
    var active_last_tick:=false
    for i in 665:
        await physics_frame
        var emitted:bool=not fx.active.is_empty() and fx.active.back().age==.0
        if emitted:
            if active_last_tick:vents[-1].y=i
            else:vents.append(Vector2i(i,i))
            var gun:Node3D=rig.arms.models[rig.slot]
            var at:=gun.to_global(rig.TIPS[rig.slot])
            error=maxf(error,fx.active.back().origin.distance_to(at))
            count+=1
        active_last_tick=emitted
        if i==12:
            actor.set_physics_process(false)
            player.enabled=false
            check(fx.active.is_empty() and not fx.is_physics_processing(),"Cold bore is idle")
        if i in [31,80,90,104,121,138,208,219,232,261,307,319,368,413,437,466,549,575]:
            rig.squeeze(true)
            rig.squeeze(false)
        if i==34:
            check(ballistics.shots==1 and ballistics.powder.plume.shots==1 and not ballistics.powder.plume.active.is_empty(),
                "The single pistol shot still releases powder immediately")
        if i==76:
            check(vents.is_empty() and fx.active.is_empty() and not fx.is_physics_processing(),
                "A single pistol shot does not start a trail")
        if i==140:
            peak=fx.heat
            check(fx.burst==5 and ballistics.shots==6 and vents.is_empty(),
                "Five-shot string holds back every wisp")
        if i==158:
            check(fx.active.is_empty() and not fx.is_processing(),"No emission during the inter-shot pause")
        if i==175:
            check(vents.size()==1 and abs(vents[0].x-162)<=1 and vents[0].y-vents[0].x in [11,12,13],
                "Only one short pulse after the last pistol shot")
            check(fx.source<0 and fx.active.size()>=12 and not ballistics.powder.lamp.visible,
                "The pulse has detached from the muzzle after recoil")
            if fx.active.size()<10:break
            trail=fx.active.front()
            initial=trail.origin
            if display:await light_check(lab,fx,stills)
        if i==187:
            check(trail.origin.y-initial.y>.031,"Detached gas rises %.1f cm"%[(trail.origin.y-initial.y)*100.])
        if i==207:
            check(fx.active.is_empty() and not fx.is_physics_processing() and not ballistics.powder.plume.active.is_empty(),
                "Bore gas has dissipated while the room still contains powder")
        if i==234:check(fx.heat<peak,"A shorter string builds less heat")
        if i==261:
            interrupted=fx.active.size()
            check(interrupted>1 and emitted,"A second burst vents after a separate pause")
        if i==266:
            check(fx.burst==1 and fx.active.size()==interrupted and fx.active.back().age>.055,
                "Resumed fire closes the outlet without erasing airborne gas")
        if i==301:
            check(vents.size()==2 and fx.active.is_empty(),"A lone interruption cannot create a fresh pulse")
        if i==326:rig.select(2)
        if i==365:
            check(vents.size()==2 and rig.slot==2 and fx.source<0,
                "A switch during the pause cancels the previous barrel's pending vent")
        if i==371:
            check(ballistics.shots==13 and ballistics.powder.plume.shots==13 and fx.burst==1,
                "The revolver starts cold with its own immediate powder jet")
        if i==409:
            check(vents.size()==2 and not fx.is_physics_processing(),"A single revolver shot does not start a trail")
            rig.sight(true)
        if i==496:
            check(vents.size()==2 and fx.burst==3 and rig.aim>.99,"A slower three-shot revolver string stays sealed through recoil")
        if i>=498 and i<=513:
            var u:=smoothstep(498.,513.,i)
            player.position.x=.49*u
            player.camera.rotation.y=-.136*u
        if i==502 and not fx.active.is_empty():
            trail=fx.active.front()
            initial=trail.origin
        if i==514:
            check(vents.size()==3 and abs(vents[2].x-500)<=1 and vents[2].y-vents[2].x in [11,12,13],
                "One short revolver pulse after the slower cadence")
            check(not fx.active.is_empty() and trail.origin.distance_to(initial)<.16 and
                fx.active.back().origin.distance_to(initial)>.29,
                "Moving sights leave the previous parcel behind")
            rig.sight(false)
        if i==545:check(fx.active.is_empty(),"Revolver tail clears in less than half a second")
        if i==614:
            check(emitted and fx.burst==2,"A double tap can produce one vent")
            rig.select(1)
        if i==629:
            check(rig.slot==1 and fx.heat==.0 and not fx.active.is_empty() and fx.active.back().age>.14,
                "Drawing the knife leaves airborne gas and stops emission")
        if stills and i in [34,51,74,90,119,139,154,161,167,173,179,187,198,207,262,282,372,440,494,505,512,524,538,614,629]:
            await RenderingServer.frame_post_draw
            root.get_texture().get_image().save_png(FOLDER+"f%03d.png"%i)
    print("Hot-bore emission windows ",vents)
    check(ballistics.shots==18 and ballistics.powder.plume.shots==18 and vents.size()==4,
        "All eighteen shots retain their powder and only four bursts vent")
    check(count>=32 and error<.0001,"Bore placement across %d poses, worst error %.3f mm"%[count,error*1000.])
    check(fx.active.is_empty() and not fx.is_physics_processing() and not fx.is_processing(),
        "No lingering particles or update loop")
    if display:check(fx.batch.visible_instance_count==0,"GPU instances drained")
    print("Wisp ",checks-failed,"/",checks)
    await a.stop_and_drain()
    for i in 12:await physics_frame
    lab.free()
    quit(1 if failed else 0)
