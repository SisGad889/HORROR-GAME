extends "res://level/machines.gd"
## Pressure on the common return holds the grille shut. Dropping the
## pressure opens one exit, wherever the creature happens to be.
const Plan=preload("res://level/house/plan.gd")
const Leaf=preload("res://level/house/leaf.gd")
const TURN_TIME:=2.42
const DROP_TIME:=2.84
const SHUTTER_TIME:=1.86
signal sound_event(kind:StringName,at:Vector3,strength:float)
signal shortcut(key:String)
@onready var plan:Plan=get_parent().plan
var leaves:Dictionary={}
var shutters:Dictionary={}
var strike_times:Dictionary={}
var valve:=Node3D.new()
var torque:=.0
var venting:=1.
var pressure_grille:AnimatableBody3D
var turns_held:=false
var _effort:=.0
var _passed:=.0
var _clock:=.0
var _rig:RefCounted


func _ready() -> void:
    process_physics_priority=7
    for key:String in Plan.DOORS:
        var e:Dictionary=plan.links[key]
        var d:Array=Plan.DOORS[key]
        var door:=Leaf.new()
        door.name=key
        add_child(door)
        door.setup(key,e.threshold,e.axis,d[0],d[1],d[2],d[3],d[4])
        door.noise.connect(_door_noise.bind(door))
        door.changed.connect(_change.bind(door))
        leaves[key]=door
    for key:String in Plan.BARS:
        var e:Dictionary=plan.links[key]
        var b:=Basis(e.right,UP,-e.axis)
        var grille:=_grille(e.threshold,b,e.width)
        shutters[key]={"body":grille,"at":e.threshold,"e":e,"progress":.0,"raising":false}
    pressure_grille=_grille(Plan.VENT+Vector3.BACK*.37,Basis.IDENTITY,1.78)
    valve.name="Return"
    valve.position=Plan.TAP
    add_child(valve)
    _appearance()


func _appearance() -> void:
    _rig=preload("res://level/house/fixtures.gd").new()
    _rig.setup(self)


func _grille(at:Vector3,b:Basis,width:float) -> AnimatableBody3D:
    var body:=AnimatableBody3D.new()
    body.name="Shutter"
    body.transform=Transform3D(b,at+UP*(Plan.ROOF*.5))
    body.collision_layer=1
    body.collision_mask=0
    body.sync_to_physics=false
    var shell:=CollisionShape3D.new()
    var shape:=BoxShape3D.new()
    shape.size=Vector3(width,Plan.ROOF,.095)
    shell.shape=shape
    body.add_child(shell)
    var panel:=MeshInstance3D.new()
    var mesh:=BoxMesh.new()
    mesh.size=shape.size
    panel.name="Shield"
    panel.mesh=mesh
    body.add_child(panel)
    add_child(body,true)
    return body


func _noise(kind:StringName,at:Vector3,radius:float) -> void:
    sound_event.emit(kind,at,radius)


func _door_noise(at:Vector3,radius:float,kind:StringName,leaf:Leaf) -> void:
    _noise(kind,at,radius)
    if _rig:_rig.impact(leaf,at,kind)


func _change(leaf:Leaf) -> void:
    var key:=String(leaf.id)
    if not leaf.bolted and plan.locks.has(key):
        plan.lock(key,false)
        shortcut.emit(key)
    if _rig:_rig.latch(leaf)


func raise_shutter(key:String,from:Vector3) -> bool:
    var item:Dictionary=shutters[key]
    if item.raising or (from-item.at).dot(item.e.axis)<.0:return false
    item.raising=true
    _noise(&"gate",item.at+UP*1.1,19.)
    return true


func sound(key:String,bell:bool) -> bool:
    if strike_times.get(key,-10.)>_clock:return false
    strike_times[key]=_clock+(1.45 if bell else .93)
    var pair:Array=(plan.bells if bell else plan.clangs)[key]
    _noise(&"ring" if bell else &"strike",pair[1],22. if bell else 27.)
    if _rig:_rig.move(key,bell)
    return true


func _raise(body:AnimatableBody3D,t:float) -> void:
    body.position.y=Plan.ROOF*(.5+smoothstep(.0,1.,t))
    if _rig:_rig.raised(body,t)
    if t>=1.:
        body.collision_layer=0
        body.hide()


func _turn(dt:float) -> void:
    if online:
        var t:=(_clock-_passed)/DROP_TIME
        venting=1.-smoothstep(.0,.91,t)
        if not ready_for_exit:
            _raise(pressure_grille,t)
            if t>=1.:
                ready_for_exit=true
                _noise(&"latch",Plan.VENT+UP*1.87,9.)
        return
    var old:=torque
    _effort=move_toward(_effort,1. if turns_held else .0,dt*(6.3 if turns_held else 14.))
    torque=minf(1.,torque+dt*_effort/TURN_TIME)
    if torque==old:return
    var turns:=torque*2.7
    valve.rotation.x=TAU*turns+.053*sin(turns*TAU*4.)
    if old==.0 or floori(old*5.)!=floori(torque*5.):
        _noise(&"valve",Plan.TAP,12.)
    if torque>=1.:
        online=true
        _passed=_clock
        _noise(&"pipe",Plan.TAP,36.)
        _noise(&"steam",Plan.VENT+UP*1.2,17.)
        powered.emit()


func _physics_process(dt:float) -> void:
    if done:return
    _clock+=dt
    for key:String in shutters:
        var item:Dictionary=shutters[key]
        if not item.raising or item.progress>=1.:continue
        item.progress=minf(1.,item.progress+dt/SHUTTER_TIME)
        _raise(item.body,item.progress)
        if item.progress>=1.:
            plan.lock(key,false)
            plan.route_for(actor.route)
            _noise(&"latch",item.at+UP*2.53,11.)
            shortcut.emit(key)
    _turn(dt)
    if _rig:_rig.update(dt,venting)
    if ready_for_exit and pawn.enabled and pawn.global_position.distance_squared_to(Plan.END)<.872:
        done=true
        departing=true
        departed.emit()

