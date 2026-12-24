extends SceneTree
## Use the shipped bind pose for reproducible structural tests, then a real
## moving Gallery actor for outlet retirement, ballistic and debris checks.
const LAB=preload("res://combat/Gallery.tscn")
const Anatomy=preload("res://combat/geometry/skin_map.gd")
const LIGHT:=1.
const HEAVY:=3.24
const MIDDLE:=[Vector3(-1.0716,.247315,1.638961),Vector3(.959404,-.056389,-.27634),Vector3(.177116,.882967,.434741)]
const WEB:=[Vector3(1.769726,1.348058,.213262),Vector3(-.422541,.015611,-.906209),Vector3(.767798,.537459,-.348745)]
const WRIST:=[Vector3(-1.363912,.58393,.848445),Vector3(-.508979,.720695,.47068),Vector3(-.84938,-.509198,-.138821)]
var checks:=0
var failures:=0
var lab:Node3D
var actor:CharacterBody3D
var trauma:Node3D
var wm:=WoundMesh.new()
var neutral:Array[Transform3D]=[]
var vertex_count:=0
var received:={}


func check(ok:bool,what:String) -> void:
    checks+=1
    if not ok:failures+=1
    print(("PASS " if ok else "FAIL ")+what)


func reset() -> void:
    if not Anatomy.bind_surface(actor,trauma.skin,wm):
        push_error("Could not bind anatomical test surface")
        failures+=1


func strike(ray:Array,energy:float,tool:=0) -> Dictionary:
    return wm.strike(neutral,ray[0]+ray[1]*.01,-ray[1],.71,tool,energy,ray[2])


func find_part(hit:Dictionary,kind:String) -> Dictionary:
    for piece:Dictionary in hit.get("parts",[]):
        if piece.kind==kind:return piece
    return {}


func intact_mesh(piece:Dictionary) -> bool:
    if not piece or piece.surface.is_empty() or piece.core.is_empty():return false
    for data:Array in [piece.surface,piece.core]:
        var v:PackedVector3Array=data[Mesh.ARRAY_VERTEX]
        var f:PackedInt32Array=data[Mesh.ARRAY_INDEX]
        if f.is_empty() or v.is_empty() or f.size()%3:return false
        if data[Mesh.ARRAY_BONES]!=null or data[Mesh.ARRAY_WEIGHTS]!=null:return false
        for p in v:
            if not p.is_finite():return false
        for i in f:
            if i<0 or i>=v.size():return false
    var points:PackedVector3Array=piece.hull
    if points.size()<4 or points.size()>56:return false
    for p in points:
        if not p.is_finite():return false
    return piece.surface[Mesh.ARRAY_CUSTOM0].size()==piece.surface[Mesh.ARRAY_VERTEX].size()*3


func extremity_visible(part:Dictionary,at:Vector3) -> bool:
    var points:PackedVector3Array=part.surface[Mesh.ARRAY_VERTEX]
    var normals:PackedVector3Array=part.surface[Mesh.ARRAY_NORMAL]
    var best:=-1.
    var ray:=Vector3.ZERO
    var where:=Vector3.ZERO
    for i in points.size():
        var p:Vector3=points[i]+part.center
        var distance:=p.distance_squared_to(at)
        if distance>best:
            best=distance
            ray=normals[i]
            where=p
    return not wm.probe(neutral,where+ray*.006,-ray,.012).is_empty()


func check_limb() -> void:
    reset()
    var small:=strike(WRIST,LIGHT)
    check(small and not small.severed and small.loss.palms==0,"A light hit leaves the thick wrist attached")
    check(small.live.size()==vertex_count and small.live.has(0) and small.live.has(1),"Live mask indexes the original imported skin")
    var first:PackedByteArray=small.live.duplicate()
    var hit:=strike(WRIST,HEAVY)
    check(first==small.live,"A later incision does not mutate an earlier live mask")
    reset()
    hit=strike(MIDDLE,HEAVY)
    var finger:=find_part(hit,"digit")
    check(intact_mesh(finger),"A transferred digit has its own skinned surface coordinates and sealed underside")
    if finger:
        check(hit.loss.digits[0]==4 and hit.loss.palms==0 and hit.loss.links[0]==2.,"Digit loss leaves adjacent tips and the rest of the arm intact")
        check(not extremity_visible(finger,hit.point),"The original tip no longer answers hit tests")
    var after:=strike(WRIST,HEAVY)
    var hand:=find_part(after,"arm")
    check(intact_mesh(hand) and after.loss.palms==1 and after.loss.digits[0]==127,"A subsequent wrist hit takes the remaining fingers")
    if hand:
        check(after.loss.links[0]>1. and after.loss.links[0]<2. and after.loss.links[1]==2.,"The arm keeps the actual proximal fraction")
        check(after.retired.has(hit.anchor) and not wm.feed(hit.anchor,1.,.04,Vector3.ZERO),"An emitter on the missing wrist cannot restart")
    reset()
    hit=strike(WEB,HEAVY)
    check(hit and hit.loss.digits[3]==4 and hit.loss.palms==0,"An independently torn web leaves its neighbour supported")
    reset()
    var slash:=strike(MIDDLE,LIGHT,2)
    var deeper:=strike(MIDDLE,LIGHT,2)
    check(slash and not slash.severed and deeper and deeper.loss.digits[0]&4,"Repeated transverse blade paths sever a thick digit")
    reset()
    var fresh:Dictionary=wm.census().loss
    check(fresh.digits==PackedInt32Array([0,0,0,0,0,0]) and fresh.palms==0 and fresh.links==PackedFloat32Array([2.,2.,3.,3.,2.,2.]),"Rebinding restores all six chains")


func neck_rays() -> Array:
    var rays:=[]
    for side in [1.,-1.]:
        for offset in [.04,.238,-.258,.432,-.355]:
            var target:Vector3=Vector3(.026,1.15,.575)+Vector3(.0,.743,-.669)*offset
            var ray:=Vector3(-side,.125,-.152).normalized()
            rays.append([target-ray*1.04,ray])
            rays.append([target-ray*1.04+Vector3(.0,.041,-.052),ray])
    return rays


func check_head() -> void:
    reset()
    var hit:={}
    for x in [-.12,.074,.21,.0,-.238]:
        hit=wm.strike(neutral,Vector3(x,1.951,2.1),Vector3.FORWARD,3.7,0,HEAVY,Vector3.RIGHT)
        if find_part(hit,"skull"):break
    check(intact_mesh(find_part(hit,"skull")) and hit.loss.skull>.01 and hit.loss.skull<.4 and not hit.loss.head,"Intersecting crown wounds can lift a skull plate")
    var rays:=neck_rays()
    for energy in [LIGHT,HEAVY]:
        reset()
        var hits:=0
        var label:="Pistol" if energy==LIGHT else "Revolver"
        for ray:Array in rays:
            var fired:=wm.strike(neutral,ray[0],ray[1],3.7,0,energy,Vector3.RIGHT)
            if not fired:continue
            hits+=1
            hit=fired
            if hit.loss.head:break
        print(label," neck series ",hits," hits, head lost ",hit.loss.head)
        if energy==LIGHT:
            check(not hit.loss.head or hits>=20,"Pistol cannot detach the head early")
            continue
        var head:=find_part(hit,"head")
        check(intact_mesh(head) and hit.loss.head and hit.loss.jaw and hit.loss.eyes==3 and hit.loss.palms==0,"The cervical cut transfers the face without removing attached arms")
        if not head:continue
        var counts:PackedInt32Array=wm.census().zones
        var remains:=0
        for i in range(100,135):remains+=counts[i]
        check(not head.eyes.is_empty() and not head.lids.is_empty() and counts[50]+counts[51]+counts[60]+counts[61]+remains==0,"Both original eyes, lids and remaining crowns leave the actor")
        check(hit.retired.size()>0,"The head transfer retires previous wound outlets")


func count_crowns(hit:Dictionary,crowns:PackedInt32Array) -> void:
    if hit.is_empty():return
    if hit.tooth:crowns[hit.tooth-100]+=1
    for part:Dictionary in hit.parts:
        for index:int in part.crowns:crowns[index-100]+=1


func retired_clean() -> bool:
    if received.retired.is_empty():return false
    for trail in trauma.trails:
        if received.retired.has(trail.anchor):return false
    for filament in trauma.pieces.trails.fibers:
        if received.retired.has(filament.anchor):return false
    for id:int in received.retired:
        if trauma.mesh.feed(id,1.,.04,Vector3.ZERO):return false
    return true


func moving_piece(kind:String) -> RigidBody3D:
    for body:RigidBody3D in trauma.pieces.debris:
        if body.get_meta(&"part","")==kind:return body
    return null


func check_gallery() -> void:
    var jaw:={}
    var crowns:=PackedInt32Array()
    crowns.resize(35)
    actor.set_physics_process(false)
    var pose:Transform3D=actor.global_transform
    actor.pose.frames.fill(pose)
    actor.pose.root_frame=pose
    actor.pose.submit()
    trauma.injured.connect(func(report:Dictionary):received=report)
    var count0:int=actor.debris.contact.sample_count
    var paw=actor.contacts.arms[0]
    for ray:Array in [MIDDLE,WRIST]:
        var shot_from:Vector3=pose*(ray[0]+ray[1]*.01)
        var removal:Dictionary=trauma.damage(shot_from,pose.basis*(-ray[1]),.71,0,HEAVY,pose.basis*ray[2])
        check(not removal.is_empty(),"Live strike reached the selected limb")
        if removal.is_empty():return
        if ray==MIDDLE:
            check(not paw.missing and paw.fingers[2].missing and not paw.fingers[1].missing,"Only the lost digit ceases pinning the floor")
        else:
            check(paw.missing and not paw.planted() and paw.hold==null,"Missing palm cannot support weight")
    await physics_frame
    await physics_frame
    check(actor.ik.capsules[2].disabled and not actor.ik.capsules[0].disabled,"Palm proxy retired, upper arm solid")
    check(actor.ik.capsules[1].shape.height<paw.lengths[1]+paw.radii[1]*2.,"Forearm volume stops at the actual cut")
    check(actor.debris.contact.sample_count<count0 and actor.injuries.samples_removed>0,"Retire missing skin from prop contacts")
    for y in [.826,.683,.942]:
        if jaw:break
        for x in [-.189,.325,-.255,.27]:
            var origin:=pose*Vector3(x,y,2.1)
            var hit:Dictionary=trauma.damage(origin,-pose.basis.z,3.7,0,HEAVY,pose.basis.x)
            count_crowns(hit,crowns)
            jaw=find_part(hit,"jaw")
            if jaw:break
    check(intact_mesh(jaw) and received.loss.jaw and not received.loss.head,"Trauma.injured carries the jaw state")
    if not jaw:return
    check(actor.injuries.jaw_missing and not actor.behavior.can_bite and not actor.rush.enabled,"Missing jaw blocks bites")
    check(actor.saliva.strands.is_empty() and not actor.blood.any_flow and not actor.frenzy.spit_enabled,"No airborne mouth attachments")
    check(retired_clean(),"All retired jaw anchors have stopped emitting")
    check(crowns.slice(17).count(1)==18,"Each lower crown leaves the rig exactly once")
    var counts:PackedInt32Array=trauma.mesh.census().zones
    var top:=0
    var bottom:=0
    for i in range(100,135):
        if i<117:top+=counts[i]
        else:bottom+=counts[i]
    check(top>0 and bottom==0 and counts[50]>0 and counts[51]>0,"No lower crowns remain beneath the upper arcade")
    var body:=moving_piece("jaw")
    check(is_instance_valid(body),"Gallery launched the jaw as a rigid body")
    if not body:return
    var before:=body.global_position
    var where:Vector3=pose*(trauma.mesh.eye_stats(0).origin+Vector3(-.14,.11,2.38))
    var aim:Dictionary=trauma.aim_test(50,where)
    var shot:Dictionary={}
    if aim:shot=trauma.damage(where,(aim.point-where).normalized(),12.,0,LIGHT,pose.basis.x)
    check(shot and shot.eye==0 and shot.loss.eyes==1,"An eye can be lost separately before the head")
    var old_census:PackedInt32Array=trauma.mesh.census().zones
    var head:={}
    for ray:Array in neck_rays():
        var hit:Dictionary=trauma.damage(pose*ray[0],pose.basis*ray[1],3.7,0,HEAVY,pose.basis.x)
        count_crowns(hit,crowns)
        head=find_part(hit,"head")
        if head:break
    check(intact_mesh(head) and received.loss.head and received.loss.jaw and received.loss.eyes==3,"Trauma.injured carries the loss of the remaining head")
    if not head:return
    check(retired_clean(),"Retired cervical and eye outlets cannot emit new blood")
    check(crowns.count(1)==35,"No tooth is duplicated after a previous jaw loss")
    check(received.eyes==2 and head.eyes[Mesh.ARRAY_INDEX].size()/3==old_census[51],"The detached head only carries the surviving globe")
    var skull:=moving_piece("head")
    check(is_instance_valid(skull),"Gallery launched the head as a rigid body")
    if not skull:return
    var model:MeshInstance3D=skull.get_child(1)
    check(model.mesh.get_surface_count()==4,"Skin, eye, lids and muscle share one rigid transform")
    check(actor.injuries.head_missing and actor.dead and actor.collapse!=null,"Headless body drops out of pursuit")
    var start:=skull.global_position
    actor.set_physics_process(true)
    for i in 12:await physics_frame
    check(actor.get_node("Cranium").disabled and actor.get_node("Mandible").disabled,"No invisible face collision")
    check(is_instance_valid(body) and body.global_position.distance_to(before)>.02,"The jaw moves independently of the face")
    check(is_instance_valid(skull) and skull.global_position.distance_to(start)>.02,"The eye and lids move with the physical head")
    var draining:=false
    for pool in trauma.pieces.drains:
        if pool.body==skull:draining=pool.paid>.0 and pool.paid<pool.ml
    check(draining,"Finite blood volume drains from the moving edge")
    for i in 108:await physics_frame
    check(trauma.pieces.drains.is_empty(),"Detached pieces stop bleeding after their reserve is spent")


func _initialize() -> void:
    await process_frame
    lab=LAB.instantiate()
    root.add_child(lab)
    actor=lab.get_node("Hunter")
    trauma=lab.get_node("Trauma")
    neutral.resize(actor.pose.frames.size())
    neutral.fill(Transform3D.IDENTITY)
    vertex_count=trauma.skin.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX].size()
    check_limb()
    check_head()
    await check_gallery()
    await lab.get_node("Acoustics").stop_and_drain()
    lab.queue_free()
    for i in 3:await process_frame
    print("DETACHMENT checks=",checks," failures=",failures)
    quit(1 if failures else 0)
