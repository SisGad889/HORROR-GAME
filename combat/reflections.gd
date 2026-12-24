extends Node3D
## Static corridor reflections for metal and polished fittings on layer 2.
## Capture only the room. No player, hunter, or transient props get baked
## into the steel, even when the probe is refreshed on a later frame.
const BACKDROP:=1<<14
const REFLECTIVE:=2
const VIEW_MODELS:=1<<13
const SURFACES:=1|2|8|16|64|128|256
const PATCHES:=[
    Vector3(-1.,.32,.68),Vector3(1.,.32,.68),
    Vector3(-1.,-.53,-.76),Vector3(1.,-.53,-.76),
    Vector3(.0,1.,-.24),Vector3(.0,-1.,.14)]
const BEAM_SAMPLES:=[Vector2.ZERO,Vector2.LEFT,Vector2.RIGHT,Vector2.UP,Vector2.DOWN]


class Patch:
    var lamp:=OmniLight3D.new()
    var position:=Vector3.ZERO
    var radiance:=Vector3.ZERO
    var filtered:=Vector3.ZERO
    var normal:=Vector3.UP

    func _init(parent:Node) -> void:
        lamp.light_cull_mask=VIEW_MODELS
        lamp.light_bake_mode=Light3D.BAKE_DISABLED
        lamp.light_volumetric_fog_energy=.0
        lamp.light_indirect_energy=.0
        lamp.light_energy=.0
        lamp.omni_range=6.
        lamp.omni_attenuation=2.
        lamp.shadow_enabled=false
        lamp.hide()
        parent.add_child(lamp)

    func update(dt:float) -> void:
        var rate:=1.-exp(-dt*24.)
        filtered=filtered.lerp(radiance,rate)
        var energy:=maxf(filtered.x,maxf(filtered.y,filtered.z))
        if energy<.00012:
            lamp.light_energy=.0
            lamp.hide()
            return
        # Do not drag a light through the camera on a fast turn or a
        # sudden jump between a distant wall and a nearby occluder.
        if lamp.visible and lamp.global_position.distance_squared_to(position)<.8:
            lamp.global_position=lamp.global_position.lerp(position,rate)
        else:
            lamp.global_position=position
            lamp.reset_physics_interpolation()
        lamp.light_color=Color(filtered.x/energy,filtered.y/energy,filtered.z/energy).linear_to_srgb()
        lamp.light_energy=energy
        lamp.show()


@onready var hand:Node3D=$"../Player/Eyes/Grip"
@onready var camera:Camera3D=$"../Player/Eyes"
@onready var lamps:Node3D=$"../Corridor/Luminaires"
var coated:Array[ShaderMaterial]=[]
var rays:=PhysicsRayQueryParameters3D.new()
var patches:Array[Patch]=[]
var probes:Array[ReflectionProbe]=[]
var sample_time:=.0


func _ready() -> void:
    if DisplayServer.get_name()=="headless":return
    register(hand.shade)
    process_physics_priority=8
    get_parent().ready.connect(_view_layers)
    rays.collision_mask=SURFACES
    # Each open wire guard has a solid box collider for debris. Exclude
    # these boxes from light transport so the filament can reach the wall.
    var guards:Array[RID]=[]
    for guard:StaticBody3D in $"../Corridor/Collision".find_children("Cage*","StaticBody3D",false,false):
        guards.append(guard.get_rid())
    rays.exclude=guards
    for i in PATCHES.size()+BEAM_SAMPLES.size():
        patches.append(Patch.new(self))
    _include(get_node("../Corridor"))
    var captures:Array=$"../Corridor".get_meta("captures",[])
    if not captures.is_empty():
        for capture:AABB in captures:_capture(capture.get_center(),capture.size)
        return
    _capture(Vector3(.0,1.41,-8.13),Vector3(3.84,2.93,13.8))
    _capture(Vector3(.0,1.41,1.28),Vector3(4.,2.93,10.4))
    _capture(Vector3(.87,1.41,7.23),Vector3(6.7,2.93,5.83))
    _capture(Vector3(5.33,1.41,7.5),Vector3(7.86,2.93,3.98))
    _capture(Vector3(9.84,1.41,7.52),Vector3(6.21,2.93,2.03))
    _capture(Vector3(15.81,1.41,7.5),Vector3(10.31,2.93,3.82))


func _view_layers() -> void:
    # Weapons attach their meshes after Reflections is ready. Puddles
    # share layer two for the probes, but must never receive local bounce.
    for mesh:GeometryInstance3D in camera.find_children("*","GeometryInstance3D",true,false):
        if mesh.layers&REFLECTIVE:mesh.layers|=VIEW_MODELS


func _include(node:Node) -> void:
    if node is GeometryInstance3D:node.layers |= BACKDROP
    if node is Light3D:node.light_cull_mask |= BACKDROP
    for child in node.get_children():_include(child)


func _capture(center:Vector3,extent:Vector3) -> void:
    var probe:=ReflectionProbe.new()
    probe.position=center
    probe.size=extent
    probe.cull_mask=BACKDROP
    probe.reflection_mask=REFLECTIVE
    probe.enable_shadows=true
    probe.intensity=2.36
    probes.append(probe)
    probe.box_projection=true
    probe.blend_distance=.61
    probe.interior=true
    probe.ambient_mode=ReflectionProbe.AMBIENT_ENVIRONMENT
    add_child(probe)


func flare(position_:Vector3,power:float) -> void:
    var p:=camera.to_local(position_)
    for surface in coated:
        surface.set_shader_parameter("flash_at",Vector4(p.x,p.y,p.z,power))


func register(material:ShaderMaterial) -> void:
    if material and not coated.has(material):coated.append(material)



func _hit(from:Vector3,to:Vector3) -> Dictionary:
    rays.from=from
    rays.to=to
    return get_world_3d().direct_space_state.intersect_ray(rays)


static func _irradiance(pos:Vector3,normal:Vector3,lamp:Light3D,reach:float,exponent:float) -> Vector3:
    var offset:=lamp.global_position-pos
    var d:=offset.length()
    var cosine:=maxf(.0,normal.dot(offset)/maxf(d,.001))
    var fall:=maxf(.0,1.-pow(d/reach,4.))
    var color:=lamp.light_color.srgb_to_linear()
    return Vector3(color.r,color.g,color.b)*(lamp.light_energy*fall*fall*cosine/pow(maxf(.64,d),exponent))


func _sample(slot:int,origin:Vector3,ray:Vector3,eye:Vector3) -> void:
    var patch:=patches[slot]
    patch.radiance=Vector3.ZERO
    var hit:=_hit(origin,origin+ray)
    if hit.is_empty():return
    var normal:Vector3=hit.normal
    var point:Vector3=hit.position+normal*.037
    var distance:=eye.distance_to(point)
    if distance<.099 or distance>4.8:return
    var facing:=normal.dot(point.direction_to(eye))
    if facing<=.0:return
    var flux:=Vector3.ZERO
    var weight:=.0
    if slot<PATCHES.size():
        for bulb:OmniLight3D in lamps.get_children():
            if not bulb.is_visible_in_tree() or bulb.light_energy<=.0:continue
            var incoming:=_irradiance(point,normal,bulb,bulb.omni_range,bulb.omni_attenuation)
            if incoming.length_squared()<.00001:continue
            if _hit(point,bulb.global_position).is_empty():flux+=incoming
        # The spot mostly lights surfaces facing away from the backs of
        # the hands. Test the path from each footprint to the side walls.
        for i in BEAM_SAMPLES.size():
            var foot:=patches[PATCHES.size()+i]
            if foot.radiance==Vector3.ZERO:continue
            var delta:=foot.position-point
            var d2:=delta.length_squared()
            if d2<.16:continue
            var incidence:=normal.dot(delta)*-foot.normal.dot(delta)
            if incidence<=.0 or normal.dot(delta)<=.0:continue
            var transfer:=incidence/(d2*maxf(1.,d2))
            if transfer>.004 and _hit(point,foot.position).is_empty():
                flux+=foot.radiance*transfer
        weight=.143
    else:
        var beam:SpotLight3D=hand.beam
        if not _hit(eye,point).is_empty():return
        flux=_irradiance(point,normal,beam,beam.spot_range,beam.spot_attenuation)
        # Sample the projected spot in polar coordinates. The outer rays
        # represent the dimmer penumbra of the flashlight reflector.
        weight=(1.-cos(deg_to_rad(beam.spot_angle)))*(.19 if slot==PATCHES.size() else .147)
    # A sampled patch covers a fixed solid angle. Its effective reflecting
    # area grows with distance, up to the dimensions of the corridor wall.
    patch.position=point
    patch.normal=normal
    var spread:=smoothstep(1.7,3.2,distance)
    patch.lamp.light_specular=lerpf(.145,.36,spread)
    patch.lamp.light_size=clampf(distance*lerpf(.112,.182,spread),.036,.58)
    var area=minf(13.,distance*distance)
    var reflectance:=Vector3(.65,.94,.97) if slot<PATCHES.size() else Vector3(.83,.94,.91)
    patch.radiance=flux*reflectance*(weight*area*facing)


func _measure() -> void:
    var eye:=camera.to_global(Vector3(.0,-.071,-.182))
    var selected:=false
    for lamp:OmniLight3D in lamps.get_children():
        if lamp.is_visible_in_tree() and lamp.light_energy>.0:
            selected=true
            break
    for probe in probes:probe.visible=selected
    var beam:SpotLight3D=hand.beam
    var angle:=tan(deg_to_rad(beam.spot_angle))*.69
    for i in BEAM_SAMPLES.size():
        var slot:=PATCHES.size()+i
        patches[slot].radiance=Vector3.ZERO
        if not beam.is_visible_in_tree() or beam.light_energy<=.0:continue
        var sample:Vector2=BEAM_SAMPLES[i]*angle
        var dir:Vector3=beam.global_basis*Vector3(sample.x,sample.y,-1.).normalized()
        _sample(slot,beam.global_position,dir*beam.spot_range,eye)
    for i in PATCHES.size():
        if selected or beam.is_visible_in_tree():
            _sample(i,eye,camera.global_basis*PATCHES[i].normalized()*4.8,eye)
        else:patches[i].radiance=Vector3.ZERO


func _physics_process(dt:float) -> void:
    if patches.is_empty():return
    sample_time-=dt
    if sample_time<=.0:
        sample_time=.05
        _measure()
    for patch in patches:patch.update(dt)
