extends "res://tests/capture.gd"
## Verify the chain from first cramp to the material volume left in the world.
## Run with -- --test --props [--early] [--audio-test].
var errors:=0
var cue:Dictionary={}


func check(ok:bool,what:String) -> void:
    if not ok:errors+=1
    print(("PASS " if ok else "FAIL ")+what)


func _initialize() -> void:
    await process_frame
    var lab:=SCENE.instantiate()
    root.add_child(lab)
    var h=lab.get_node("Hunter")
    var p=lab.get_node("Player")
    var s=lab.get_node("Acoustics")
    var b=h.blood
    # The first contraction can finish before the chase reaches the
    # pallet. Exercise both the open floor and the broken timber.
    var early:=OS.get_cmdline_user_args().has("--early")
    h.frenzy.next_spit=.38 if early else 1.48
    h.frenzy.next_roar=5.56
    h.rush.next_rush=6.9
    h.assault.next_grab=3.82
    h.assault.next_jump=7.24
    s.heard.connect(func(id,_pos,_length):
        if not cue.has(id):cue[id]=roundi(h.clock*60.))
    var throat:=-1
    var first:=-1
    var floor_hit:=-1
    var max_gap:=.0
    var depth:=INF
    var width:=.0
    var active:=0
    var broad:=0
    var relative:=.0
    var descent:=.0
    var volume_error:=.0
    var peak1:=.0
    var peak2:=.0
    var trough:=INF
    var overflow:=0
    for i in (246 if early else 324):
        await physics_frame
        drive(p,h,i/60.+3.69)
        await process_frame
        var oral=b.oral
        if b.landing_power>1. and floor_hit<0:floor_hit=roundi(h.clock*60.)
        if oral.remaining>.01 and throat<0:throat=roundi(h.clock*60.)
        if b.amount>.01:
            var account:float=b.release_left+oral.remaining+b.solver.metrics(false).injected
            volume_error=maxf(volume_error,absf(account-b.amount))
        if b.flux_ml<3.:continue
        if first<0:first=roundi(h.clock*60.)
        var origin:=oral.throat as Vector3
        var lower:=h.behavior.lower_tooth as Vector3
        depth=minf(depth,origin.distance_to(lower))
        max_gap=maxf(max_gap,oral.tip.distance_to(lower))
        var share:float=.0
        var count:=0
        for fraction in oral.share:
            share+=fraction
            if fraction>.032:count+=1
        if absf(share-1.)>.0001:overflow+=1
        var press:=b.release_age as float
        if press<.526:peak1=maxf(peak1,b.flux_ml)
        elif press<.642:trough=minf(trough,b.flux_ml)
        else:peak2=maxf(peak2,b.flux_ml)
        active+=1
        if count>=7 and oral.crest>.326:broad+=1
        width=maxf(width,oral.crest)
        var velocity:Vector3=b.discharge-h.motor.velocity.slide(Vector3.UP)
        relative=maxf(relative,velocity.dot(oral.forward))
        descent=minf(descent,-velocity.y) if active>1 else -velocity.y
    check(throat>0 and first-throat>=5 and floor_hit>first+4,"Finite travel from throat to teeth and ground at ticks %d, %d and %d"%[throat,first,floor_hit])
    check(depth>.323 and max_gap<.065,"Inlet at least %.3f m inside, lip gap %.3f m"%[depth,max_gap])
    check(relative<.96 and descent>.28,"Downward speed at least %.3f m/s, forward relative to body at most %.3f m/s"%[descent,relative])
    check(overflow==0 and active>45 and broad>18,"Distributed spill on %d/%d ticks, arch %.3f m"%[broad,active,width])
    check(peak1>trough*1.25 and peak2>trough*1.1,"Two contractions %.2f / %.2f / %.2f ml per tick"%[peak1,trough,peak2])
    var m=b.solver.metrics(true)
    var err:=absf(m.injected-m.deposited-m.airborne-m.adhered-m.pending-m.missed)
    check(volume_error<.024 and err<.02 and m.missed==.0 and b.oral.remaining<.01 and m.deposited>7100.,"Conservation from reservoir to film %.6f ml"%maxf(err,volume_error))
    check(absf(m.painted-m.adhered)<.01 and absf(m.stored+m.retired-m.deposited)<.02,"Stored films agree with the particle ledger")
    if early:
        check(m.deposited>m.injected*.97 and m.on_objects>0,"Open floor takes most of the spill before the first pallet")
    else:
        check(lab.get_node("Debris").broken>0,"The load broke the pallet")
        check(m.on_objects>0 and m.runoff>0 and m.painted>60.,"Timber carries moving liquid after breakup")
    if s.active_audio:
        check(cue.has("heave") and cue.has("spew") and cue.has("gullet") and cue.has("patter") and cue.heave<cue.spew and cue.spew<cue.gullet and abs(cue.gullet-first)<4 and abs(cue.patter-floor_hit)<4,"Audio follows physical release and impact %s"%str(cue))
    print("OUTPOUR failures=%d volume=%.3f ml peak=%d merges=%d"%[errors,m.injected,m.peak,m.merged])
    h.set_physics_process(false)
    p.set_physics_process(false)
    if s.active_audio:await s.stop_and_drain()
    lab.free()
    quit(1 if errors else 0)
