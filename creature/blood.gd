extends Node3D
## World-space liquid. Jolt is authoritative for the scene. The native
## solver mirrors static geometry and tracks each movable shape in its own frame.
## A wound can feed the same solver with emit_jet() on every physics tick.

@export_group("Liquid")
@export_range(64,12000,64) var capacity:=3200
@export_range(1,6) var subdivisions:=2
@export_range(.0,1.,.01) var cohesion:=.924
@export_range(.0,.85,.01) var viscosity:=.524
@export_range(.05,12.,.05) var regurgitation_litres:=11.48
@export_range(.01,.66,.01) var rim_speed:=.274
@export var fluid_seed:=99181
@export var fluid_surface:=true
signal overflow(at:Vector3)
signal hit_surface(point: Vector3,velocity: float,volume_ml: float)
const RIVULET=preload("res://shaders/rivulet.gdshader")
const DROPLET=preload("res://shaders/arterial.gdshader")
const STAIN=preload("res://shaders/film.gdshader")
const GRIT=preload("res://assets/basement/screed_mask.jpg")
@onready var actor: CharacterBody3D=$".."
@onready var mood: Node=$"../Frenzy"
var solver: BloodField
var trauma:Node
var stamps:MultiMesh
const FilmCompute=preload("res://creature/film_compute.gd")
var gpu:FilmCompute
var maps:TextureLayered
var film_material:ShaderMaterial
var collision_shapes: Dictionary={}
var shapes: Dictionary={}
var mounts: Dictionary={}
var materials: Dictionary={}
var overlays: Dictionary={}
var sleeping: Dictionary={}
var stained_shapes:=0
var active_shapes:=0
var water:Node
var droplets:=MultiMesh.new()
var batch:=MultiMeshInstance3D.new()
var shell:=ArrayMesh.new()
var surface_usec:=0
var surface_triangles:=0
var release_left:=.0
var amount:=.0
var last_tip:=Vector3.ZERO
var oral:=preload("res://creature/oral_flow.gd").new()
var any_flow:=false
var flux_ml:=.0
var discharge:=Vector3.ZERO
var pour:ShaderMaterial
var coat_age:=50.
var skin: ShaderMaterial
var last_speed:=Vector3.ZERO
var stream_id:=0
var release_age:=.0
var spit_strength:=.0
var display:=false
var elapsed_usec:=0
var prepared_tick:=-1
var prepare_usec:=0
var peak_instances:=0
var spill_clock:=.0
var splashes:=0
var landing:=Vector3.ZERO
var landing_power:=.0
var landing_ml:=.0
var last_splash:=.0


func _ready() -> void:
    solver=BloodField.new()
    trauma=get_node_or_null("../../Trauma")
    if trauma:capacity=maxi(capacity,4896)
    solver.configure(capacity,cohesion,viscosity,fluid_seed)
    display=DisplayServer.get_name()!="headless"
    mood.expulsion.connect(_ready_to_spit)
    water=get_node_or_null("../../Water")
    var architecture:=get_node_or_null("../../Corridor/Collision")
    if architecture:
        for body in architecture.get_children():
            register_solid(body)
    if not display:
        batch.free()
        set_process(false)
        return
    get_tree().process_frame.connect(_prepare_surface)
    skin=actor.get_node("Crawler/Skeleton3D/Dermis").get_surface_override_material(0)
    var sphere:=SphereMesh.new()
    sphere.radius=1.
    sphere.height=2.
    sphere.radial_segments=14
    sphere.rings=8
    droplets.transform_format=MultiMesh.TRANSFORM_3D
    droplets.use_custom_data=true
    droplets.mesh=sphere
    batch.multimesh=droplets
    batch.name="Fluent"
    var material:=ShaderMaterial.new()
    material.shader=DROPLET
    batch.material_override=material
    batch.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    batch.custom_aabb=AABB(Vector3(-32.,-4.,-30.),Vector3(75.,15.,75.))
    add_child(batch)
    batch.top_level=true
    batch.global_transform=Transform3D.IDENTITY
    batch.physics_interpolation_mode=Node.PHYSICS_INTERPOLATION_MODE_OFF
    var continuous:=MeshInstance3D.new()
    continuous.name="ContinuousFlow"
    continuous.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    continuous.physics_interpolation_mode=Node.PHYSICS_INTERPOLATION_MODE_OFF
    continuous.mesh=shell
    var paint:=ShaderMaterial.new()
    paint.shader=DROPLET
    pour=paint
    paint.set_shader_parameter("continuous",true)
    paint.set_shader_parameter("marbling",GRIT)
    continuous.material_override=paint
    batch.add_child(continuous)
    _setup_stains()


func _setup_stains() -> void:
    # Each layer has the original resolution and its one-cell gutter, so
    # filtered samples at a seam never touch an unrelated wall or floor.
    if RenderingServer.get_rendering_device() and not OS.get_cmdline_user_args().has("--cpu-film"):
        gpu=FilmCompute.new()
        solver.set_scatter(true)
        gpu.setup(solver)
    var plane:=QuadMesh.new()
    plane.size=Vector2.ONE
    stamps=MultiMesh.new()
    stamps.transform_format=MultiMesh.TRANSFORM_3D
    stamps.mesh=plane
    stamps.instance_count=solver.page_limit()
    stamps.visible_instance_count=0
    var mat:=ShaderMaterial.new()
    mat.shader=STAIN
    var corridor:=get_node_or_null("../../Corridor")
    if corridor:mat.set_shader_parameter("drain_end",corridor.get_meta(&"drain_end",20.))
    mat.set_shader_parameter("grit",GRIT)
    film_material=mat
    var node:=MultiMeshInstance3D.new()
    node.name="Film"
    node.physics_interpolation_mode=Node.PHYSICS_INTERPOLATION_MODE_OFF
    node.multimesh=stamps
    node.material_override=mat
    node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    add_child(node)
    node.top_level=true
    node.global_transform=Transform3D.IDENTITY


func _present_film() -> void:
    if gpu and gpu.state==FilmCompute.State.BUILDING:return
    if gpu and gpu.state==FilmCompute.State.FAILED:
        # Vulkan devices without RG8 storage still get the same full layers.
        solver.set_scatter(false)
        gpu.stop()
        gpu=null
        maps=null
    if not maps:
        if gpu:
            maps=gpu.tex
        else:
            var size:=solver.page_size()
            var blank:=Image.create_empty(size,size,false,Image.FORMAT_RG8)
            var layers:Array[Image]=[]
            layers.resize(solver.page_limit())
            layers.fill(blank)
            var cpu:=Texture2DArray.new()
            if cpu.create_from_images(layers)!=OK:
                push_error("Could not allocate the blood film layers")
                set_process(false)
                return
            maps=cpu
        film_material.set_shader_parameter("depth_map",maps)
    var pages:=stamps.visible_instance_count
    if gpu:
        var packet:=solver.stream_pages(stamps.get_rid())
        if not packet.is_empty():
            pages=packet.decode_u32(8)
            gpu.execute(packet)
    else:
        pages=solver.present_film(maps.get_rid(),stamps.get_rid())
    if pages!=stamps.visible_instance_count:stamps.visible_instance_count=pages


func _prepare_surface() -> void:
    # Only the final physics tick, including jets emitted by wounds, will be drawn.
    if fluid_surface and is_processing() and can_process():
        solver.prepare_surface(Engine.get_physics_interpolation_fraction())


func _exit_tree() -> void:
    if get_tree().process_frame.is_connected(_prepare_surface):
        get_tree().process_frame.disconnect(_prepare_surface)
    if solver:solver.flush_jobs()
    if gpu:gpu.stop()


func register_solid(body: Node3D) -> void:
    if collision_shapes.has(body):
        set_solid(body,true)
        return
    var ids:=PackedInt32Array()
    for c in body.get_children():
        if not c is CollisionShape3D or c.disabled: continue
        if c.shape is BoxShape3D:
            ids.append(solver.add_shape(c.global_transform,c.shape.size,false))
        elif c.shape is CylinderShape3D:
            var size:=Vector3(c.shape.radius*2.,c.shape.height,c.shape.radius*2.)
            ids.append(solver.add_shape(c.global_transform,size,true))
        else:continue
        shapes[ids[-1]]=c
    collision_shapes[body]=ids


# The id belongs to the plank, not its parent. A snapped weld only changes
# the body's velocity source. Its liquid and texture stay on the same board.
func track(shape:CollisionShape3D,mesh:MeshInstance3D=null) -> int:
    var id:=-1
    if shape.shape is BoxShape3D:
        id=solver.add_shape(shape.global_transform,shape.shape.size,false)
    elif shape.shape is CylinderShape3D:
        var r:float=shape.shape.radius
        id=solver.add_shape(shape.global_transform,Vector3(2.*r,shape.shape.height,2.*r),true)
    if id<0:return id
    shapes[id]=shape
    mounts[id]=shape
    if display and mesh:materials[id]=mesh.material_override
    solver.move_rigid(id,shape.global_transform,Vector3.ZERO,Vector3.ZERO)
    return id


func _move_solids() -> void:
    active_shapes=0
    for id in mounts:
        var shape:CollisionShape3D=mounts[id]
        var body:RigidBody3D=shape.get_parent()
        if body.sleeping and sleeping.get(id)==body:continue
        if body.sleeping:sleeping[id]=body
        else:sleeping.erase(id)
        active_shapes+=1
        var offset:=shape.global_position-body.to_global(body.center_of_mass)
        var velocity:=body.linear_velocity+body.angular_velocity.cross(offset)
        solver.move_rigid(id,shape.global_transform,velocity,body.angular_velocity)


func _overlay(id:int) -> ShaderMaterial:
    var node:=MeshInstance3D.new()
    var c:CollisionShape3D=shapes[id]
    var material:=ShaderMaterial.new()
    material.shader=RIVULET
    if c.shape is BoxShape3D:
        var box:=BoxMesh.new()
        box.size=c.shape.size
        node.mesh=box
    else:
        var cylinder:=CylinderMesh.new()
        cylinder.radial_segments=40
        cylinder.top_radius=c.shape.radius
        cylinder.bottom_radius=c.shape.radius
        cylinder.height=c.shape.height
        node.mesh=cylinder
        material.set_shader_parameter("cylinder",true)
    node.material_override=material
    node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    c.add_child(node)
    overlays[id]=node
    materials[id]=material
    return material


func _paint(mark:Dictionary) -> void:
    var id:int=mark.shape
    var material:ShaderMaterial=materials[id] if materials.has(id) else _overlay(id)
    var image:=Image.create_from_data(mark.width,mark.height,false,Image.FORMAT_RG8,mark.data)
    var texture:ImageTexture=material.get_shader_parameter("coating_map")
    if not texture:
        texture=ImageTexture.create_from_image(image)
        material.set_shader_parameter("coating_map",texture)
        material.set_shader_parameter("charts",mark.rects)
        material.set_shader_parameter("half_size",mark.half_size)
    else:
        RenderingServer.texture_2d_update(texture.get_rid(),image,0)
        if material.get_shader_parameter("stained"):return
    solver.bind_coating(id,texture.get_rid())
    stained_shapes+=1
    material.set_shader_parameter("stained",true)
    if overlays.has(id):overlays[id].visible=true


func set_solid(body: Node3D,active: bool) -> void:
    if collision_shapes.has(body):
        for id in collision_shapes[body]: solver.enable_shape(id,active)


func reset() -> void:
    if not solver:return
    prepared_tick=-1
    solver.clear()
    solver.configure(capacity,cohesion,viscosity,fluid_seed)
    release_left=.0
    release_age=.0
    amount=.0
    stream_id=0
    peak_instances=0
    coat_age=50.
    oral.clear()
    any_flow=false
    flux_ml=.0
    if skin:skin.set_shader_parameter("spill_age",coat_age)
    last_tip=Vector3.ZERO
    last_speed=Vector3.ZERO
    spill_clock=.0
    splashes=0
    landing=Vector3.ZERO
    landing_power=.0
    landing_ml=.0
    last_splash=-.1
    stained_shapes=0
    sleeping.clear()
    if stamps:stamps.visible_instance_count=0
    for overlay in overlays.values():overlay.visible=false
    for material in materials.values():material.set_shader_parameter("stained",false)
    if shell.get_surface_count():shell.clear_surfaces()
    if display and droplets.instance_count:droplets.visible_instance_count=0


func close_mouth() -> void:
    any_flow=false
    release_left=.0
    flux_ml=.0
    oral.clear()
    solver.set_throat(PackedVector4Array(),oral.WIDTH)


func _ready_to_spit(force: float) -> void:
    if actor.injuries.jaw_missing:return
    release_age=.0
    spit_strength=force
    amount=regurgitation_litres*1000.*force
    release_left=amount
    stream_id+=1
    oral.clear()
    discharge=Vector3.ZERO
    any_flow=true
    coat_age=50.


func emit_jet(from: Vector3,to: Vector3,v: Vector3,ml: float,spread: float,source: int) -> void:
    solver.emit_stream(from,to,v,ml,spread,source)


func _mouth(dt: float) -> void:
    var face=actor.behavior
    var upper:Transform3D=actor.pose.frames[actor.pose.ids[&"Skull"]]
    var lower:Transform3D=actor.pose.frames[actor.pose.ids[&"Jaw"]]
    var tip:Vector3=face.lower_tooth
    if last_tip.is_zero_approx():last_tip=tip
    last_speed=last_speed.lerp(((tip-last_tip)/dt).limit_length(6.),.54)
    flux_ml=.0
    if any_flow:
        release_age+=dt
        oral.place(upper,lower,tip)
        var t:=release_age
        var curve:=.546*smoothstep(.0,.356,t)+.358*smoothstep(.316,.663,t)+.096*smoothstep(.531,.935,t)
        var ml:=clampf(release_left-(1.-curve)*amount,.0,release_left)
        release_left-=ml
        var contraction:=mood.contraction(t) as float
        flux_ml=oral.advance(ml,2.553+.539*contraction,dt)
        solver.set_throat(oral.section,oral.WIDTH)
        if flux_ml>.000001:
            if oral.throughput-flux_ml<.0001:
                coat_age=.0
                overflow.emit(tip)
            # The velocity of the moving lip is inherited separately from
            # gravity. Tangential motion survives the spill over the teeth.
            var carry:Vector3=actor.motor.velocity.slide(Vector3.UP)
            var sway:=(last_speed-carry).limit_length(2.42)
            var along:=oral.forward
            var fall:=.789+.409*smoothstep(.0,211.,flux_ml)
            var current:=carry+sway.slide(along).slide(Vector3.UP)*.652
            current+=along*(rim_speed+clampf(sway.dot(along)*.331,-.143,.22))
            current+=Vector3.DOWN*(fall-clampf(sway.y*.31,-.27,.226))
            if discharge==Vector3.ZERO:discharge=current
            discharge=discharge.lerp(current,1.-exp(-dt*24.4))
            oral.spill(solver,flux_ml,stream_id,discharge,dt)
        oral.remember()
        if release_left<.000001 and oral.remaining<=.0:
            solver.set_throat(PackedVector4Array(),oral.WIDTH)
            any_flow=false
    if coat_age<44.:
        coat_age+=dt
        if skin:skin.set_shader_parameter("spill_age",coat_age)
    last_tip=tip


func prepare_flow(dt:float) -> void:
    # Skull and jaw are now final for the tick. The legs, torso and
    # obstacle response can run in parallel with the particle interactions.
    var start:=Time.get_ticks_usec()
    _mouth(dt)
    solver.prepare_step(dt,subdivisions)
    prepared_tick=Engine.get_physics_frames()
    prepare_usec=Time.get_ticks_usec()-start


func _physics_process(dt: float) -> void:
    if actor.clock<=0.:return
    var start:=Time.get_ticks_usec()
    if prepared_tick!=Engine.get_physics_frames():
        prepare_usec=0
        _mouth(dt)
    _move_solids()
    if display:
        solver.start_step(dt,subdivisions)
        # All poses and colliders are final now. The jets produced here enter
        # the next physics step after the current impact RNG has finished.
        if trauma and trauma.is_physics_processing() and trauma.can_process():
            trauma.advance_flow(dt)
        solver.finish_step()
    else:
        solver.step(dt,subdivisions)
    spill_clock+=dt
    var events:=solver.take_impacts()
    if water and not events.is_empty():water.spray(events)
    var sum:=Vector3.ZERO
    landing_power=.0
    landing_ml=.0
    var sound:=-1
    var score:=.0
    for i in range(0,events.size(),2):
        var value:=events[i+1].x*events[i+1].y
        landing_ml+=events[i+1].y
        landing_power+=value
        sum+=events[i]*value
        if value>score:
            score=value
            sound=i
    if landing_power>.00001:landing=sum/landing_power
    if sound>=0 and spill_clock>=last_splash+.068:
        last_splash=spill_clock
        hit_surface.emit(events[sound],events[sound+1].x,events[sound+1].y)
        splashes+=1
    elapsed_usec=prepare_usec+Time.get_ticks_usec()-start


func _process(_dt: float) -> void:
    var camera:=get_viewport().get_camera_3d()
    if camera:
        var xf:=camera.get_camera_transform()
        solver.set_view(camera.get_frustum(),xf.origin-xf.basis.z*((camera.near+camera.far)*.5))
    else:
        solver.set_view([],Vector3.ZERO)
    for mark in solver.take_coatings():_paint(mark)
    _present_film()
    var alpha:=Engine.get_physics_interpolation_fraction()
    var start:=Time.get_ticks_usec()
    if shell.get_surface_count():shell.clear_surfaces()
    surface_triangles=0
    if fluid_surface:
        if pour:
            pour.set_shader_parameter("anchor",oral.tip)
            pour.set_shader_parameter("flow_time",release_age)
        var data:=solver.draw_stream(alpha)
        if data.size()==3 and data[2].size():
            var channels:=[]
            channels.resize(Mesh.ARRAY_MAX)
            channels[Mesh.ARRAY_VERTEX]=data[0]
            channels[Mesh.ARRAY_NORMAL]=data[1]
            channels[Mesh.ARRAY_INDEX]=data[2]
            shell.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,channels)
            surface_triangles=data[2].size()/3
    surface_usec=Time.get_ticks_usec()-start
    var buffer:=solver.visible_buffer(alpha,fluid_surface and surface_triangles>0)
    var counts:=solver.instance_counts()
    peak_instances=maxi(peak_instances,counts.y)
    if buffer.size()>(droplets.instance_count<<4):
        droplets.instance_count=buffer.size()>>4
    droplets.visible_instance_count=counts.x
    if counts.x:droplets.buffer=buffer
