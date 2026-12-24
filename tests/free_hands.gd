extends SceneTree
## Hold seekers off the wall for a moment, then let them catch again.
## Measure actual solved fingers relative to the metacarpals as well as
## commands, so a change that only updates a target cannot pass this test.

const SCENE:=preload("res://Main.tscn")
const Arm:=preload("res://creature/limb.gd")

func _initialize() -> void:
    await process_frame
    var lab:=SCENE.instantiate()
    root.add_child(lab)
    var p=lab.get_node("Player")
    var h=lab.get_node("Hunter")
    h.rush.enabled=false
    h.assault.enabled=false
    h.frenzy.next_roar=.46
    h.frenzy.next_spit=12.
    p.enabled=false
    var previous:={}
    var vel:={}
    var shapes:={}
    var peaks:={}
    var changes:={}
    var tips:={}
    var pins:=.0
    var contacts:=0
    var recovered:=0
    var active:=0
    var phases:={}
    for i in 298:
        await physics_frame
        p.position=Vector3(.34*sin(i*.019),0.,h.position.z+4.08)
        if i==29:h.contacts.blocked=60
        if i==153:h.contacts.blocked=0
        if i in [31,76,122,166]:h.balance.commit(1. if i%2 else -1.,1.)
        if i<2:continue
        for a:Arm in h.contacts.arms:
            var j:=a.id
            var delta:=a.reflex.offset
            var tip:=a.fingers[2].last[-1]
            var shape:Vector3=h.pose.frames[a.palm].basis.transposed()*(tip-a.points[-1])
            if a.planted():
                contacts+=1
                pins=maxf(pins,maxf(a.wrist.distance_to(a.points[-1]),delta.length()))
                if i>154:recovered|=(1<<j)
            elif i>50 and i<=153 and j>=2:
                peaks[j]=maxf(peaks.get(j,.0),delta.length())
                var step:Vector3=delta-previous[j]
                if step.dot(vel.get(j,Vector3.ZERO))<-.00001:changes[j]=changes.get(j,0)+1
                vel[j]=step
                tips[j]=maxf(tips.get(j,.0),shape.distance_to(shapes[j]))
                if absf(h.balance.tilt)>.145 and delta.length()>.012:active+=1
                if i==102:phases[roundi(a.reflex.wave*20.)]=true
            previous[j]=delta
            shapes[j]=shape
    var ok:=pins<.0002 and contacts>300 and recovered==63 and phases.size()==4 and active>120
    for j in range(2,6):
        ok=ok and changes.get(j,0)>=4 and peaks.get(j,.0)>.035 and tips.get(j,.0)>.004
    print("%s Free wrists peaks %s, reversals %s, fingers %s, loaded drift %.3f mm, %d pins, mask %d, %d bent hand-frames, %d phases"%["PASS" if ok else "FAIL",peaks,changes,tips,pins*1000.,contacts,recovered,active,phases.size()])
    lab.free()
    quit(0 if ok else 1)
