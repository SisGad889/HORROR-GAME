extends "res://tests/capture.gd"
## Use -- --test --props [--second] [--dense]. All measurements, including
## the optional mesh trace, are taken after the same completed physics tick.
var failures:=0
var out:FileAccess
var shapes:FileAccess
var folds:FileAccess
var shells: Array[CollisionShape3D]=[]
var matrices:=PackedVector3Array()
var colliders:=PackedVector3Array()
var list:Array=[]
var released:=0


func expect(ok:bool,what:String) -> void:
    if not ok:failures+=1
    print(("PASS " if ok else "FAIL ")+what)


func start_recording(rig,trial:String) -> void:
    var folder:="res://.work/tests/"
    DirAccess.make_dir_recursive_absolute(folder)
    out=FileAccess.open(folder+trial+".bin",FileAccess.WRITE)
    shapes=FileAccess.open(folder+trial+"-props.bin",FileAccess.WRITE)
    var names:=PackedStringArray()
    for i in rig.frames.size():names.append(rig.skeleton.get_bone_name(i))
    out.store_line(",".join(names))
    names.clear()
    for c in list:names.append(str(c.get_parent().name,"-",c.name))
    shapes.store_line(",".join(names))
    folds=FileAccess.open(folder+trial+"-dents.bin",FileAccess.WRITE)
    names.clear()
    for c in list:
        if c.get_parent().shell:
            names.append(str(list.find(c)))
            shells.append(c)
    folds.store_line(",".join(names))
    matrices.resize(1+rig.frames.size()*4)
    colliders.resize(list.size()*5)


func record(rig,position:Vector3) -> void:
    matrices[0]=position
    for i in rig.frames.size():
        var xf:Transform3D=rig.frames[i]
        matrices[4*i+1]=xf.basis.x
        matrices[4*i+2]=xf.basis.y
        matrices[4*i+3]=xf.basis.z
        matrices[4*i+4]=xf.origin
    out.store_buffer(matrices.to_byte_array())
    for i in list.size():
        var c:CollisionShape3D=list[i]
        var xf:=c.global_transform
        colliders[5*i]=xf.basis.x
        colliders[5*i+1]=xf.basis.y
        colliders[5*i+2]=xf.basis.z
        colliders[5*i+3]=xf.origin
        colliders[5*i+4]=c.shape.size*.5 if c.shape is BoxShape3D else c.get_parent().shell.bounds()*Vector3(-1.,1.,1.)
    shapes.store_buffer(colliders.to_byte_array())
    for c in shells:
        var body=c.get_parent()
        var description:PackedVector4Array=body.shell.description()
        var count:=description.size()/3
        description.resize(30)
        var axis:Vector3=body.shell.load_axis()
        var angle:=9. if axis.y>.5 else atan2(axis.z,axis.x)
        description.append(Vector4(count,body.floor_distance(body.global_transform),body.shell.reduction(),angle))
        folds.store_buffer(description.to_byte_array())


func _initialize() -> void:
    await process_frame
    var lab:=SCENE.instantiate()
    root.add_child(lab)
    var h=lab.get_node("Hunter")
    var p=lab.get_node("Player")
    var d=lab.get_node("Debris")
    var args:=OS.get_cmdline_user_args()
    var alternate:=args.has("--second")
    if not d.enabled_here:
        push_error("Use -- --test --props")
        lab.free()
        quit(1)
        return
    h.frenzy.next_spit=.38
    h.frenzy.next_roar=5.56
    h.rush.next_rush=6.9
    h.assault.next_grab=3.82
    h.assault.next_jump=7.24
    if alternate:h.layers.choose_encounter(411071)
    list=h.blood.mounts.values()
    var total:=.0
    var planks:=0
    var drums:=0
    var initial:int=d.bodies.size()
    for b in d.bodies:
        total+=b.mass
        if b.members.size()>1:planks+=1
        if b.shell:drums+=1
    d.separated.connect(func(_pt,n,_v):released+=n)
    if args.has("--dense"):
        start_recording(h.pose,"freight-b" if alternate else "freight-a")
    var low:=1.
    var high:=1.
    var bottom:=.0
    var finite:=true
    var last:=Vector3.ZERO
    var idle:=0
    var stalled:=0
    var costs:=PackedInt32Array()
    var near:=0
    var max_speed:=.0
    var ties:=0
    for i in 1740:
        await physics_frame
        drive(p,h,i/60.+3.69)
        await process_frame
        if out:record(h.pose,h.global_position)
        low=minf(low,h.tissue.volume_ratio)
        high=maxf(high,h.tissue.volume_ratio)
        if i>30 and h.global_position.distance_to(p.global_position)>3.31:
            idle=idle+1 if last.distance_to(h.global_position)<.001 else 0
            stalled=maxi(stalled,idle)
            near+=int(absf(d.course)>.1)
        last=h.global_position
        costs.append(d.cost)
        for hand in h.contacts.arms:
            if hand.planted() and hand.hold.deck:ties+=1
        for b in d.bodies:
            if b.sleeping:continue
            finite=finite and b.global_transform.is_finite() and b.linear_velocity.is_finite() and b.angular_velocity.is_finite()
            bottom=minf(bottom,b.floor_distance(b.global_transform))
            max_speed=maxf(max_speed,b.linear_velocity.length())
    if out:
        out.close()
        shapes.close()
        folds.close()
    var remaining:=.0
    var past:=0
    var accounted:={}
    for b in d.bodies:
        remaining+=b.mass
        if b.shell and b.position.x<h.position.x-1.:past+=1
        for c in b.members:accounted[c]=b
    var preserved:bool=accounted.size()==list.size() and list.size()==d.pieces
    for c in list:
        preserved=preserved and is_instance_valid(c) and accounted.has(c) and c.get_parent()==accounted[c] and not c.disabled and c.is_inside_tree()
    var m:Dictionary=h.blood.solver.metrics(true)
    var error:=absf(m.injected-m.airborne-m.adhered-m.deposited-m.pending-m.missed)
    error=maxf(error,absf(m.stored+m.retired-m.deposited))
    error=maxf(error,absf(m.painted-m.adhered))
    costs.sort()
    expect(preserved and d.bodies.size()==initial+released-d.broken and absf(remaining-total)<.003,"All physical parts, liquid charts and mass survive fracture")
    expect(d.broken>=planks-1 and d.stepped>=2 and ties>5,"Palms use moving supports and release fasteners")
    expect(d.dents>0 and d.max_dent>.035,"Plastic yielding of the shell")
    expect(d.falling>=2 and past>=1 and near>20 and d.effort>.12,"Sidestep, toppling and overtaking")
    expect(d.ground_strikes>12 and d.moves>15 and d.rolled>.24,"Impact and rolling response")
    expect(finite and bottom>=-.0041 and max_speed<9. and low>.938 and high<1.064,"Floor, finite velocities and bulk volume")
    expect(m.on_objects>12 and m.coatings>=2 and m.injected>1000. and error<.065,"Fluid remains bound to mobile shapes")
    expect(h.global_position.x>14.1 and stalled<32 and closest<2.8,"Sustained pursuit through the turn and narrowing")
    print("OBSTACLES failures=%d parts=%d planks=%d/%d steps=%d barrels=%d/%d passed=%d rolled=%.2fm dents=%d/%.1fmm strikes=%d slams=%d floor=%.2fmm fluid_error=%.6fml volumes=%.4f..%.4f peak=%.2f p95_cpu=%dus"%[failures,accounted.size(),d.broken,planks,d.stepped,d.falling,drums,past,d.rolled,d.dents,1000.*d.max_dent,d.ground_strikes,d.walloped,bottom*1000.,error,low,high,max_speed,costs[1653]])
    lab.free()
    quit(1 if failures>0 else 0)
