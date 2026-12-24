extends Node3D
## Short-lived gas volumes and lit, depth-softened suspended particles.
## All positions below are world space, including after camera recoil.
const FLASH=preload("res://combat/effects/flash.gdshader")
const HAZE=preload("res://combat/effects/haze.gdshader")
const FINE=preload("res://combat/effects/haze_fine.gdshader")
const CINDER=preload("res://combat/effects/cinder.gdshader")
const GAS=preload("res://combat/effects/Gas.png")
const ATLAS=preload("res://combat/effects/Aerosol.png")
const MAX_PUFFS:=176
const MAX_SPARKS:=183

class Puff:
    var origin:Vector3
    var radius:float
    var density:float
    var velocity:Vector3
    var rise:float
    var age:=.0
    var life:float
    var drag:float
    var spin:float
    var twist:float
    var shade:Color
    var salt:float

class Cinder:
    var origin:Vector3
    var velocity:Vector3
    var age:=.0
    var life:float
    var width:float

var plume:=preload("res://combat/effects/plume.gd").new()
var embers:Array[Cinder]=[]
var puffs:Array[Puff]=[]
var dice:=RandomNumberGenerator.new()
var flashes:Array[MeshInstance3D]=[]
var lamp:=OmniLight3D.new()
@onready var mirrors:Node=get_node_or_null("../../Reflections")
var suspended:=MultiMesh.new()
var glowing:=MultiMesh.new()
var display:=false
var age:=900.
var _ignition_frame:=-1
var duration:=.0
var peak:=.0
var heavy:=false
var detonations:=0
var clouds:=0
var burning:=0
var max_clouds:=0
var smoke:=ShaderMaterial.new()

func _ready() -> void:
    process_physics_priority=6
    top_level=true
    physics_interpolation_mode=Node.PHYSICS_INTERPOLATION_MODE_OFF
    dice.seed=55371491
    display=DisplayServer.get_name()!="headless"
    plume.setup(self,display)
    if not display:
        add_child(lamp)
        lamp.hide()
        return
    var box:=BoxMesh.new()
    for i in 3:
        var mat:=ShaderMaterial.new()
        mat.shader=FLASH
        mat.set_shader_parameter("field",GAS)
        var jet:=MeshInstance3D.new()
        jet.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
        jet.mesh=box
        jet.material_override=mat
        jet.layers=2
        add_child(jet)
        jet.hide()
        flashes.append(jet)
    lamp.light_color=Color("ffab65")
    lamp.light_cull_mask=1
    lamp.light_bake_mode=Light3D.BAKE_DISABLED
    lamp.omni_attenuation=1.42
    lamp.light_size=.098
    lamp.light_specular=.718
    lamp.shadow_enabled=true
    lamp.shadow_normal_bias=.514
    lamp.shadow_bias=.046
    lamp.light_energy=.0
    lamp.hide()
    add_child(lamp)
    var panel:=QuadMesh.new()
    _rate()
    get_viewport().size_changed.connect(_rate)
    var config:=get_node_or_null("/root/Options")
    if config:config.changed.connect(_rate)
    panel.material=smoke
    var grain:=SphereMesh.new()
    grain.radius=1.
    grain.height=2.
    grain.radial_segments=6
    grain.rings=2
    var fire:=ShaderMaterial.new()
    fire.shader=CINDER
    grain.material=fire
    _batch(suspended,panel,MAX_PUFFS,true)
    _batch(glowing,grain,MAX_SPARKS,false)


func _rate(_key:StringName=&"") -> void:
    var view:=get_viewport()
    # Do not compound a lower input resolution with coarse fragment shading.
    var fine:=view.scaling_3d_scale<.99 or get_window().size.y<960 or OS.get_cmdline_user_args().has("--fine-smoke")
    var shader:=FINE if fine else HAZE
    if smoke.shader==shader:return
    smoke.shader=shader
    smoke.set_shader_parameter("atlas",ATLAS)
    smoke.set_shader_parameter("gas",GAS)


func _batch(group:MultiMesh,shape:Mesh,limit:int,custom:bool) -> void:
    group.transform_format=MultiMesh.TRANSFORM_3D
    group.use_custom_data=custom
    group.use_colors=true
    group.mesh=shape
    group.instance_count=limit
    group.visible_instance_count=0
    var layer:=MultiMeshInstance3D.new()
    layer.multimesh=group
    layer.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    layer.extra_cull_margin=1.6
    add_child(layer)


func veil(at:Vector3,v:Vector3,radius:float,density:float,life:float,shade:Color,rise:=.0,drag:=4.52,delay:=.0) -> void:
    if puffs.size()>=MAX_PUFFS:puffs.pop_front()
    var puff:=Puff.new()
    puff.origin=at
    puff.velocity=v
    puff.radius=radius
    puff.density=density
    puff.shade=shade
    puff.life=life
    puff.rise=rise
    puff.drag=drag
    puff.twist=dice.randf_range(-PI,PI)
    puff.spin=dice.randf_range(-1.1,1.1)
    puff.salt=dice.randf()
    puff.age=-delay
    puffs.append(puff)
    clouds+=1
    max_clouds=maxi(max_clouds,puffs.size())


func sparks(at:Vector3,dir:Vector3,count:int,force:float,spread:float,life:float) -> void:
    for i in count:
        if embers.size()>=MAX_SPARKS:embers.pop_front()
        var c:=Cinder.new()
        c.origin=at
        var dv:=Vector3(dice.randfn(),dice.randfn(),dice.randfn()).normalized()
        c.velocity=(dir+dv*spread).normalized()*force*dice.randf_range(.27,1.13)
        c.width=dice.randf_range(.0004,.00142)
        c.life=life*dice.randf_range(.34,1.)
        embers.append(c)
        burning+=1


func _jet(id:int,at:Vector3,forward:Vector3,up:Vector3,width:float,length:float) -> void:
    var jet:=flashes[id]
    var rot:=Basis.looking_at(forward,up).rotated(forward,dice.randf_range(-.71,.71))
    jet.global_transform=Transform3D(rot.scaled_local(Vector3(width,width,length)),at+forward*length*.48)
    var mat:ShaderMaterial=jet.material_override
    mat.set_shader_parameter("phase",dice.randf()*TAU)
    mat.set_shader_parameter("spark",dice.randf())
    mat.set_shader_parameter("pressure",.853 if id else (1.424 if heavy else 1.))
    mat.set_shader_parameter("time",.031)
    jet.show()


func fire(muzzle:Transform3D,revolver:bool) -> void:
    detonations+=1
    plume.ignite(muzzle,revolver)
    age=.0
    _ignition_frame=Engine.get_frames_drawn()
    heavy=revolver
    var p:=muzzle.origin
    var v:=-muzzle.basis.z.normalized()
    var w:=muzzle.basis.x.normalized()
    var y:=muzzle.basis.y.normalized()
    var gap:=p-v*.137
    duration=.053 if heavy else .036
    peak=(5.18 if heavy else 3.23)*dice.randf_range(.928,1.063)
    if display:
        var scale:=dice.randf_range(.89,1.122)
        _jet(0,p,v,y,(.282 if heavy else .193)*scale,(.397 if heavy else .26)*scale)
        for i in 2:
            if heavy:_jet(i+1,gap,w*(1.-i*2.),y,.091,.114)
            else:flashes[i+1].hide()
        lamp.global_position=p+v*.063+y*.036
        lamp.omni_range=7.1 if heavy else 5.32
        lamp.light_energy=peak
        lamp.show()
    sparks(p+v*.044,v,12 if heavy else 6,5.67,1.37,.144)
    var shade:=Color(.566,.591,.619,.682)
    var number:=18 if heavy else 12
    for i in number:
        var a:=i*2.399
        var off:=cos(a)*w+sin(a)*y
        var speed:=v*dice.randf_range(.416,4.37)+off*dice.randf_range(.247,.897)
        var delay:=.013*i if i>4 else .0
        var gain:=1.042 if heavy else .829
        veil(p+v*.076+off*.021,speed,dice.randf_range(.349,.688)*gain,dice.randf_range(.269,.597)*gain,dice.randf_range(1.09,2.38)*gain,shade,.156,3.98,delay)
    if heavy:
        for i in [-1,1]:
            veil(gap+w*.018*i,w*1.12*i+v*.216,.421,.489,1.383,shade,.187)
            veil(gap+w*.052*i,w*1.27*i+v*.598,.593,.367,1.846,shade,.22,3.67,.048)
            sparks(gap+w*.018*i,w*i,5,2.38,.9,.09)
    else:
        veil(p-v*.104+w*.02,w*.302+v*.213,.19,.427,.671,shade,.173)


func dust(p:Vector3,n:Vector3,speed:float,radius:float,amount:int,shade:=Color(.338,.283,.219,.0)) -> void:
    for i in amount:
        var turbulence:=Vector3(dice.randfn(),dice.randfn(),dice.randfn())
        var drift:Vector3=(turbulence.slide(n)*.534+n*dice.randf_range(.34,1.34))*speed
        var depth:=radius*dice.randf_range(.024,.121)
        var delay:=.0 if i<4 else dice.randf()*.067
        veil(p+n*depth,drift,radius*dice.randf_range(.61,1.38),dice.randf_range(.39,.97),dice.randf_range(.671,2.073),shade,-.049,6.09,delay)


func _haze(dt:float) -> void:
    var active:=0
    for i in range(puffs.size()-1,-1,-1):
        var puff:=puffs[i]
        puff.age+=dt
        if puff.age<.0:continue
        if puff.age>=puff.life:
            puffs.remove_at(i)
            continue
        puff.velocity*=exp(-dt*puff.drag)
        var up:=puff.rise*(1.-exp(-4.3*puff.age))
        puff.origin+=(puff.velocity+Vector3.UP*up)*dt
        if not display:continue
        var t:=puff.age/puff.life
        var diameter:=puff.radius*(.273+1.21*sqrt(t))
        suspended.set_instance_transform(active,Transform3D(Basis.IDENTITY.scaled(Vector3.ONE*diameter),puff.origin))
        suspended.set_instance_custom_data(active,Color(t,puff.density,puff.twist+t*puff.spin,puff.salt))
        suspended.set_instance_color(active,puff.shade)
        active+=1
    if display:suspended.visible_instance_count=active


func _embers(dt:float) -> void:
    for i in range(embers.size()-1,-1,-1):
        var c:=embers[i]
        c.age+=dt
        if c.age>c.life or c.origin.y<.0:
            embers.remove_at(i)
            continue
        c.velocity*=exp(-dt*5.46)
        c.velocity.y-=dt*7.37
        c.origin+=c.velocity*dt
    if not display:return
    for i in embers.size():
        var c:=embers[i]
        var direction:=c.velocity.normalized()
        var y:=direction.cross(Vector3.UP if absf(direction.y)<.934 else Vector3.RIGHT).normalized()
        var x:=y.cross(direction)
        var energy:=1.-c.age/c.life
        var r:=c.width*(.57+.43*energy)
        var tip:=c.velocity*.0061
        var face:=Basis(x*r,y*r,tip)
        glowing.set_instance_transform(i,Transform3D(face,c.origin-tip))
        glowing.set_instance_color(i,Color(1.,.208+.389*energy,.027+.11*energy,energy))
    glowing.visible_instance_count=embers.size()


static func flash_age(elapsed:float,ignition_frame:int,drawn:int) -> float:
    # Several physics ticks can precede one draw. Keep the first flash at
    # peak until that draw, then catch up. Do not replay a long-hidden flash.
    return .0 if drawn==ignition_frame and elapsed<.125 else elapsed


func _physics_process(dt:float) -> void:
    var visible_age:=flash_age(age,_ignition_frame,Engine.get_frames_drawn())
    if display and visible_age<duration:
        var t:=visible_age/duration
        lamp.light_energy=peak*(1.-smoothstep(.03,1.,t))*exp(-t*1.832)
        if mirrors:mirrors.flare(lamp.global_position,lamp.light_energy)
        for i in flashes.size():
            if not flashes[i].visible:continue
            var mat:ShaderMaterial=flashes[i].material_override
            mat.set_shader_parameter("time",t+.014)
            if t>.53 and i:flashes[i].hide()
    elif display and lamp.visible:
        lamp.hide()
        if mirrors:mirrors.flare(lamp.global_position,.0)
        for jet in flashes:jet.hide()
    age+=dt
    plume.advance(dt)
    _haze(dt)
    _embers(dt)

