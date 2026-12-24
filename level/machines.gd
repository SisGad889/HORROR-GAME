extends Node3D
## Steel doors ride in the thickness of the partitions. The collision
## shape on each leaf moves with it. A switch is live only after contact.
signal motor(kind:StringName,at:Vector3)
signal service_opened
signal powered
signal arrived
signal departed

const Map=preload("res://level/layout.gd")
const Hardware=preload("res://level/hardware.gd")
const UP:=Vector3.UP
const SIDE:=Vector3.BACK
const FRONT:=Vector3.LEFT
const RED:=Color(1.,.092,.036)
const GREEN:=Color(.119,1.,.476)
const AMBER:=Color(1.,.523,.124)
const FRAME:=Basis(SIDE,UP,FRONT)
const WALL:=128
const DOOR:=512
const READER:=Vector3(-2.063,1.39,1.11)
const CARRIER:=Vector3(25.574,1.37,7.53)
const BOARD:=Vector3(21.996,1.371,-1.77)
const LIFT_PANEL:=Vector3(21.996,1.391,6.186)
const SCREEN:=Vector3(21.96,2.373,7.5)
const BASE:=Map.ACCESS_HEIGHT-.058

class Pair:
    var parts:Array[AnimatableBody3D]=[]
    var origin:=Vector3.ZERO
    var travel:=.0
    var width:=.0

    func set_travel(t:float) -> void:
        if is_equal_approx(t,travel) and parts[0].position.y>1.:return
        travel=t
        for i in 2:
            var delta:=(i*2-1)*width*(.25+.491*t)
            parts[i].position=origin+UP*(BASE*.5)+SIDE*delta
            parts[i].collision_layer=0 if t>.998 else WALL|DOOR


@onready var actor:CharacterBody3D=$"../Hunter"
@onready var pawn:CharacterBody3D=$"../Player"
var gate:=Pair.new()
var lift:=Pair.new()
var access:=false
var online:=false
var ready_for_exit:=false
var departing:=false
var done:=false
var arm_time:=.0
var car_time:=.0
var travel_time:=.0
var _tool:=Hardware.new()
var _indicators:Dictionary={}
var _lever:Node3D
var _fuse:Node3D
var _flash:=.0
var _cue:=false
var _start:=false


func _panel(origin:Vector3,label:String,is_lift:bool,gap:float) -> Pair:
    var pair:=Pair.new()
    pair.width=gap-.038
    pair.origin=origin
    for side:int in [-1,1]:
        var body:=AnimatableBody3D.new()
        body.name=label+("A" if side<0 else "B")
        body.set_meta(&"steel",true)
        body.sync_to_physics=false
        body.basis=FRAME
        body.collision_layer=WALL|DOOR
        body.collision_mask=0
        add_child(body)
        pair.parts.append(body)
        var shell:=CollisionShape3D.new()
        var box:=BoxShape3D.new()
        box.size=Vector3(pair.width*.5,BASE,.158 if is_lift else .114)
        shell.shape=box
        body.add_child(shell)
        _tool.panel(pair.width*.5,BASE,side,is_lift)
        _tool.emit(body,"Ribs")
    pair.set_travel(.0)
    return pair


func _lamp(id:String,at:Vector3,width:float,color:Color,offset:=.22,sign_:=1.) -> void:
    var lamp:=OmniLight3D.new()
    lamp.name=id
    lamp.position=at+FRONT*(offset*sign_)
    lamp.omni_range=1.36
    lamp.omni_attenuation=1.73
    lamp.light_size=.04
    lamp.light_volumetric_fog_energy=.48
    lamp.light_indirect_energy=.0
    lamp.light_bake_mode=Light3D.BAKE_DISABLED
    lamp.light_cull_mask=3
    lamp.shadow_enabled=false
    add_child(lamp)
    var mark:=MeshInstance3D.new()
    var box:=BoxMesh.new()
    box.size=Vector3(.019,.032,width)
    mark.mesh=box
    mark.position=at-lamp.position
    var mat:=StandardMaterial3D.new()
    mat.emission_enabled=true
    mark.material_override=mat
    mark.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    lamp.add_child(mark)
    _indicators[id]=[lamp,mat]
    _indicator(id,color,1.)


func _indicator(id:String,color:Color,strength:float) -> void:
    var pair:Array=_indicators[id]
    var bulb:OmniLight3D=pair[0]
    var face:StandardMaterial3D=pair[1]
    bulb.light_color=color
    bulb.light_energy=strength*.072
    face.emission=color
    face.albedo_color=color.darkened(.32)
    face.emission_energy_multiplier=strength*2.35


func _reader(id:String,pos:Vector3,initial:Color) -> void:
    _tool.reader()
    _tool.emit(self,id,pos,FRAME)
    _lamp(id,pos+UP*.071+FRONT*.129,.112,initial,.072)


func _ready() -> void:
    pawn.collision_mask|=WALL
    actor.collision_mask|=DOOR
    actor.behavior.sight.collision_mask|=WALL
    gate=_panel(Map.GATE,"Access",false,Map.GATE_WIDTH)
    lift=_panel(Map.LIFT,"Car",true,Map.LIFT_WIDTH)
    _reader("AccessKey",READER,RED)
    _reader("Landing",LIFT_PANEL,RED)
    _reader("Starter",CARRIER,AMBER)
    _lamp("CarLamp",SCREEN+FRONT*.103,.37,RED)
    _tool.junction()
    _tool.emit(self,"Breaker",BOARD,FRAME)
    _tool.handle()
    _lever=_tool.emit(self,"Handle",BOARD+FRAME*Vector3(.21,-.196,.244),FRAME)
    _lever.basis=FRAME*Basis(Vector3.RIGHT,.673)
    _tool.rod("ivory",Vector3(.0,-.055,.0),Vector3(.0,.055,.0),.021)
    _fuse=_tool.emit(self,"Insert",BOARD+FRAME*Vector3(-.186,.155,.311),FRAME)
    _fuse.hide()
    _lamp("Power",BOARD+FRAME*Vector3(.21,.024,.314),.113,RED)
    # A bar behind the window starts dim to draw the eye toward the slot.
    _lamp("Supply",BOARD+FRAME*Vector3(-.186,.277,.283),.067,AMBER,.124)
    _lamp("East",Map.GATE+UP*2.316-FRONT*.207,.242,RED,.17,-1.)
    _lamp("West",Map.GATE+UP*2.316+FRONT*.207,.242,RED)
    var lintel:=Node3D.new()
    lintel.name="DropGate"
    lintel.position=Map.CRAWL
    lintel.basis=FRAME
    add_child(lintel)
    for k in 9:
        _tool.box("lead",Vector3(0.,1.363+k*.139,.0),Vector3(1.301,.136,.241))
    for k in 14:
        _tool.box("amber" if k%2 else "pad",Vector3((k-6.5)*.09,1.405,.0),Vector3(.09,.083,.256))
    _tool.emit(lintel,"Shutter")
    # Radius is too small to affect the main chase while the hatch is open.
    var size:=Vector3(Map.CRAWL_WIDTH-.02,Map.CRAWL_HEIGHT-.018,.121)
    var plate:=StaticBody3D.new()
    plate.name="Lock"
    plate.set_meta(&"steel",true)
    plate.position=UP*size.y*.5
    plate.collision_layer=WALL|DOOR
    plate.collision_mask=0
    lintel.add_child(plate)
    var slot:=CollisionShape3D.new()
    var collider:=BoxShape3D.new()
    collider.size=size
    slot.shape=collider
    plate.add_child(slot)
    for j in 10:
        _tool.box("lead",Vector3(.0,.129*(j-4.5),.0),Vector3(size.x,.128,.139))
    _tool.emit(plate,"Roll")


func open_gate() -> void:
    if access:return
    access=true
    _indicator("AccessKey",GREEN,1.)
    _indicator("West",AMBER,1.)
    _indicator("East",AMBER,1.)
    motor.emit(&"read",READER)


func insert() -> void:
    if online or _start:return
    _start=true
    _fuse.show()
    _indicator("Supply",GREEN,.74)
    motor.emit(&"lever",BOARD)


func leave() -> void:
    if not ready_for_exit or departing or pawn.position.x<23.2:return
    departing=true
    pawn.test_input=Vector2.ZERO
    pawn.enabled=false
    _indicator("Starter",GREEN,1.)
    motor.emit(&"lift",Map.LIFT+UP*1.83)


func _entry(dt:float) -> void:
    if not access or gate.travel>=1.:return
    arm_time+=dt
    if arm_time>.216 and not _cue:
        _cue=true
        motor.emit(&"lift",Map.GATE+UP*1.64)
        service_opened.emit()
    var t:=smoothstep(.243,1.804,arm_time)
    gate.set_travel(t)
    var hatch:StaticBody3D=$DropGate/Lock
    hatch.position.y=(Map.CRAWL_HEIGHT-.018)*.5+t*Map.CRAWL_HEIGHT
    if t>=1.:
        hatch.collision_layer=0
        hatch.hide()
        _indicator("West",GREEN,.72)
        _indicator("East",GREEN,.72)
        motor.emit(&"latch",Map.GATE+UP*1.)


func _engine(dt:float) -> void:
    if not _start or ready_for_exit:return
    var prev:=car_time
    car_time+=dt
    var reach:=smoothstep(.118,.597,car_time)
    _lever.basis=FRAME*Basis(Vector3.RIGHT,.673-1.534*reach-.09*sin(car_time*37.)*reach*(1.-smoothstep(.617,.893,car_time)))
    if not online and reach==1.:
        online=true
        _indicator("Power",GREEN,1.)
        _indicator("Landing",AMBER,.81)
        _indicator("CarLamp",AMBER,.8)
        motor.emit(&"start",BOARD)
        powered.emit()
    if car_time>2.12 and prev<=2.12:motor.emit(&"lift",Map.LIFT+UP*1.21)
    var t:=smoothstep(2.114,3.988,car_time)
    lift.set_travel(t)
    if t==1.:
        ready_for_exit=true
        _indicator("Landing",GREEN,.78)
        _indicator("CarLamp",GREEN,.884)
        _indicator("Starter",GREEN,.716)
        motor.emit(&"latch",Map.LIFT+UP*.69)
        arrived.emit()


func _ride(dt:float) -> void:
    if not departing or done:return
    var old:=travel_time
    travel_time+=dt
    var closing:=smoothstep(.0,1.318,travel_time)
    lift.set_travel(1.-closing)
    if old<1.319 and travel_time>=1.319:
        motor.emit(&"latch",Map.LIFT+UP*1.08)
        actor.stop=true
    if travel_time>=1.319:
        var u:=smoothstep(1.32,1.56,travel_time)
        pawn.camera.position.y=1.444+.021*sin(travel_time*25.)*exp(-2.98*(travel_time-1.32))*u*pawn.tremor_scale
    if travel_time>2.79:
        done=true
        departed.emit()


func _physics_process(dt:float) -> void:
    _flash+=dt
    if not access:_indicator("West",RED,.67+.393*pow(maxf(.0,sin(_flash*3.23)),4.))
    if not online:_indicator("Power",RED,.864+.16*sin(_flash*6.46))
    _entry(dt)
    _engine(dt)
    _ride(dt)

