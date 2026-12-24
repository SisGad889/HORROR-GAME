extends SceneTree
## The diagnostic injects ballistic reports at the point where a complete
## projectile has been resolved. tests/escape.gd also fires the actual gun.

const LAB=preload("res://combat/Gallery.tscn")
const Trauma=preload("res://combat/affliction.gd")
var failures:=0
var checks:=0
var opened:=0


func check(good:bool,label:String) -> void:
    checks+=1
    if not good:
        failures+=1
        print("FAIL ",label)


func wound(zone:int,p:=Vector3(.171,1.14,1.101),method:=0) -> Dictionary:
    return {"zone":zone,"rest":p,"method":method}


func _initialize() -> void:
    await process_frame
    var lab:=LAB.instantiate()
    root.add_child(lab)
    var gate=lab.get_node("Affliction")
    var mood=lab.get_node("Hunter/Frenzy")
    var gun=lab.get_node("Ballistics")
    gate.unlocked.connect(func():opened+=1)
    check(gate.face_hits==0 and not mood.spit_enabled,"No prior injury")
    mood.retch()
    check(not mood.owns_mouth(),"Exertion cannot bypass the gate")
    for zone in [0,4,10,15,20,25,30,35]:
        check(not Trauma.facial(wound(zone)),"Excluded zone %s"%zone)
    for zone in [1,2,3,50,51,60,61,100,124,134]:
        check(Trauma.facial(wound(zone)),"Included zone %s"%zone)
    var rear:=wound(1,Vector3(.01,1.24,.102))
    var crown:=wound(1,Vector3(.23,2.211,1.062))
    var side:=wound(2,Vector3(.74,1.04,.91))
    gate._projectile({"wounds":[]})
    gate._projectile({"wounds":[wound(0),rear,crown,side]})
    check(gate.face_hits==0 and opened==0,"Back, crown, side and wall")
    gate._edge(wound(1))
    check(gate.face_hits==0,"Raw bullet wound not counted before resolution")
    gun.resolved.emit({"wounds":[wound(1),wound(51),wound(4)]})
    mood.retch()
    check(gate.face_hits==1 and not mood.spit_enabled and not mood.owns_mouth() and opened==0,"One penetrating projectile")
    gate._projectile({"wounds":[wound(60),wound(1),wound(2)]})
    var scheduled:float=mood.next_spit
    check(gate.face_hits==2 and mood.spit_enabled and opened==1 and scheduled>mood.clock,"Second real face impact unlocks the reflex")
    gate._projectile({"wounds":[wound(106)]})
    check(gate.face_hits==3 and opened==1 and mood.next_spit==scheduled,"A later hit never restarts the delay")
    gate.reset()
    gate._edge(wound(1,Vector3(.12,1.,1.),1))
    check(not mood.spit_enabled and gate.face_hits==1,"New round and a sharp contact")
    gate._edge(wound(2,Vector3(.12,.9,1.),2))
    check(mood.spit_enabled and opened==2,"Second sharp contact")
    gate.reset()
    check(not mood.spit_enabled and gate.face_hits==0,"Restart clears the gate")
    await lab.get_node("Acoustics").stop_and_drain()
    lab.free()
    print("AFFLICTION checks=%d failures=%d"%[checks,failures])
    quit(1 if failures>0 else 0)

