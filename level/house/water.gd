extends "res://scene/water.gd"
## Shallow collector. The load-bearing slab stays at zero. Noise belongs
## to the source of a displacement, not to the subsequent ring of waves.
signal splash_noise(at:Vector3,radius:float)

const Plan=preload("res://level/house/plan.gd")
const Vessel=preload("res://level/house/floaters.gd")
const Spray=preload("res://scene/impact_spray.gd")
const Flood=preload("res://level/house/flood.gd")
const SURFACE:=.105
const FLOODED:=["sill","bend","basin","nest","elbow","drop"]

var wet_zones:Array[Rect2]=[]
var floaters:Array[Vessel]=[]
var _extent:Rect2
var _floor_set:Dictionary[int,bool]={}
var _wake:=Vector3.INF
var _channels:Dictionary[Vector2i,Array]={}
var _patches:Dictionary[Vector2i,int]={}
var _shore:Array[Dictionary]=[]
var _surface:Flood
var _screed:=PackedVector4Array()
var _bed_ready:=false


class RaisedSpray extends Spray:
    # Keep the original particle distribution, lifetime and Jolt sweeps.
    # Move only new particles. The bounded arrays may discard old ones.
    func eject(at:Vector3,drift:Vector3,lift:float,count:int,crown:=false,radius:=.0) -> void:
        super.eject(at,drift,lift,count,crown,radius)
        if not water.wet(at):return
        var rise:=Vector3.UP*SURFACE
        if crown:sheets[-1].frame.origin+=rise
        for i in range(maxi(0,drops.size()-count),drops.size()):
            drops[i].previous+=rise
            drops[i].point+=rise

    func advance(dt:float) -> void:
        super.advance(dt)
        for i in range(drops.size()-1,-1,-1):
            var d:=drops[i]
            if d.point.y>SURFACE or d.previous.y<=SURFACE:continue
            var t:=(d.previous.y-SURFACE)/(d.previous.y-d.point.y)
            var p:=d.previous.lerp(d.point,t)
            if not water.wet(p):continue
            if d.size>.00335 and water.ripple_at(p,.22+.025*d.velocity.length()):returns+=1
            drops.remove_at(i)


func _init() -> void:
    var plan:=Plan.new()
    for tile in plan.tiles:
        var first:=FLOODED.has(tile.a)
        var last:=FLOODED.has(tile.b)
        if not first and not last:continue
        var r:Rect2=tile.rect
        if first!=last:
            # Keep both ends of the low bypass dry. Water stops at door
            # sills and extends a little way into open approach passages.
            var inward:Vector3=tile.axis if first else -tile.axis
            var origin:Vector3=tile.s if first else tile.e
            var dry:bool=tile.a=="board" or tile.b=="board" or Plan.DOORS.has(tile.id)
            var length:=.0 if dry else minf(1.12,tile.length)
            _shore.append({"p":origin+inward*length,"out":inward,"width":tile.width})
            if dry:continue
            var middle:=origin+inward*(.5*length)
            var span:Vector3=inward.abs()*length+tile.right.abs()*tile.width
            var size:=Vector2(span.x,span.z)
            r=Rect2(Vector2(middle.x,middle.z)-size*.5,size)
        _extent=r if wet_zones.is_empty() else _extent.merge(r)
        wet_zones.append(r)
    ejecta=RaisedSpray.new()


func _ready() -> void:
    var display:=DisplayServer.get_name()!="headless"
    active=true
    set_process(display)
    process_physics_priority=6
    _channel()
    for part in $"../Corridor/Collision".get_children():
        if part is StaticBody3D and part.name.begins_with("Floor"):
            floors[part.get_rid()]=true
            var shape:=part.get_node("Shape") as CollisionShape3D
            var box:=shape.shape as BoxShape3D
            if not box or shape.global_basis.y.y<.99999:continue
            var size:=box.size
            var low:=shape.global_position-size*.5
            if absf(low.y+size.y)<.018:
                slabs.append(Rect2(low.x,low.z,size.x,size.z).grow(.0002))
    _index_grates($"../Corridor".get_meta(&"channels",[]))
    if has_node("../Debris"):$"../Debris".noise.connect(_on_debris)
    ejecta.setup(self,display)
    dust.setup(self,display)
    _vessel(&"WashTub",Vector3(3.91,.0,5.63),Vector3(.687,.191,.434),3.7,.023,-1.14,false)
    _vessel(&"Mug",Vector3(4.79,.0,6.18),Vector3(.112,.109,.112),.286,.033,.41,true)
    if get_parent().is_node_ready():_bind_pool()
    else:get_parent().ready.connect(_bind_pool,CONNECT_ONE_SHOT)


func _bind_pool() -> void:
    hunter.contacts.placed.connect(_placed)
    hunter.assault.hammer.slammed.connect(_slammed)
    hunter.assault.landed.connect(_landed)
    if is_processing():
        _bind_channel()
        if has_node("../Reflections"):ground.layers|=2
        _screed.resize(CAPACITY)
        _surface=Flood.new()
        add_child(_surface)
        _surface.build(wet_zones,_shore,SURFACE,ground.layers)
    var slab:=ground.material_override as ShaderMaterial
    if slab:
        # water_level is the concrete erosion threshold, in texture units.
        # SURFACE is the world-space height of the flooded area in metres.
        var mask:=slab.get_shader_parameter("erosion") as Texture2D
        var level:Variant=slab.get_shader_parameter("water_level")
        var elbow:Variant=slab.get_shader_parameter("elbow_z")
        if level is float:water_level=level
        if elbow is float:turn=elbow
        if mask:
            var image:=mask.get_image()
            if image and not image.is_empty():
                bed.setup(image,slabs)
                _bed_ready=true
    for part in hunter.blood.collision_shapes:
        if not floors.has(part.get_rid()):continue
        for index:int in hunter.blood.collision_shapes[part]:
            _floor_set[index]=true
            floor_ids.append(index)
    for object in floaters:hunter.blood.track(object.shell,object.skin)


func _vessel(label:StringName,at:Vector3,size:Vector3,kg:float,draft:float,yaw:float,cup:bool) -> void:
    var vessel:=Vessel.new()
    vessel.setup(self,label,at,size,kg,draft,yaw,cup)
    add_child(vessel)
    floaters.append(vessel)


func wet(at:Vector3) -> bool:
    var p:=Vector2(at.x,at.z)
    if not _extent.has_point(p):return false
    for zone in wet_zones:
        if zone.has_point(p):return true
    return false


func _index_grates(channels:Array) -> void:
    # This building has multiple independent drains. No coordinates of the
    # old L-shaped demo channel enter the metal-hit or splash decisions.
    for c:Dictionary in channels:
        var a:Vector3=c.p
        var b:Vector3=a+c.dir*c.len
        var box:=Rect2(Vector2(a.x,a.z),Vector2(b.x-a.x,b.z-a.z)).abs().grow(c.half+.1)
        var lo:=Vector2i((box.position*.25).floor())
        var hi:=Vector2i((box.end*.25).floor())
        for i in range(lo.x,hi.x+1):
            for j in range(lo.y,hi.y+1):
                var cell:=Vector2i(i,j)
                if not _channels.has(cell):_channels[cell]=[]
                _channels[cell].append(c)


func grate_at(at:Vector3,margin:=.0) -> bool:
    if absf(at.y)>.06 or wet(at):return false
    var cell:=Vector2i(floori(at.x*.25),floori(at.z*.25))
    if not _channels.has(cell):return false
    for c:Dictionary in _channels[cell]:
        var offset:Vector3=at-c.p
        var u:=offset.dot(c.dir)
        if u< -margin or u>c.len+margin:continue
        if absf(offset.x*c.dir.z-offset.z*c.dir.x)<=c.half+margin:return true
    return false


func depth_at(at:Vector3) -> float:
    if not active or at.y<-.018 or at.y>SURFACE+.018:return -.5
    if wet(at):return SURFACE
    if at.y>.018 or grate_at(at):return -.5
    return bed.depth(Vector2(at.x,at.z),water_level,turn,drain_end) if _bed_ready else .0


func spray(events:PackedVector3Array) -> void:
    # As in ScreedBed.wet_hits, take only the strongest real contact per
    # 1/6 m patch. The new drain layout and the raised pool share one pass.
    if not active:return
    _patches.clear()
    for i in range(0,events.size()-1,2):
        var hit:=events[i+1]
        var at:=events[i]
        if not _floor_set.has(int(hit.z)) or not at.is_finite():continue
        var key:=Vector2i(floori(at.x*6.),floori(at.z*6.))
        if _patches.has(key):
            var previous:=events[_patches[key]+1]
            if previous.x*previous.y>=hit.x*hit.y:continue
        if depth_at(at)>=.012:_patches[key]=i
    for key in _patches:
        var i:=_patches[key]
        var hit:=events[i+1]
        if _packet(events[i],.25+.41*smoothstep(.5,11.,hit.x*hit.y)):splashes+=1


func _swell(object:Vessel,source:CharacterBody3D,reach:float,dt:float) -> void:
    var position_:Vector3=source.global_position
    var offset:=(object.global_position-position_).slide(Vector3.UP)
    var span:=reach+object.radius
    if offset.length_squared()>span*span or position_.y>SURFACE or not wet(position_):return
    var direction:=offset.normalized()
    var closing:float=(source.velocity-object.linear_velocity).dot(direction)
    if closing<.09 or not wet(position_+offset*.5):return
    # A short bow wave precedes contact. Jolt resolves the actual push,
    # including the moving hand volumes and the rotating edge of the tub.
    var pulse:=1.-smoothstep(span*.61,span,offset.length())
    object.apply_central_impulse(direction*(minf(3.,closing)*pulse*dt*object.mass*2.7))


func _drift(object:Vessel,dt:float) -> void:
    var at:=object.global_position
    var speed:=object.hit_speed
    var bump:=object.player_bump
    object.hit_speed=.0
    object.player_bump=.0
    object.quiet=maxf(.0,object.quiet-dt)
    if not wet(at) or at.y>SURFACE+object.radius:return
    _swell(object,player,.64,dt)
    if not hunter.dead and not hunter.passive:_swell(object,hunter,1.34,dt)
    at.y=SURFACE
    var drift:=object.linear_velocity.slide(Vector3.UP)
    var spacing:=.067+.23*object.radius
    var travelled:=(object.last_wave-at).slide(Vector3.UP).length_squared()
    var impact:=maxf(speed,bump)
    if travelled>spacing*spacing or (impact>.3 and object.quiet<=.0):
        object.last_wave=at
        _packet(at,.226+object.radius+.42*smoothstep(.17,2.4,drift.length()+impact))
    if impact<.24 or object.quiet>.0:return
    if bump<=.0 and object.linear_velocity.length_squared()<.004:return
    object.quiet=.31
    var energy:=smoothstep(.2,2.74,impact)
    ejecta.eject(at,drift.limit_length(2.)*.19,.39+.54*energy,roundi(5.+10.*energy))
    audio.spatial_cue("slosh",at,-17.8+6.9*energy,1.19-object.radius,&"Water")
    if bump>.18:splash_noise.emit(at,3.8+6.7*energy+object.radius*4.2)


func _physics_process(dt:float) -> void:
    var stepped:bool=step_index!=player.feet.count
    super._physics_process(dt)
    if stepped and wet(player.feet.contact) and depth_at(player.feet.contact)>.0:
        var pace:=player.velocity.slide(Vector3.UP).length()
        var radius:float=(2.6+10.3*smoothstep(.51,4.14,pace))*(1.-.53*player.crouch)
        splash_noise.emit(player.feet.contact,radius)
    var at:=hunter.global_position
    if hunter.dead or hunter.passive or at.y>SURFACE or not wet(at):
        _wake=Vector3.INF
    elif _wake.distance_squared_to(at)>.1296:
        _wake=at
        var speed:float=hunter.motor.velocity.slide(Vector3.UP).length()
        if speed>.17:_packet(at,.72+.68*smoothstep(.17,3.8,speed))
    for object in floaters:_drift(object,dt)
    if _surface:
        var p:=player.global_position
        _surface.flow(0,p,player.velocity,wet(p) and p.y<=SURFACE,dt)
        _surface.flow(1,at,hunter.motor.velocity,_wake.is_finite(),dt)


func _process(_dt:float) -> void:
    var lag:=(1.-Engine.get_physics_interpolation_fraction())/Engine.physics_ticks_per_second
    ejecta.draw(lag)
    dust.draw(lag)
    if not _surface:return
    _surface.draw_wakes(lag,floaters)
    if waves.is_empty() and previous_count==0 and _surface.count==0:return
    # The same single physics queue feeds either the floor material or
    # the collector. Keep the two 20-entry upload buffers allocated.
    var shallow:=0
    var deep:=0
    for w in waves:
        w.z=maxf(.0,w.z-lag)
        if wet(Vector3(w.x,.0,w.y)):
            _surface.rings[deep]=w
            deep+=1
        else:
            _screed[shallow]=w
            shallow+=1
    _surface.draw_rings(deep)
    var slab:=ground.material_override as ShaderMaterial
    if shallow!=previous_count:
        previous_count=shallow
        slab.set_shader_parameter("wave_count",shallow)
    if shallow>0:slab.set_shader_parameter("waves",_screed)
