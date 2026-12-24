extends "res://tests/capture.gd"
## Continuous first-person take. Only player input and initial encounter
## timers are controlled. Use -- --test --props --audio-test.

func _initialize() -> void:
    await process_frame
    var lab:=SCENE.instantiate()
    root.add_child(lab)
    var p=lab.get_node("Player")
    var h=lab.get_node("Hunter")
    var d=lab.get_node("Debris")
    var s=lab.get_node("Acoustics")
    var args:=OS.get_cmdline_user_args()
    if not d.enabled_here or p.mouse_control:
        push_error("Use -- --test --props")
        lab.free()
        quit(1)
        return
    var early:=args.has("--early")
    var alternate:=args.has("--second")
    if alternate:h.layers.choose_encounter(411071)
    for a in args:
        if a.begins_with("--encounter="):h.layers.choose_encounter(int(a.trim_prefix("--encounter=")))
    h.frenzy.next_spit=1.69 if early else 2.26
    h.frenzy.next_roar=5.56
    h.frenzy.double_chance=1.
    h.rush.next_rush=6.9
    h.assault.next_grab=4.18
    h.assault.next_jump=7.24
    d.separated.connect(func(pt,n,v):print("WOOD ",roundi(h.clock*60.)," at ",pt," pieces ",n," v ",v," step ",d.stepped))
    s.heard.connect(func(id,_pos,t):
        if id in ["moan","roar","yelp","answer","release","gasp","heave","spew","splinter","slam","drum","fold","snap"]:
            print("CUE ",roundi(h.clock*60.)," ",id," ",t)
    )
    h.frenzy.expulsion.connect(func(intensity):print("FLOW ",roundi(h.clock*60.)," ",h.position," level ",intensity))
    var last_bite:=-1
    var steps:=0
    var nearest:=100.
    var last_level:=.0
    var moving:=.0
    for i in 2240:
        await physics_frame
        drive(p,h,i/60.+3.69)
        for hand in h.contacts.arms:
            if hand.hold and hand.planted() and (hand.hold.corner or hand.hold.brace_wall):
                print("CORNER " if hand.hold.corner else "BRACE ",i," ",hand.id," %.3f %.2f %.2f"%[h.balance.tilt,hand.force.length(),h.motor.velocity.length()])
        var jet:float=h.blood.flux_ml
        moving=lerpf(moving,clampf(jet*.023,.0,1.),.177)
        var dist:float=p.position.distance_to(h.position)
        var far:=smoothstep(2.6,4.2,dist)
        p.camera.rotation.x-=.004+far*(.011+.008*(1.-smoothstep(233.,331.,i))+.012*moving)
        if jet>1.:
            nearest=minf(nearest,dist)
            if last_level<1.:print("JET ",i," range ",dist)
        last_level=jet
        if h.behavior.hits>pulses:
            pulses=h.behavior.hits
            print("BITE ",i," at ",h.position," player ",p.position)
            if h.position.x>14. and last_bite<0:last_bite=i
        steps=i
        if i%90==0:print("FRAME %4d  p %5.2f %5.2f h %5.2f %5.2f  v %.2f steps %d tilt %.2f blood %.2f wet %d"%[i,p.position.x,p.position.z,h.position.x,h.position.z,h.motor.velocity.length(),d.stepped,h.balance.tilt,jet,h.blood.stained_shapes])
        if i>=last_bite+169 and last_bite>0 and (i>=last_bite+251 or h.blood.flux_ml<1.):break
    print("END frame ",steps," hits ",pulses," last ",last_bite," x ",far_x," player ",p.position," spit ",h.frenzy.spits," nearest ",nearest," wall ",h.contacts.wall_paws," edge ",h.contacts.corner_grabs," folded ",d.collapsed," toppled ",d.falling," planks ",d.broken," dents ",d.dents," wet ",h.blood.stained_shapes," flow ",h.blood.solver.metrics(true))
    var ok:bool=last_bite>0 and p.position.x>17.61 and h.frenzy.spits>0 and nearest<5.41 and d.broken>1 and d.falling>0
    s.silence()
    h.set_physics_process(false)
    p.set_physics_process(false)
    for i in 12:await physics_frame
    lab.free()
    quit(0 if ok else 1)
