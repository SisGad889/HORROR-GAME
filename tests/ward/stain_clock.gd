extends "res://tests/detachment.gd"
## Compare every possible upload with one readback after eight physics ticks.
## A retained PackedByteArray must stay immutable while the next atlas changes.
const DT:=1./60.
const TARGET:=Vector3(.32,1.71,2.4)


func prime() -> int:
    var hit:=wm.strike(neutral,TARGET,Vector3.FORWARD,3.8,0,LIGHT,Vector3.RIGHT)
    if hit.is_empty():
        check(false,"Reference ray crosses intact skin")
        return -1
    return hit.anchor


func step(id:int,tick:int,rear:=-1) -> int:
    var supplied:=wm.feed(id,18.+sin(tick*.41)*1.25,.079,Vector3(.37,.1,.56))
    if rear>=0:
        supplied=wm.feed(rear,10.8,.062,Vector3(-.34,-.03,-.47)) and supplied
    if not supplied:check(false,"Active outlet accepts blood")
    var drops:=wm.bleed(neutral,DT)
    var direct:=wm.take_runoff()
    var eye:=wm.wash_eyes(Vector3.DOWN,.4*sin(.27*tick),DT)
    return hash([drops,direct,eye])


func simulate(stride:int,through:=false) -> Array:
    var result:=[]
    var id:int
    var rear:=-1
    if through:
        var hit:=strike(WRIST,LIGHT)
        if not hit.get("through",false) or hit.exit<0 or hit.exit==hit.anchor:
            check(false,"Light wrist hit opens a separate exit")
            return []
        id=hit.anchor
        rear=hit.exit
    else:
        id=prime()
    if id<0:return result
    var retained:=PackedByteArray()
    var saved:=0
    var outputs:=0
    var change:=0
    var maximum:=0
    for i in range(32 if through else 64):
        outputs=hash([outputs,step(id,i,rear)])
        if through and i==22:
            var other:=strike(MIDDLE,LIGHT)
            check(other.get("through",false),"New through hit while both first outlets flow")
        if (i+1)%stride!=0:continue
        var atlas:=wm.take_stain()
        if not atlas.is_empty():
            change+=1
            if retained.is_empty():
                retained=atlas
                saved=hash(retained)
        if not wm.take_stain().is_empty():check(false,"Unchanged mask has no upload")
        if (i+1)%8==0:
            var counts:=wm.census()
            maximum=maxi(maximum,counts.attached)
            result.append([hash(atlas),counts.fluid_pixels,counts.wet_pixels,counts.sheet_ml,outputs])
    check(change>2 and maximum>24,"Mobile layer and fresh residue, stride %d"%stride)
    check(not retained.is_empty() and hash(retained)==saved,"Previous frame survives later writes")
    return result


func _initialize() -> void:
    await process_frame
    lab=LAB.instantiate()
    root.add_child(lab)
    actor=lab.get_node("Hunter")
    trauma=lab.get_node("Trauma")
    neutral.resize(actor.pose.frames.size())
    neutral.fill(Transform3D.IDENTITY)
    wm=trauma.mesh
    var reference:=simulate(1)
    reset()
    check(wm.take_stain().is_empty(),"Reset clears the texture")
    var skipped:=simulate(8)
    check(reference.size()==8 and skipped==reference,"Same atlas, wet area, drops and volume after eight steps")
    var id:=prime()
    if id>=0:
        step(id,64)
        reset()
        check(wm.census().wet_pixels==0,"Restart waits for pending paint")
    reset()
    var wound:=simulate(1,true)
    reset()
    var batched:=simulate(8,true)
    check(wound.size()==4 and wound==batched,"Both sides survive a second hit and eight substeps")
    var scratch:=WoundMesh.new()
    wm=scratch
    reset()
    id=prime()
    if id>=0:
        for i in 25:step(id,i)
        var handle:=weakref(scratch) as WeakRef
        paused=true
        wm=trauma.mesh
        scratch=null
        paused=false
        check(handle.get_ref()==null,"Last reference released while paused")
    await lab.get_node("Acoustics").stop_and_drain()
    lab.queue_free()
    for _i in 3:await process_frame
    print("STAIN CLOCK checks=%d failures=%d"%[checks,failures])
    quit(1 if failures>0 else 0)
