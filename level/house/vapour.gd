extends Node3D
## Two leaks on one return circuit and a separate, much smaller kettle.
## Steam parcels move in the GPU. Only a change of pressure updates uniforms.
const Plan=preload("res://level/house/plan.gd")
const Rattles=preload("res://level/house/rattles.gd")
const JET=preload("res://level/house/steam.gdshader")
const MIST=preload("res://level/house/condensate.gdshader")
const CURL=preload("res://combat/effects/Vorticity.res")
const EXIT:=Plan.LEAK
const GAUGE:=Plan.STEAM
const KETTLE:=Vector3(30.218,1.106,-6.542)

@onready var machines:Node=$"../Machines"
var _spew:Array[Node3D]=[]
var _circuit:Array[ShaderMaterial]=[]
var _supply:=Vector2.ONE
var _pipes:Rattles
var _random:=RandomNumberGenerator.new()


func _ready() -> void:
    process_physics_priority=8
    set_process(false)
    if DisplayServer.get_name()!="headless":
        top_level=true
        global_transform=Transform3D.IDENTITY
        _random.seed=1772653
        _jet("Pressure",EXIT,Vector3(-1.572,.043,.0),.228,.328,1.77,.783,29)
        _jet("Gauge",GAUGE,Vector3(-1.04,.231,.0),.472,.254,1.37,.634,23)
        _jet("Kettle",KETTLE,Vector3(-.037,.264,.0),.157,.054,.895,.267,16,true)
        _cloud("PressureMist",EXIT,Vector3(-1.526,.072,.0),.265,Vector3(1.73,1.54,.718),.819)
        _cloud("GaugeMist",GAUGE,Vector3(-.928,.212,.0),.48,Vector3(1.253,1.586,.74),.617)
        _pressure(Vector2.ONE*machines.venting)
    if get_parent().is_node_ready():_bind()
    else:get_parent().ready.connect(_bind,CONNECT_ONE_SHOT)


func _bind() -> void:
    var support:=get_node_or_null("../Corridor/Rattles")
    if support:
        _pipes=Rattles.new()
        _pipes.bind_spans(self,support)


func _jet(label:String,mouth:Vector3,travel:Vector3,rise:float,width:float,
        frequency:float,opacity:float,count:int,kettle:=false) -> void:
    var mat:=ShaderMaterial.new()
    mat.shader=JET
    mat.set_shader_parameter("field",CURL)
    mat.set_shader_parameter("travel",travel)
    mat.set_shader_parameter("lift",rise)
    mat.set_shader_parameter("width",width)
    mat.set_shader_parameter("frequency",frequency)
    mat.set_shader_parameter("opacity",opacity)
    mat.set_shader_parameter("parcels",float(count))
    mat.set_shader_parameter("kettle",kettle)
    var face:=QuadMesh.new()
    face.size=Vector2.ONE*2.
    var batch:=MultiMesh.new()
    batch.transform_format=MultiMesh.TRANSFORM_3D
    batch.use_custom_data=true
    batch.mesh=face
    batch.instance_count=count
    for i in count:
        var phase:=(i+_random.randf_range(-.12,.12))/count
        batch.set_instance_transform(i,Transform3D.IDENTITY)
        batch.set_instance_custom_data(i,Color(phase,_random.randf(),_random.randf(),_random.randf()))
    var display:=MultiMeshInstance3D.new()
    display.name=label
    display.position=mouth
    display.multimesh=batch
    display.material_override=mat
    display.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    display.physics_interpolation_mode=Node.PHYSICS_INTERPOLATION_MODE_OFF
    var end:=travel+Vector3.UP*(rise*1.41+.14)
    display.custom_aabb=AABB(Vector3.ZERO,Vector3.ZERO).expand(end).grow(width*1.83)
    add_child(display)
    if kettle:return
    _circuit.append(mat)
    _spew.append(display)


func _cloud(label:String,mouth:Vector3,travel:Vector3,rise:float,size:Vector3,strength:float) -> void:
    var mat:=ShaderMaterial.new()
    mat.shader=MIST
    mat.set_shader_parameter("field",CURL)
    mat.set_shader_parameter("source",mouth)
    mat.set_shader_parameter("travel",travel)
    mat.set_shader_parameter("lift",rise)
    mat.set_shader_parameter("concentration",strength)
    var fog:=FogVolume.new()
    fog.name=label
    fog.shape=RenderingServer.FOG_VOLUME_SHAPE_BOX
    fog.size=size
    fog.position=mouth+travel*.5+Vector3.UP*(rise*.5+.153)
    fog.material=mat
    add_child(fog)
    _circuit.append(mat)
    _spew.append(fog)


func _pressure(next:Vector2) -> void:
    _supply=next
    for mat in _circuit:mat.set_shader_parameter("supply",next)
    for steam in _spew:
        if steam.visible!=(next.y>.0):steam.visible=next.y>.0


func _physics_process(dt:float) -> void:
    if _pipes and _pipes.active:_pipes.advance(dt)
    if _circuit.is_empty():return
    var incoming:float=machines.venting
    if incoming==_supply.x and incoming==_supply.y:return
    var cool:=lerpf(_supply.y,incoming,1.-exp(-dt*3.23))
    if absf(cool-incoming)<.001:cool=incoming
    _pressure(Vector2(incoming,cool))
