extends Node3D
## Collider proxies are deliberately excluded from wound selection. Tests and
## weapons cut the same posed triangles that are sent to the renderer.
enum Tool { BULLET, THRUST, SLICE }
# Same solver and collisions as the oral waterfall, with the thin-stream
# renderer enabled for cut vessels.
const FINE:=1<<20
const SkinCompute=preload("res://combat/skin_compute.gd")
const Anatomy=preload("res://combat/geometry/skin_map.gd")
const RAW=preload("res://combat/geometry/torn.gdshader")
const PIECES=preload("res://combat/geometry/fragments.gd")
signal injured(result:Dictionary)
signal withdrew(anchor:int,at:Vector3)

class Bleed:
    var anchor:int
    var prev:Vector3
    var speed:=Vector3.ZERO
    var jet:float
    var rate:float
    var fade:float
    var clock:=.0
    var plugged:=false
    var volume:=.0
    var pulse:=.0
    var stop:=.0
    var plug_id:=-1
    var width:=.0
    var surface:=.0
    var throat:=false

@onready var actor:CharacterBody3D=$"../Hunter"
@onready var skin:MeshInstance3D=$"../Hunter/Crawler/Skeleton3D/Dermis"
var mesh:=WoundMesh.new()
var materials:Array[Material]=[]
var pieces:=PIECES.new()
var response:=preload("res://combat/reactions.gd").new()
var cornea:=preload("res://combat/ocular.gd").new()
var paint:=preload("res://combat/effects/stains.gd").new()
var lateral_ml:=.0
var damaged_m2:=.0
var cuts:Array[MeshInstance3D]=[]
var trails:Array[Bleed]=[]
var frames:Array=[]
var display:=false
var ready_for_hits:=false
var flow_tick:=-1
var pose_tick:=-1
@onready var rig:Node=get_node_or_null("../Weapons")
var blood_ml:=.0
var runoff_ml:=.0
var attached_ml:=.0
var flow_usec:=0
var detached:=0
var refresh_usec:=0
var hero_visible:=true
var atlas:Texture2D
var stream:SkinCompute
var detached_drops:=0
var rng:=RandomNumberGenerator.new()
var reach:LampReach
var binding:=PackedInt32Array()


func _ready() -> void:
    ready_for_hits=Anatomy.bind_surface(actor,skin,mesh)
    if not ready_for_hits:
        push_error("Could not bind the crawler to its surface")
        return
    display=DisplayServer.get_name()!="headless"
    rng.seed=63427
    actor.response=response
    pieces.name="Fragments"
    add_child(pieces)
    pieces.trails.setup(pieces,actor.blood,display)
    paint.setup(self,actor,skin.get_surface_override_material(0))
    cornea.setup(actor,skin,display)
    if not display:return
    process_priority=120
    if RenderingServer.get_rendering_device() and not OS.get_cmdline_user_args().has("--cpu-skin"):
        stream=SkinCompute.new()
        mesh.begin_stain_stream()
        stream.setup(mesh.map_size())
    if reach:
        for i in skin.skin.get_bind_count():
            binding.append(actor.skeleton.find_bone(skin.skin.get_bind_name(i)))
    var flesh:=ShaderMaterial.new()
    flesh.shader=RAW
    flesh.set_shader_parameter("tissue",preload("res://assets/creature/Follicles.jpg"))
    flesh.set_shader_parameter("fibres",preload("res://assets/creature/Plexus.jpg"))
    materials.assign([skin.get_surface_override_material(0),skin.get_surface_override_material(1),skin.get_surface_override_material(2),flesh])
    for i in mesh.cell_count():
        var node:=MeshInstance3D.new()
        node.name="TissueSection%d"%i
        node.skin=skin.skin
        node.skeleton=skin.skeleton
        # Godot already follows the skin's per-bone boxes. Only expand for
        # shader displacement, or all sections enter every nearby shadow map.
        node.extra_cull_margin=.032
        node.material_override=materials[mesh.material(i)]
        node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_ON
        node.visible=false
        skin.get_parent().add_child(node)
        cuts.append(node)
    _rebuild()


func _show_wounds() -> void:
    skin.hide()
    var shadow:=skin.get_parent().get_node_or_null("Shadow")
    if shadow:shadow.hide()
    hero_visible=false
    for node in cuts:node.visible=node.mesh!=null


# Workers only touch independent resources. Publish the entire batch on
# the main thread before the caster pass at process priority 130.
class Section:
    var id:int
    var data:Array
    var part:ArrayMesh

    func build() -> void:
        if data.is_empty():return
        part=ArrayMesh.new()
        var flags:=0
        if data[Mesh.ARRAY_CUSTOM0]!=null:
            flags=Mesh.ARRAY_CUSTOM_RGB_FLOAT<<Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT
        part.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,data,[],{},flags)


class SurfaceUpdate:
    var source:WoundMesh
    var entries:Array[Section]=[]
    var task:=-1

    func _init(mesh:WoundMesh,parallel:bool) -> void:
        source=mesh
        for id in source.changed():
            var section:=Section.new()
            section.id=id
            entries.append(section)
            if not parallel:
                section.data=source.geometry(id)
                section.build()
        if parallel and not entries.is_empty():
            task=WorkerThreadPool.add_group_task(_build,entries.size(),mini(3,entries.size()),true)

    func _build(slot:int) -> void:
        var section:=entries[slot]
        section.data=source.draw_geometry(section.id)
        section.build()

    func finish() -> void:
        if task>=0:
            WorkerThreadPool.wait_for_group_task_completion(task)
            task=-1


var pending:SurfaceUpdate


func _rebuild(parallel:=false) -> void:
    if pending:return
    var start:=Time.get_ticks_usec()
    pending=SurfaceUpdate.new(mesh,parallel)
    refresh_usec=Time.get_ticks_usec()-start
    if not parallel:_publish_surface()


func _publish_surface() -> void:
    if not pending:return
    var start:=Time.get_ticks_usec()
    pending.finish()
    for section in pending.entries:
        var i:=section.id
        if reach:reach.bind_section(i,section.data,binding)
        var node:=cuts[i]
        node.mesh=section.part
        node.visible=not hero_visible and section.part!=null
    pending=null
    refresh_usec+=Time.get_ticks_usec()-start


func _exit_tree() -> void:
    if stream:
        stream.stop()
        stream=null
    if pending:
        pending.finish()
        pending=null


func aim_test(zone:int,from:Vector3) -> Dictionary:
    return mesh.target(actor.pose.frames,zone,from)


func sweep_edge(segments:PackedVector3Array) -> Dictionary:
    return mesh.sweep_edge(actor.pose.frames,segments)


func trace(from:Vector3,direction:Vector3,reach:float) -> Dictionary:
    return mesh.probe(actor.pose.frames,from,direction,reach)


func _eject(frame:Transform3D,amount:float,speed:float,rear:bool,kind:int) -> void:
    var axis:=frame.basis.z
    var tip:=frame.origin+axis*.012
    var broad:float=1.38 if rear else .82
    var number:=6 if kind==Tool.BULLET else 4
    actor.blood.emit_jet(tip,tip,axis*speed*.79,amount*.34,speed*.34*broad,-1)
    for i in number:
        var a:=i*TAU/number+rng.randf_range(-.31,.31)
        var out:Vector3=frame.basis*Vector3(cos(a),sin(a),.0)
        var dir:Vector3=(axis+out*pow(rng.randf(),1.54)*broad).normalized()
        var v:=dir*speed*rng.randf_range(.62,1.22)
        var part:=amount*.66/number
        var source:=0 if i%2 or part>39. else -1
        actor.blood.emit_jet(tip,tip+dir*.034,v,part,speed*.078,source)
    blood_ml+=amount


func _fan(result:Dictionary,frame:Transform3D,amount:float) -> void:
    var axis:=frame.basis.z
    var across:=Vector3.UP.cross(axis)
    if across.length_squared()<.12:across=frame.basis.x
    across=across.normalized()
    var spread:=clampf(result.radius.x*.743,.038,.151)
    var heavy:=amount>159.
    var n:=5 if heavy else 3
    for side in [-1.,1.]:
        var away:Vector3=across*side
        var slope:=rng.randf_range(-.31,.91)
        for i in n:
            var h:=i/float(n-1)
            var force:=rng.randf_range(6.11,7.27)+1.93*h
            var dir:=away*force+axis*(1.71+2.39*h)+Vector3.UP*(.83+slope+h*1.548)
            var pos:=frame.origin+axis*.034+away*spread+Vector3.UP*((h-.5)*spread*1.22)
            var end:=pos+dir.normalized()*(.053+.066*h)
            var mist:bool=i==0 or i==n-1 or (i==2 and amount<290.)
            actor.blood.emit_jet(pos,end,dir,amount/(2.*n),.584 if mist else 1.64,-1 if mist else 0)
    blood_ml+=amount
    lateral_ml+=amount


func _bleed(id:int,at:Transform3D,rate:float,power:float,duration:float,hold:bool,linked:int,width:float,surface:float,throat:bool) -> void:
    if hold:mesh.plug(id,true)
    var trail:=Bleed.new()
    trail.anchor=id
    trail.prev=at.origin
    trail.jet=power
    trail.rate=rate
    trail.fade=duration
    trail.plugged=hold
    trail.plug_id=linked
    trail.width=width
    trail.surface=surface
    trail.throat=throat
    trail.pulse=rng.randf_range(0.,TAU)
    trail.stop=duration*rng.randf_range(2.94,3.8)
    trails.append(trail)


func refresh_surface(parallel:=false) -> void:
    if not display:return
    _rebuild(parallel)
    if not parallel and hero_visible:_show_wounds()


func damage(from:Vector3,direction:Vector3,reach:float,method:int,energy:=1.,edge:=Vector3.RIGHT,hold:=false,defer_surface:=false) -> Dictionary:
    if not ready_for_hits:return {}
    # A second impact before drawing may change the same vertices.
    if pending:
        _publish_surface()
        if hero_visible:_show_wounds()
    var incident:=direction.normalized()
    var live:=defer_surface and method==Tool.BULLET and not hold
    var result:=mesh.shoot(actor.pose.frames,from,incident,reach,energy,edge,_release.bind(method,energy,hold)) \
        if live else mesh.strike(actor.pose.frames,from,incident,reach,method,energy,edge)
    if result.is_empty():return {}
    if not defer_surface:refresh_surface()
    elif display and not result.through:_rebuild(true)
    if not live:_release(result,mesh.follow(actor.pose.frames),method,energy,hold)
    actor.behavior.lost_eyes|=int(result.get("eyes",0))
    response.strike(actor,result,incident,energy)
    actor.injuries.apply(actor,result,incident)
    pieces.publish()
    injured.emit(result)
    return result


func _release(result:Dictionary,anchors:Array,method:int,energy:float,hold:bool) -> void:
    pieces.prepare(result)
    frames=anchors
    result["energy"]=energy
    if not result.retired.is_empty():
        _retire(result.retired)
    paint.wound(result)
    if result.severed:
        pieces.release_parts(result,materials,frames,actor.velocity,cornea.last_image)
        for part:Dictionary in result.parts:
            if part.kind=="skin" and not part.crowns.is_empty():
                detached+=part.crowns.size()
                var freed:int=actor.saliva.disconnect_crown(actor.pose,part.center,part.surface[Mesh.ARRAY_VERTEX])
                result["loose_threads"]=result.get("loose_threads",0)+freed
    var entry:Transform3D=result.entry
    if not result.chunks.is_empty():
        pieces.release_skin(result,materials,frames)
    var rate:=131.
    var pulse:=1.63
    var duration:=2.46
    var amount:=91.6
    var power:=4.37
    var surface:=.59
    var throat:bool=result.zone==4
    var width:=clampf(result.radius.x,.026,.13)
    if result.tooth:
        pieces.release_tooth(result,skin.get_surface_override_material(0))
        result["loose_threads"]=actor.saliva.disconnect_crown(actor.pose,result.center,result.fragment[Mesh.ARRAY_VERTEX])
        detached+=1
        rate=46.5
        surface=.36
        pulse=.67
        duration=1.42
        amount=18.7
        power=2.62
    elif result.eye>=0:
        rate=715.
        surface=.78
        amount=123.
        power=4.96
        duration=3.92
        pieces.burst(result,11,true)
    elif method==Tool.THRUST:
        rate=432.
        surface=.79
        amount=14.1
        pulse=1.27
        power=1.79
    elif method==Tool.SLICE:
        rate=764.
        surface=.832
        amount=73.
        power=3.18
        pulse=.87
        pieces.burst(result,4,false)
    else:
        pieces.burst(result,7 if energy>1.63 else 4,false)
        rate*=sqrt(energy)*1.31
        if energy>1.63:
            surface=.741
            duration=3.63
            power=5.39
    if throat:
        # A long cut opens more of the neck. Repeated nearby cuts remain
        # independent outlets with a short, stronger pulse on reopening.
        var adjacent:=0
        for other in trails:
            if other.throat and other.prev.distance_squared_to(entry.origin)<.087:
                adjacent+=1
        var gain:=1.+.105*mini(2,adjacent)+.116*mini(1,result.joined)
        rate=([1220.,2060.,2310.][method] as float)*gain
        duration=1.793 if method!=Tool.BULLET else 1.516
        surface=.971 if method!=Tool.BULLET else .868
        width=maxf(.091,width)*sqrt(gain)
        pulse=.248
        if method!=Tool.BULLET:
            power=1.84
            amount=22. if method==Tool.THRUST else 67.
    for part:Dictionary in result.parts:
        # A newly exposed stump leaves a wider, slower-flowing outlet.
        # The older sockets on the transferred side stopped above.
        if part.kind=="skin":continue
        var vessel:float=clampf(part.section,.024,.219)
        width=maxf(width,minf(vessel*.86,.158))
        rate=maxf(rate,270.+vessel*6660.)
        surface=maxf(surface,.714)
        duration=maxf(duration,1.82+vessel*4.2)
    var removed:float=result.torn_area
    damaged_m2+=removed
    var ml:float=amount*energy
    if not result.tooth and not hold:
        var trauma:=minf(1.47,sqrt(removed/.071))
        if method==Tool.BULLET:
            # Fresh surface area is measured before the detached pieces are
            # tessellated. A reopened empty cavity cannot pay out a full jet.
            ml=amount*(.451+.573*sqrt(energy))+minf(617.,removed*5460.)
            _fan(result,entry,clampf(24.+removed*3324.,34.,456.))
            pulse*=.99+.29*trauma
            rate*=.85+1.23*trauma
            surface=clampf(surface+.086*trauma,.0,.913)
        elif method==Tool.SLICE:
            ml+=minf(221.,removed*2370.)
            _fan(result,entry,clampf(removed*2421.,21.,137.))
    result["burst_ml"]=ml
    _eject(entry,ml,power,false,method)
    _bleed(result.anchor,entry,rate,pulse,duration,hold,result.anchor,width,surface,throat)
    if result.through:
        var far:Transform3D=result.exit_pose
        _eject(far,amount*1.65,power*1.52,true,method)
        # exit_pose belongs to the original ballistic path. On a
        # transection the remaining outlet is on the surviving lip.
        _bleed(result.exit,frames[result.exit],rate*.637,pulse*1.23,duration*.87,hold,result.anchor,width*.791,surface,throat)
        if method==Tool.BULLET:pieces.burst(result,6,false,true)


func _retire(anchors:PackedInt32Array) -> void:
    for i in range(trails.size()-1,-1,-1):
        var trail:=trails[i]
        if anchors.has(trail.anchor):
            if trail.volume>.0:
                actor.blood.emit_jet(trail.prev,trail.prev,trail.speed,trail.volume,.048,-1)
                blood_ml+=trail.volume
            trails.remove_at(i)
        elif anchors.has(trail.plug_id):
            trail.plug_id=trail.anchor
            if trail.plugged:
                trail.plugged=false
                mesh.plug(trail.anchor,false)
    for i in range(pieces.trails.fibers.size()-1,-1,-1):
        if anchors.has(pieces.trails.fibers[i].anchor):
            pieces.trails.fibers.remove_at(i)


func withdraw(id:int) -> void:
    frames=mesh.follow(actor.pose.frames)
    for trail in trails:
        if trail.plug_id!=id or not trail.plugged:continue
        mesh.plug(trail.anchor,false)
        trail.plugged=false
        trail.clock=.0
        var current:Transform3D=frames[trail.anchor]
        trail.prev=current.origin
        _eject(current,37. if trail.throat else 43.,1.61 if trail.throat else 2.463,trail.anchor!=id,Tool.THRUST)
        if trail.anchor==id:
            response.withdraw()
            withdrew.emit(id,current.origin)


func _coat(dt:float) -> void:
    var drops:=mesh.bleed(actor.pose.frames,dt)
    cornea.step(mesh,dt)
    for k in range(0,drops.size(),2):
        var amount:=rng.randf_range(1.37,4.608)
        actor.blood.emit_jet(drops[k],drops[k],drops[k+1],amount,.036,FINE+171000+detached_drops*3)
        detached_drops+=1
        blood_ml+=amount
    var spill:=mesh.take_runoff()
    for i in range(0,spill.size(),3):
        var ml:=spill[i+2].x
        var strand:=FINE+450+int(spill[i+2].y)*11+int(spill[i+2].z)
        actor.blood.emit_jet(spill[i],spill[i],spill[i+1],ml,.065,strand)
        runoff_ml+=ml
        detached_drops+=1


func _process(_dt:float) -> void:
    if pending:
        _publish_surface()
        if hero_visible:_show_wounds()
    # Catch-up physics ticks all feed the same atlas. Only the latest
    # state can appear in this frame, including a final draining sheet.
    if not display or frames.is_empty():return
    var pixels:PackedByteArray
    if stream:
        if stream.state==SkinCompute.State.BUILDING:return
        if stream.state==SkinCompute.State.READY:
            var packet:=mesh.stain_writes()
            if packet.is_empty():return
            stream.execute(packet)
            if not atlas:_bind_atlas(stream.tex)
            return
        stream.stop()
        stream=null
        atlas=null
        pixels=mesh.stain_snapshot()
    else:
        pixels=mesh.take_stain()
    if pixels.is_empty():return
    var image:=Image.create_from_data(mesh.map_size(),mesh.map_size(),false,Image.FORMAT_R8,pixels)
    if atlas:
        RenderingServer.texture_2d_update(atlas.get_rid(),image,0)
    else:
        _bind_atlas(ImageTexture.create_from_image(image))


func _bind_atlas(texture:Texture2D) -> void:
    atlas=texture
    materials[0].set_shader_parameter("clot_map",atlas)
    materials[0].set_shader_parameter("injured",true)


func _physics_process(dt:float) -> void:
    if ready_for_hits:paint.collect(dt)
    advance_flow(dt)


func prepare_shot(dt:float) -> void:
    if ready_for_hits and rig and pose_tick!=Engine.get_physics_frames() and rig.preparing_shot(dt):
        pose_tick=Engine.get_physics_frames()
        mesh.prepare_pose(actor.pose.frames)


func advance_flow(dt:float) -> void:
    prepare_shot(dt)
    if frames.is_empty() or flow_tick==Engine.get_physics_frames():return
    flow_tick=Engine.get_physics_frames()
    frames=mesh.follow(actor.pose.frames)
    var start:=Time.get_ticks_usec()
    pieces.trails.step(dt,frames)
    blood_ml+=pieces.drain_parts(dt)
    for i in range(trails.size()-1,-1,-1):
        var trail:=trails[i]
        var xf:Transform3D=frames[trail.anchor]
        var v:Vector3=(xf.origin-trail.prev)/dt
        trail.speed=trail.speed.lerp(v.limit_length(4.5),1.-exp(-dt*20.))
        if not trail.plugged:trail.clock+=dt
        if trail.clock>trail.stop:
            trails.remove_at(i)
            continue
        var age:=trail.clock
        var heart:=.688+.747*pow(maxf(.0,sin(age*11.88+trail.pulse)),4.)
        var pressure:=exp(-age/trail.fade)*heart
        if age<.344:pressure+=.558*(1.-age/.344)
        if trail.plugged:pressure=.005
        var ml:=dt*trail.rate*pressure
        var attached:=ml*trail.surface
        if not trail.plugged and attached>.086 and mesh.feed(trail.anchor,attached,trail.width,trail.speed):
            attached_ml+=attached
            blood_ml+=attached
            ml-=attached
        var power:=minf(pressure,1.19)
        var flow:=trail.speed*.867+xf.basis.z*(.081+trail.jet*power)
        flow.y-=.287+.316*(1.-power)
        trail.volume+=ml
        if trail.volume>.82 or trail.clock+dt>trail.stop:
            actor.blood.emit_jet(trail.prev,xf.origin,flow,trail.volume,.092,FINE+110000+trail.anchor*3)
            blood_ml+=trail.volume
            trail.volume=.0
        trail.prev=xf.origin
    _coat(dt)
    flow_usec=Time.get_ticks_usec()-start
