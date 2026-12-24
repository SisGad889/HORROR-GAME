extends Node3D
## The threshold stays in world space. Only the panel rotates about its jamb.
signal noise(at:Vector3,radius:float,kind:StringName)
signal changed()
signal motion(velocity:Vector3,spin:Vector3)

const SWING:=PI*.5
const DEPTH:=.05
const HINGE_INSET:=DEPTH*.5+.007
const EDGE_GAP:=.007
const FLOOR_GAP:=.012
const WALL:=1
const SOLIDS:=1|2|4|8|16|32|64|128|256|512

var id:StringName
var bolted:=false
var broken:=false
var moving:=false
var obstructed:=false
var _paused_by_hand:=false
var center:Vector3
var through:Vector3
var width:float
var height:float
var hinge_side:int
var body:AnimatableBody3D
var skin:MeshInstance3D

var _hinge:Vector3
var _rest:Basis
var _span:float
var _shape:=BoxShape3D.new()
var _collider:CollisionShape3D
var _query:=PhysicsShapeQueryParameters3D.new()
var _angle:=.0
var _target:=.0
var _speed:=.0
var _slow:=false
var _damage:=.0


func setup(id_:StringName,center_:Vector3,through_:Vector3,width_:float,height_:float,
        reverse_latch:bool,hinge_side_:int,ajar:float) -> void:
    assert(not body and width_>HINGE_INSET+EDGE_GAP and height_>2.*FLOOR_GAP)
    top_level=true
    transform=Transform3D.IDENTITY
    process_physics_priority=8
    set_physics_process(false)
    id=id_
    center=center_
    through=through_.slide(Vector3.UP).normalized()
    assert(not through.is_zero_approx())
    width=width_
    height=height_
    bolted=reverse_latch
    _angle=.0 if bolted else clampf(ajar,.0,1.)*SWING
    hinge_side=1 if hinge_side_>=0 else -1
    _span=width-HINGE_INSET-EDGE_GAP
    _rest=Basis(through.cross(Vector3.UP),Vector3.UP,-through)
    _hinge=center+_rest.x*(hinge_side*(width*.5-HINGE_INSET))+Vector3.UP*(height*.5)
    _shape.size=Vector3(_span,height-2.*FLOOR_GAP,DEPTH)
    _shape.margin=.001
    _collider=CollisionShape3D.new()
    _collider.shape=_shape
    body=AnimatableBody3D.new()
    body.name="Panel"
    body.sync_to_physics=false
    body.collision_layer=WALL
    body.collision_mask=0
    body.transform=_pose(_angle)
    body.add_child(_collider)
    var box:=BoxMesh.new()
    box.size=_shape.size
    skin=MeshInstance3D.new()
    skin.name="Skin"
    skin.mesh=box
    body.add_child(skin)
    add_child(body)
    _query.shape=_shape
    _query.collision_mask=SOLIDS
    _query.exclude=[body.get_rid()]


func _pose(a:float) -> Transform3D:
    var axes:=_rest.rotated(Vector3.UP,-hinge_side*a)
    return Transform3D(axes,_hinge-axes.x*(hinge_side*_span*.5))


func aim_point() -> Vector3:
    return body.transform*Vector3(-hinge_side*(_span*.5-.089),minf(1.02,height*.55)-height*.5,.0)


func aperture() -> float:
    return 1. if broken else _angle/SWING


func can_operate(from_world:Vector3) -> bool:
    return not broken and (not bolted or (from_world-center).dot(through)>.0)


func opens_next() -> bool:
    # Let the player ease the door shut from a narrow peek. Obstruction
    # is different: give the same command after stepping out of the way.
    if moving or _paused_by_hand:return _target==.0
    if obstructed:return _target==SWING
    return _angle<SWING*.5


func command(from_world:Vector3,slow:bool) -> bool:
    if not can_operate(from_world):
        if bolted:noise.emit(aim_point(),1.7 if slow else 4.2,&"latch")
        return false
    var releasing:=bolted
    bolted=false
    var open_next:=opens_next()
    _paused_by_hand=false
    obstructed=false
    _target=SWING if open_next else .0
    _slow=slow
    moving=true
    set_physics_process(true)
    noise.emit(aim_point(),1.6 if slow else 6.4,&"latch" if releasing else &"door")
    changed.emit()
    return true


func _apply(a:float,dt:float) -> void:
    var start:=body.position
    body.transform=_pose(a)
    motion.emit((body.position-start)/dt,Vector3.UP*(-hinge_side*_speed))


func _stop() -> void:
    moving=false
    _speed=.0
    motion.emit(Vector3.ZERO,Vector3.ZERO)
    set_physics_process(false)
    changed.emit()


func stop_slow() -> void:
    if moving and _slow:
        _paused_by_hand=_angle>.001 and _angle<SWING-.001
        _stop()


func impact(at:Vector3,force:float) -> bool:
    if broken or not at.is_finite() or not is_finite(force) or force<=.0:return false
    var local:=body.transform.inverse()*at
    var half:=_shape.size*.5
    if local.distance_squared_to(local.clamp(-half,half))>.01:return false
    _damage+=minf(force,2.)
    if _damage<3.:
        noise.emit(at,13.+minf(force,2.)*4.,&"thud")
        changed.emit()
        return false
    broken=true
    bolted=false
    body.collision_layer=0
    _collider.set_deferred(&"disabled",true)
    skin.hide()
    _stop()
    noise.emit(at,26.,&"break")
    return true


func _blocked(space:PhysicsDirectSpaceState3D,a:float,direction:float) -> bool:
    _query.transform=_pose(a)
    var pairs:=space.collide_shape(_query,16)
    # A hand can already touch the trailing face. Test the velocity at
    # each point against the separation vector so it can move away.
    for i in range(0,pairs.size(),2):
        var tangent:=Vector3.UP.cross(pairs[i]-_hinge)*(-hinge_side*direction)
        if tangent.dot(pairs[i+1]-pairs[i])<-.0000001:return true
    return false


func _physics_process(dt:float) -> void:
    if not moving:return
    var speed_limit:=minf(2.68,3.8/_span)*(.283 if _slow else 1.)
    var acceleration:=speed_limit/.14
    var remaining:=_target-_angle
    var desired:=signf(remaining)*minf(speed_limit,sqrt(2.*acceleration*absf(remaining)))
    _speed=move_toward(_speed,desired,dt*acceleration)
    var next:=clampf(_angle+_speed*dt,.0,SWING)
    var travel:=next-_angle
    var direction:=signf(travel)
    # Each arc sample overlaps the previous panel by at least two thirds
    # of its thickness, even at the tip of a wide door.
    var samples:=maxi(1,ceili(absf(travel)*(_span+DEPTH)/(.33*DEPTH)))
    var space:=get_world_3d().direct_space_state
    var start:=_angle
    for i in samples:
        var candidate:=start+travel*((i+1.)/samples)
        if _blocked(space,candidate,direction):
            var high:=candidate
            for j in 6:
                var middle:=(_angle+high)*.5
                if _blocked(space,middle,direction):high=middle
                else:_angle=middle
            _apply(_angle,dt)
            obstructed=true
            noise.emit(aim_point(),2.3 if _slow else 7.,&"thud")
            _stop()
            return
        _angle=candidate
    _angle=next
    _apply(_angle,dt)
    if _angle==_target:
        if _target==.0:noise.emit(aim_point(),1.8 if _slow else 8.5,&"latch")
        _stop()
