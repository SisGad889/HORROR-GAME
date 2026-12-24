extends Node3D
class Fragment extends RigidBody3D:
    signal touched(kind:String,point:Vector3,speed:float)
    var kind:String
    var incoming:=Vector3.ZERO
    var in_contact:=false
    var brass:=false
    var bounces:=0
    var grounded:=.0
    var spent:=false
    var edges:Array[PackedVector3Array]=[]

    func _integrate_forces(state:PhysicsDirectBodyState3D) -> void:
        if spent:return
        var count:=state.get_contact_count()
        if not count:
            grounded=.0
            in_contact=false
            incoming=state.linear_velocity
            return
        # A detached section can carry teeth. It retains its own hull,
        # bleeding reserve and impact behaviour even when named Tooth.
        var section:=has_meta(&"part")
        if section and in_contact:
            incoming=state.linear_velocity
            return
        var largest:=-1.
        var index:=-1
        for i in count:
            # Jolt reports the normal for this body in world space. A wall
            # may still be touching when the first floor contact arrives.
            var normal:=state.get_contact_local_normal(i)
            if not section and normal.y<.72:continue
            var v:=incoming-state.get_contact_collider_velocity_at_position(i)
            var speed:=maxf(absf(v.dot(normal)),state.get_contact_impulse(i).length()/mass)
            if speed>largest:
                largest=speed
                index=i
        incoming=state.linear_velocity
        if index<0:
            grounded=.0
            in_contact=false
            return
        if not in_contact:
            in_contact=true
            bounces+=1
            if largest>.72 or (not section and bounces==1):
                touched.emit(kind,state.get_contact_collider_position(index),largest)
        if section:return
        grounded+=state.step
        # Brass may rebound once. Time aloft never counts as resting.
        if brass:
            if bounces<2 and grounded<.083:return
        spent=true
        state.linear_velocity=Vector3.ZERO
        state.angular_velocity=Vector3.ZERO
        state.sleeping=true
        # A board, drum or fractured wall can go away without waking a
        # sleeping shell. End its life at the end of the bounce instead.
        if brass:
            var other:=state.get_contact_collider_object(index)
            if not other is StaticBody3D or other is AnimatableBody3D or (other.collision_layer&(64|128|256)) \
                or not other.constant_linear_velocity.is_zero_approx() or not other.constant_angular_velocity.is_zero_approx():
                get_parent()._retire.call_deferred(self,false)
                return
        _settle.call_deferred(state.get_contact_collider_position(index),state.get_contact_local_normal(index))

    func _settle(point:Vector3,normal:Vector3) -> void:
        if not is_inside_tree() or is_queued_for_deletion():return
        # Leave Jolt outside the contact callback, keeping the interpolated
        # mesh still visible. No per-tick scan of stationary debris.
        process_mode=Node.PROCESS_MODE_DISABLED
        var hull:=get_child(0) as CollisionShape3D
        var visual:=get_child(1) as MeshInstance3D
        # Thin skin and oblong clots extend beyond their simplified hulls.
        # Project the original CPU vertices once, without a mesh readback.
        if visual.mesh:
            if edges.is_empty() and not brass and hull.shape is ConvexPolygonShape3D:
                edges.append(hull.shape.points)
            var axis:=visual.global_basis.transposed()*normal
            var foot:=INF
            if edges.is_empty():foot=visual.mesh.get_aabb().get_support(-axis).dot(axis)
            for vertices in edges:
                for vertex in vertices:foot=minf(foot,vertex.dot(axis))
            var depth:=(point-visual.global_position).dot(normal)-foot
            if depth>.0:
                visual.global_position+=normal*depth
                visual.reset_physics_interpolation()
        edges.clear()
        hull.shape=null
        if not brass:get_parent()._retire(self)


## Dental fragments retain the exact crown, root and UVs cut from the model.
signal landed(kind:String,at:Vector3,speed:float)
var random:=RandomNumberGenerator.new()
var debris:Array[RigidBody3D]=[]
var splinters:Array[ArrayMesh]=[]
var outlines:Array[PackedVector3Array]=[]
var tissue:StandardMaterial3D
var sclera:StandardMaterial3D
var enamel:StandardMaterial3D
var tooth_count:=0
var count:=0
var resolved:=0
var fresh_skin:Material
var trails=preload("res://combat/geometry/strand.gd").new()
var impacts:=0
var severed:=0

# Only immutable attribute arrays cross the worker boundary. Collision
# bodies are still launched on the current tick, in their original order.
class Section:
    var surfaces:Array
    var colors:Array[Material]=[]
    var visual:MeshInstance3D
    var mesh:ArrayMesh

    func build() -> void:
        mesh=ArrayMesh.new()
        for data:Array in surfaces:
            if data.is_empty():continue
            var flags:=Mesh.ARRAY_CUSTOM_RGB_FLOAT<<Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT if data[Mesh.ARRAY_CUSTOM0]!=null else 0
            mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,data,[],{},flags)


class PartMeshes:
    var jobs:Array[Section]=[]
    var task:=-1

    func _init(result:Dictionary) -> void:
        for part:Dictionary in result.parts:
            var job:=Section.new()
            job.surfaces=[part.surface,part.eyes,part.lids,part.core]
            jobs.append(job)
        for part:Dictionary in result.chunks:
            var job:=Section.new()
            job.surfaces=[part.surface,part.core]
            jobs.append(job)
        if not jobs.is_empty():task=WorkerThreadPool.add_group_task(_build,jobs.size(),mini(3,jobs.size()),true)

    func _build(slot:int) -> void:
        jobs[slot].build()

    func publish() -> void:
        if task>=0:
            WorkerThreadPool.wait_for_group_task_completion(task)
            task=-1
        for job in jobs:
            for i in job.colors.size():job.mesh.surface_set_material(i,job.colors[i])
            job.visual.mesh=job.mesh


var pending:PartMeshes
var landing_materials:Dictionary[String,PhysicsMaterial]={}


func prepare(result:Dictionary) -> void:
    if result.chunks.is_empty() and result.parts.is_empty():return
    pending=PartMeshes.new(result)


func publish() -> void:
    if not pending:return
    pending.publish()
    pending=null


class Drain:
    var body:RigidBody3D
    var lip:Vector3
    var direction:Vector3
    var last:Vector3
    var source:int
    var duration:float
    var ml:float
    var age:=.0
    var paid:=.0

var drains:Array[Drain]=[]


func _ready() -> void:
    random.seed=8892281
    const BOUNCE:={"Tooth":.376,"Case":.32,"Stone":.231,"Sliver":.137,"Other":.067}
    for label:String in BOUNCE:
        var physics:=PhysicsMaterial.new()
        physics.bounce=BOUNCE[label]
        physics.friction=.54
        landing_materials[label]=physics
    tissue=StandardMaterial3D.new()
    tissue.albedo_color=Color("400810")
    tissue.roughness=.322
    tissue.clearcoat_enabled=true
    tissue.clearcoat=.329
    tissue.clearcoat_roughness=.398
    sclera=tissue.duplicate()
    sclera.albedo_color=Color("ddc7ae")
    enamel=tissue.duplicate()
    enamel.albedo_color=Color("a39981")
    for j in 9:
        splinters.append(_coagulum(random.randf()*TAU,random.randf_range(.27,.56)))


func _coagulum(turn:float,bend:float) -> ArrayMesh:
    const SPOKES:=16
    const ROWS:=10
    var shell:=SurfaceTool.new()
    var outline:=PackedVector3Array()
    shell.begin(Mesh.PRIMITIVE_TRIANGLES)
    for i in ROWS+1:
        var a:=PI*float(i)/ROWS
        var span:=sin(a)
        var y:=cos(a)
        for k in (1 if i==0 or i==ROWS else SPOKES):
            var b:=TAU*float(k)/SPOKES
            var fold:=1.+.139*sin(3.*b+turn+a)*span+.144*cos(a*4.+turn)+.067*cos(4.*b-2.*a)*span
            var ring:=span*fold
            var x:=ring*cos(b)*.74+bend*y*y-.091
            var z:=ring*sin(b)*.61+.139*y
            var vertex:=Vector3(x,y*.967+span*.126*sin(b+turn),z)
            outline.append(vertex)
            shell.add_vertex(vertex)
    outlines.append(outline)
    var south:=1+SPOKES*(ROWS-1)
    for k in SPOKES:
        var j:=(k+1)%SPOKES
        for id in [0,k+1,j+1,south,south-SPOKES+j,south-SPOKES+k]:
            shell.add_index(id)
        for i in ROWS-2:
            var x:=1+i*SPOKES+k
            var y:=1+i*SPOKES+j
            for id in [x,x+SPOKES,y+SPOKES,x,y+SPOKES,y]:
                shell.add_index(id)
    shell.generate_normals()
    return shell.commit()


func _retire(body:Fragment,hold:=true) -> void:
    if not is_instance_valid(body) or body.is_queued_for_deletion():return
    debris.erase(body)
    if body.kind=="Meat":
        for i in range(trails.fibers.size()-1,-1,-1):
            if trails.fibers[i].body==body:trails.fibers.remove_at(i)
    if hold:get_tree().create_timer(.125,false,true).timeout.connect(body.queue_free)
    else:body.queue_free()


func _launch(label:String,at:Vector3,velocity:Vector3,mass:float,geometry:Mesh,finish:Material,shape:Shape3D,size:=Vector3.ONE,part:Section=null) -> RigidBody3D:
    while debris.size()>=98:
        # Fine clot sprays are short-lived. A severed hand or head should
        # stay on the ground through subsequent shots.
        var victim:=-1
        for i in debris.size():
            if debris[i].has_meta(&"part"):continue
            if victim<0:victim=i
            if debris[i].spent:
                victim=i
                break
        if victim<0:break
        var old:RigidBody3D=debris.pop_at(victim)
        old.queue_free()
    var body:=Fragment.new()
    count+=1
    body.name=label+str(count)
    body.mass=mass
    body.collision_layer=0
    body.collision_mask=1|2|64|128
    body.continuous_cd=true
    body.kind=label
    body.brass=label=="Case" or label=="Magazine"
    if body.brass:body.collision_mask|=256
    body.max_contacts_reported=2
    body.incoming=velocity
    body.touched.connect(landed.emit)
    body.physics_material_override=landing_materials.get(label,landing_materials["Other"])
    var shell:=CollisionShape3D.new()
    shell.shape=shape
    body.add_child(shell)
    var visual:=MeshInstance3D.new()
    if part:part.visual=visual
    else:visual.mesh=geometry
    visual.material_override=finish
    visual.scale=size
    body.add_child(visual)
    add_child(body)
    body.global_position=at
    body.reset_physics_interpolation()
    body.linear_velocity=velocity
    body.angular_velocity=Vector3(random.randfn(),random.randfn(),random.randfn())*16.
    debris.append(body)
    return body


func release_tooth(hit:Dictionary,mat:Material) -> RigidBody3D:
    var geometry:=ArrayMesh.new()
    geometry.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,hit.fragment)
    var shape:=ConvexPolygonShape3D.new()
    shape.points=hit.fragment[Mesh.ARRAY_VERTEX]
    shape.margin=.001
    var launch:Vector3=hit.normal*random.randf_range(3.43,5.25)+hit.entry.basis.x*random.randf_range(-2.78,2.78)
    launch.y+=.97
    var body:=_launch("Tooth",hit.center,launch,.021,geometry,mat if mat else enamel,shape)
    body.touched.connect(_soft_landing.bind(.012))
    tooth_count+=1
    return body


func burst(result:Dictionary,num:int,eye:bool,rear:=false) -> void:
    var pose:Transform3D=result.exit_pose if rear else result.entry
    for i in num:
        var size:=random.randf_range(.009,.027)
        var material:=sclera if eye and i%3==1 else tissue
        var shape:=SphereShape3D.new()
        shape.radius=size*.569
        var local:=Vector3(random.randfn()*.489,random.randfn()*.49,1.)
        var velocity:Vector3=pose.basis*local*random.randf_range(.83,4.78)
        var pos:=pose.origin+pose.basis.z*.029
        var index:=random.randi_range(0,splinters.size()-1)
        var body:=_launch("Clot",pos,velocity,.009,splinters[index],material,shape,Vector3(size*1.53,size,size))
        body.edges.append(outlines[index])
        body.touched.connect(_soft_landing.bind(size))


func _soft_landing(label:String,point:Vector3,speed:float,radius:float) -> void:
    if not is_instance_valid(trails.blood) or label=="Limb" and speed<1.38:return
    var ml:=clampf(radius*speed*104.,4.,87.)
    if label=="Tooth" or label=="Clot":ml=clampf(radius*speed*8.,.36,1.4)
    var tip:=point+Vector3.UP*.021
    trails.blood.emit_jet(tip,tip,Vector3.DOWN*1.14,ml,.46,-1)
    impacts+=1


func _envelope(skin:PackedVector3Array,core:PackedVector3Array) -> ConvexPolygonShape3D:
    # Estimate the support hull with a bounded point cloud. Preserve the
    # extremes of the underside even when almost all vertices are in the skin.
    var hull:=ConvexPolygonShape3D.new()
    var points:=PackedVector3Array()
    for part:PackedVector3Array in [skin,core]:
        var stride:=maxi(1,floori(part.size()/81.))
        for i in range(0,part.size(),stride):points.append(part[i])
    hull.points=points
    hull.margin=.00072
    return hull


func release_skin(result:Dictionary,materials:Array[Material],frames:Array) -> void:
    var show:=not materials.is_empty()
    if show and not fresh_skin:
        var clone:ShaderMaterial=materials[0].duplicate()
        clone.set_shader_parameter("injured",false)
        clone.set_shader_parameter("loose_skin",true)
        clone.set_shader_parameter("spill_age",50.)
        fresh_skin=clone
    var order:=0
    var initial:=random.randf_range(-.714,1.173)
    for part:Dictionary in result.chunks:
        var job:=pending.jobs[result.parts.size()+order]
        if show:job.colors.assign([fresh_skin,materials[3]])
        var outer:PackedVector3Array=part.surface[Mesh.ARRAY_VERTEX]
        var interior:PackedVector3Array=part.core[Mesh.ARRAY_VERTEX]
        var hull:=_envelope(outer,interior)
        var frame:Transform3D=frames[part.anchor]
        var point:Vector3=part.center
        var radius:float=part.radius
        var unit:Vector3=part.normal
        var mass:=clampf(part.area*part.depth*618.,.012,2.38)
        var radial:Vector3=(point-frame.origin).slide(frame.basis.z)
        var angle:=initial+order*2.39
        var side:=frame.basis.x*cos(angle)+frame.basis.y*sin(angle)
        if radial.length_squared()>.000045:
            side=radial.normalized()*.76+side*.4
        var impulse:Vector3=(frame.basis.z*.434+unit*.55+side*1.11).normalized()
        var speed:=random.randf_range(3.21,5.15)*sqrt(result.energy)*clampf(pow(.34/mass,.147),.57,1.24)
        if part.rear:speed*=1.24
        if result.method==2:speed*=.68
        var launch:Vector3=impulse*speed+Vector3.UP*random.randf_range(.66,2.21)
        var body:=_launch("Meat",point,launch,mass,null,null,hull,Vector3.ONE,job)
        body.edges.append(outer)
        body.edges.append(interior)
        var roll_axis:=unit.cross(launch).normalized()
        var spin:float=clampf(speed*.319/maxf(radius,.016),8.,35.)
        body.angular_velocity=roll_axis*spin+unit*random.randf_range(-8.,8.)
        body.touched.connect(_soft_landing.bind(radius))
        var tip:=interior[0]
        for j in range(0,interior.size(),maxi(1,floori(interior.size()/56.))):
            if interior[j].dot(impulse)<tip.dot(impulse):tip=interior[j]
        trails.attach(body,point+tip,frame,part.anchor,radius)
        order+=1
        resolved+=1


func release_parts(result:Dictionary,materials:Array[Material],frames:Array,carried:Vector3,eyes:Image) -> void:
    var show:=not materials.is_empty()
    var frame:Transform3D=frames[result.anchor]
    var order:=0
    for part:Dictionary in result.parts:
        var job:=pending.jobs[order]
        order+=1
        var eye_film:ImageTexture
        for i in 4:
            if not show:break
            if job.surfaces[i].is_empty():continue
            var finish:ShaderMaterial=materials[i]
            if i==0:finish=finish.duplicate()
            if i==1 or i==2:
                # The live socket clears its film on removal. Snapshot its
                # last wetness and ocular rotation on the rigid head.
                finish=finish.duplicate()
                if eyes:
                    if not eye_film:eye_film=ImageTexture.create_from_image(eyes)
                    finish.set_shader_parameter("eye_film",eye_film)
            job.colors.append(finish)
        var hull:=ConvexPolygonShape3D.new()
        hull.points=part.hull
        hull.margin=.00072
        var point:Vector3=part.center
        var radius:float=part.radius
        var mass:=clampf(part.area*minf(part.section*.23,radius*.099)*661.,.038,84.)
        var unit:Vector3=part.normal
        var away:Vector3=(unit*1.35+result.direction*.86+Vector3.UP*.096).normalized()
        var speed:=clampf(1.48*sqrt(result.energy)/pow(mass,.227),.52,5.9)
        if result.method!=0:speed*=.63
        var launch:=carried.limit_length(6.)+away*speed+Vector3.UP*minf(.427,speed*.18)
        var tooth:bool=part.kind=="skin" and not part.crowns.is_empty()
        var body:=_launch("Tooth" if tooth else "Limb",point,launch,mass,null,null,hull,Vector3.ONE,job)
        if tooth:tooth_count+=part.crowns.size()
        body.set_meta(&"part",String(part.kind))
        var leverage:Vector3=part.origin-point
        var spin:Vector3=leverage.cross(result.direction)
        if spin.length_squared()<.0001:spin=frame.basis.x
        body.angular_velocity=spin.normalized()*clampf(speed*.81/maxf(radius,.036),1.31,17.)+unit*random.randf_range(-1.6,1.6)
        if not tooth:body.touched.connect(_soft_landing.bind(minf(radius,.26)))
        trails.attach(body,part.origin,frame,result.anchor,part.section)
        if not tooth and part.area>.009:
            var pool:=Drain.new()
            pool.body=body
            pool.lip=body.to_local(part.origin)
            pool.direction=-unit
            pool.last=part.origin
            pool.source=(1<<20)+456000+severed
            pool.ml=clampf(part.area*107.+part.section*26.,3.8,223.)
            pool.duration=.521+clampf(radius*1.14,.085,1.33)
            drains.append(pool)
        severed+=1


# No live vessel follows the detached mesh. Only its finite residual
# volume drains along the rotating edge, then the body can sleep.
func drain_parts(dt:float) -> float:
    var total:=.0
    for i in range(drains.size()-1,-1,-1):
        var pool:=drains[i]
        var body:=pool.body
        if not is_instance_valid(body) or body.is_queued_for_deletion() or body.sleeping:
            drains.remove_at(i)
            continue
        pool.age+=dt
        var fraction:=clampf((pool.age-.11)/(pool.duration-.11),.0,1.)
        var ml:=pool.ml*fraction*(2.-fraction)-pool.paid
        var position:=body.to_global(pool.lip)
        if ml>.61 or fraction>=1.:
            var speed:=body.linear_velocity+body.angular_velocity.cross(position-body.global_position)
            var stream:=speed.limit_length(8.)+body.global_basis*pool.direction*(.52-.36*fraction)+Vector3.DOWN*.45
            trails.blood.emit_jet(pool.last,position,stream,ml,.057,pool.source)
            pool.paid+=ml
            total+=ml
        pool.last=position
        if fraction>=1.:drains.remove_at(i)
    return total
