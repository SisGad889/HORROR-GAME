extends SceneTree
## Trigger an early vocalisation while continuing to pursue a retreating
## target. The observer doesn't position the head, body or droplets.
const SCENE:=preload("res://Main.tscn")

func _initialize() -> void:
    await process_frame
    var lab:=SCENE.instantiate()
    root.add_child(lab)
    var p=lab.get_node("Player")
    var h=lab.get_node("Hunter")
    h.rush.enabled=false
    var f=h.frenzy
    var saliva=h.saliva
    var sample:=OS.get_cmdline_user_args().has("--stills") and DisplayServer.get_name()!="headless"
    var prefix:="res://.work/roar/"
    if sample:DirAccess.make_dir_recursive_absolute(prefix)
    p.enabled=false
    p.camera.fov=52.
    p.camera.position.y=1.285
    p.camera.rotation.x=-.044
    f.double_chance=.0
    f.next_roar=.46
    f.next_burst=3.63
    f.next_spit=12.
    var ticks:=0
    var spread:=0.
    var maximum:=0.
    var strength:=.0
    var side:=.0
    var turns:=0
    var open:=0
    var cloud:=0
    var yaw:=.0
    var max_step:=.0
    var previous:=Vector3.ZERO
    var bridges_min:=100
    var at_rest:=0
    var bow_peak:=.0
    var rebonded:=0
    var loose_anchors:=0
    var max_fluid_speed:=.0
    for i in 216:
        await physics_frame
        p.position=Vector3(.34*sin(i*.019),0.,h.position.z+4.08)
        p.rotation.y=atan2(p.position.x-h.position.x,4.08)
        if i==0: p.reset_physics_interpolation()
        if i<2: continue
        if i<38:at_rest=maxi(at_rest,saliva.intact)
        if i>164:rebonded=maxi(rebonded,saliva.intact)
        if f.roar_strength>.5:
            bridges_min=mini(bridges_min,saliva.intact)
            for s in saliva.strands:
                if not s.bottom or not s.active or s.broken_at>=0:continue
                if s.p[0].distance_to(s.top.world(h.pose))>.0001 or s.p[-1].distance_to(s.bottom.world(h.pose))>.0001:
                    loose_anchors+=1
                var k:=floori(s.p.size()*.5)
                var end:Vector3=s.p[-1]-s.p[0]
                var lateral:Vector3=(s.p[k]-s.p[0]).slide(end.normalized())
                bow_peak=maxf(bow_peak,lateral.length())
                max_fluid_speed=maxf(max_fluid_speed,s.p[k].distance_to(s.old[k])*60.)
        if f.roar_strength>.05:
            ticks+=1
            if h.behavior.jaw_angle>.33: open+=1
            yaw=rad_to_deg(f.vibration.y)
            if signf(yaw)!=side and absf(yaw)>.2:
                side=signf(yaw)
                turns+=1
            maximum=maxf(maximum,absf(yaw))
            strength=maxf(strength,f.roar_strength)
        if i>3:max_step=maxf(max_step,h.behavior.mouth.distance_to(previous))
        previous=h.behavior.mouth
        cloud=maxi(cloud,saliva.drops.size())
        for bead in saliva.drops:
            if bead.atomised:
                spread=maxf(spread,absf(bead.p.x-h.behavior.mouth.x))
        if sample and i in [31,42,49,57,63,69,76,86,96,109,117,131,152,188]:
            await RenderingServer.frame_post_draw
            root.get_texture().get_image().save_png(prefix+"%03d.png"%i)
    print("Sustained roar %d ticks, wide jaw %d ticks, yaw peak %.2f deg, %d changes of direction, strength %.2f"%[ticks,open,maximum,turns,strength])
    print("Spray emitted %d, peak particles %d, lateral reach %.3f m, total droplet collisions %d, mouth travel per tick %.3f m"%[saliva.sprayed,cloud,spread,saliva.landings,max_step])
    var passed: bool=f.roars==1 and h.behavior.hits==0 and open>46 and turns>=13 and maximum>1.3 and maximum<2.6
    passed=passed and saliva.sprayed>110 and spread>1.04 and saliva.landings>=105 and saliva.drops.size()<64 and max_step<.16
    print("Bridges %d closed, %d peak, %d returned. Free bow %.3fm, max speed %.3fm/s, detached ends %d"%[at_rest,bridges_min,rebonded,bow_peak,max_fluid_speed,loose_anchors])
    passed=passed and at_rest>=11 and bridges_min>=4 and rebonded>=12 and saliva.breaks>=5
    passed=passed and bow_peak>.023 and bow_peak<.237 and max_fluid_speed<17.5 and loose_anchors==0
    passed=passed and cloud<=saliva.MAX_DROPS
    print("ROAR ","PASS" if passed else "FAIL")
    if OS.get_cmdline_user_args().has("--audio-test"):
        lab.get_node("Acoustics").silence()
        h.set_physics_process(false)
        for i in 10: await physics_frame
    lab.free()
    quit(0 if passed else 1)
