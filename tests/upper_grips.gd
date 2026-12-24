extends SceneTree
## The 09 shot, plus other seeds. Measure both starts and trajectories.
## A staggered timer alone does not ensure the palms move independently.

const SCENE:=preload("res://Main.tscn")
const Arm:=preload("res://creature/limb.gd")

func _initialize() -> void:
    await process_frame
    var failures:=0
    var sequences:={}
    for seed_value in [91946,54289,916278]:
        var lab:=SCENE.instantiate()
        root.add_child(lab)
        var p=lab.get_node("Player")
        var h=lab.get_node("Hunter")
        h.contacts.hand_seed=seed_value
        h.reset_at(h.global_transform)
        h.frenzy.next_roar=.46
        h.frenzy.next_burst=3.63
        h.frenzy.next_spit=12.
        h.rush.enabled=false
        p.enabled=false
        p.camera.fov=52.
        p.camera.position.y=1.285
        p.camera.rotation.x=-.044
        var last:=PackedVector3Array()
        var start:=-30
        var previous:=PackedInt32Array([-1,-1,-1,-1])
        var changes:=0
        var syncs:=0
        var mask:=0
        var timed:=0
        var sequence:=""
        var histories:=[[],[],[],[]]
        var prior_hand:=-1
        var pairs:={}
        for i in 216:
            await physics_frame
            p.position=Vector3(.34*sin(i*.019),0.,h.position.z+4.08)
            p.rotation.y=atan2(p.position.x-h.position.x,4.08)
            if i==0:continue
            for j in 4:
                var a: Arm=h.contacts.arms[j+2]
                if i==1:last.append(a.points[-1])
                var step:=last[j].distance_to(a.points[-1])
                histories[j].append(step)
                last[j]=a.points[-1]
                if a.phase==Arm.Phase.TRANSFER and previous[j]!=a.phase:
                    if i-start<=4:syncs+=1
                    start=i
                    changes+=1
                    sequence+=str(j)
                    pairs[prior_hand*4+j]=true
                    prior_hand=j
                if a.planted() and a.load>.016:
                    mask|=1<<j
                    timed+=1
                previous[j]=a.phase
        var most_alike:=.0
        for a in 3:
            for b in range(a+1,4):
                most_alike=maxf(most_alike,correlation(histories[a],histories[b]))
        var ok:=changes>=15 and syncs<=1 and not sequences.has(sequence) and pairs.size()>=7 and mask==15 and timed>162 and most_alike<.65
        sequences[sequence]=true
        print("%s Upper hands seed %d, starts %d, <=4 ticks %d, peak speed correlation %.2f, loads %d, order %s"%["PASS" if ok else "FAIL",seed_value,changes,syncs,most_alike,timed,sequence])
        if not ok:failures+=1
        lab.free()
    quit(0 if failures==0 else 1)


func correlation(a: Array,b: Array) -> float:
    var sx:=.0
    var sy:=.0
    var sqx:=.0
    var sqy:=.0
    var dot:=.0
    for i in a.size():
        sx+=a[i]
        sy+=b[i]
        sqx+=a[i]*a[i]
        sqy+=b[i]*b[i]
        dot+=a[i]*b[i]
    var n:=float(a.size())
    return (n*dot-sx*sy)/sqrt(maxf(.0000001,(n*sqx-sx*sx)*(n*sqy-sy*sy)))
