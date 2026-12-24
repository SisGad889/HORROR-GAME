extends SceneTree
## Compare the queued and immediate paths on the same poses. Exercise a
## changing surface, compound velocities, metal dents and partial batches.
var rng:=RandomNumberGenerator.new()
var checks:=0
var failures:=0


func offset(span:float) -> Vector3:
    return Vector3(rng.randf_range(-span,span),rng.randf_range(-span,span),rng.randf_range(-span,span))


func check(a:Variant,b:Variant,what:String) -> void:
    checks+=1
    if a is PackedVector3Array or a is PackedFloat32Array:
        a=a.to_byte_array()
        b=b.to_byte_array()
    if a!=b:
        failures+=1
        if failures<5:print("FAIL ",what," ",checks)


func run(size:int,steps:int) -> void:
    var sync:=ContactSkin.new()
    var queued:=ContactSkin.new()
    sync.budget()
    queued.budget()
    var points:=PackedVector3Array()
    var ids:=PackedInt32Array()
    var weights:=PackedFloat32Array()
    var mapping:=PackedInt32Array()
    var parents:=PackedInt32Array()
    var retained:=PackedByteArray()
    var flex:=PackedFloat32Array()
    var frame:Array[Transform3D]=[]
    for i in 53:
        mapping.append(i)
        parents.append(i-1)
        flex.append(rng.randf() if i%5!=0 else .0)
        frame.append(Transform3D.IDENTITY)
    for i in size:
        points.append(offset(.8))
        retained.append(1)
        for k in 4:
            ids.append(rng.randi_range(0,52))
            weights.append(rng.randf() if k<=i%4 else .0)
    check(sync.bind_surface(points,ids,weights,mapping,.011),queued.bind_surface(points,ids,weights,mapping,.011),"samples")
    var walls:Array[Transform3D]=[]
    var sizes:=PackedVector3Array()
    for i in 12:
        var xf:=Transform3D(Basis(offset(1.).normalized(),rng.randf_range(-1.6,1.6)),offset(1.33))
        var half:=offset(.26).abs()+Vector3.ONE*.076
        if i%2==1:half.x=-half.z
        walls.append(xf)
        sizes.append(half)
    for solver in [sync,queued]:
        solver.configure_barriers(walls,sizes)
        solver.compliance(flex)
    var drum:=DrumShell.new()
    for step in steps:
        var dt:float=rng.randf_range(.005,.034)
        for i in frame.size():
            frame[i]=Transform3D(Basis(offset(1.).normalized(),rng.randf_range(-.163,.165)),offset(.063))
        if step%7==3:
            for i in range(step,retained.size(),17):retained[i]=0
            check(sync.retain_surface(retained),queued.retain_surface(retained),"after cut")
        if step%4==0:
            drum=DrumShell.new()
            var axis:Vector3=Vector3.UP if step%8==0 else Vector3(.8,0.,.6)
            drum.press(axis,rng.randf_range(.4,.924))
        var requests:Array=[]
        var center:=offset(.74)
        sync.update(frame,dt,step%17==0)
        queued.start_update(frame,dt,step%17==0)
        for slot in (step%14):
            var xf:=Transform3D(Basis(offset(1.).normalized(),rng.randf_range(-1.6,1.6)),offset(.87))
            var half:=offset(.24).abs()+Vector3.ONE*.014
            var barrel:=slot%3==0
            var shell:DrumShell=drum if barrel else null
            if barrel:half=shell.bounds()
            if slot%4==0:
                xf.basis=Basis.IDENTITY
                xf.origin.y=.051
            if slot%5==1:xf.origin.z+=6.
            var velocity:=offset(2.)
            var angular:=offset(.8)
            queued.queue_probe(xf,half,barrel,Vector3.BACK,Vector3.RIGHT,velocity,angular,.017,shell,slot%4!=3)
            if slot%4==1 or step%3==1:velocity+=offset(.13)
            requests.append([xf,half,barrel,Vector3.BACK,Vector3.RIGHT,velocity,angular,.017,shell,slot%4!=3])
        queued.dispatch(center)
        if step%2==0:queued.finish()
        var next:=queued.next_probe(requests.size())
        for i in requests.size():
            var full:PackedVector3Array=sync.probe.callv(requests[i])
            var staged:=PackedVector3Array()
            if i==next:staged=queued.probe.callv(requests[i])
            check(full,staged,"probe")
            if full.size()>3:
                var motion:=offset(.081)
                check(sync.conflict(motion),queued.conflict(motion),"conflict")
                sync.displaced(motion)
                queued.displaced(motion)
            if next==i:next=queued.next_probe(requests.size())
        check(next,-1,"end of queue")
        if step%5==2:center+=Vector3.RIGHT*4.
        sync.barriers(center)
        queued.barriers(center)
        check(sync.project(parents,dt),queued.project(parents,dt),"projection")
        check(sync.budget().slice(2),queued.budget().slice(2),"counts")



# Drop the last owning reference at each stage of the producer handoff.
# The workers read disjoint buffers that belong to the solver itself.
func retire_pending() -> void:
    var points:=PackedVector3Array()
    var ids:=PackedInt32Array()
    var weights:=PackedFloat32Array()
    var live:=PackedByteArray()
    for i in 16400:
        points.append(Vector3(i%124,i%5,i/124)*.035)
        ids.append_array(PackedInt32Array([0,0,0,0]))
        weights.append_array(PackedFloat32Array([1.,0.,0.,0.]))
        live.append(1)
    var frame:Array[Transform3D]=[Transform3D.IDENTITY]
    var box:=PackedVector3Array([Vector3.ONE])
    for step in 16:
        var solver:=ContactSkin.new()
        check(solver.bind_surface(points,ids,weights,PackedInt32Array([0]),.02),points.size(),"worker samples")
        solver.configure_barriers(frame,box)
        solver.start_update(frame,1./60.,true)
        if step%4==0:continue
        if step%4>=2:
            for j in 6:
                solver.queue_probe(frame[0],box[0],false,Vector3.BACK,Vector3.RIGHT,
                        Vector3.ZERO,Vector3.ZERO,.016,null,false)
        solver.dispatch(Vector3.ZERO)
        if step%4==3:
            live[step]=0
            check(solver.retain_surface(live),points.size()-1-step/4,"cut while pending")
            solver.start_update(frame,1./60.,false)
            solver.dispatch(Vector3.ZERO)


func _initialize() -> void:
    retire_pending()
    rng.seed=47124
    run(175,76)
    run(17933,40)
    print("QUEUED CONTACTS ",checks," checks, ",failures," failures")
    quit(1 if failures>0 else 0)
