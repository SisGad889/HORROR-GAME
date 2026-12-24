extends Node
## Opt-in wire view. Every point is read from the live physics state.
const Arm=preload("res://creature/limb.gd")
const Query=preload("res://creature/solid_queries.gd")
const UP:=Vector3.UP
const RIGHT:=Vector3.RIGHT
const FRONT:=Vector3.BACK
const GRIP:=Color(.107,1.,.424)
const REACH:=Color(1.,.53,.042)
const LOST:=Color(1.,.083,.116)
const AXIS:=Color(.196,.773,1.)
const MASS:=Color(1.,.08,.746)
const TORQUE:=Color(1.,.902,.29)
const HULL:=Color(.74,.37,1.)
const FLESH:=Color(.207,.439,.522)
@export var supports := false
@export var volumes := false
@export var show_fingers := true
@export_range(.01,.5,.005) var force_scale := .162
var lines:=ImmediateMesh.new()
var paint:=StandardMaterial3D.new()
var mesh:=MeshInstance3D.new()
var lost_points: Array[Vector3]=[]
var lifetimes:=PackedFloat32Array()
var circle:=PackedVector2Array()
@onready var actor:=get_parent()


func _ready() -> void:
    mesh.mesh=lines
    mesh.name="PhysicsOverlay"
    add_child(mesh)
    mesh.top_level=true
    mesh.global_transform=Transform3D.IDENTITY
    mesh.physics_interpolation_mode=Node.PHYSICS_INTERPOLATION_MODE_OFF
    mesh.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    mesh.visible=false
    paint.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
    paint.no_depth_test=true
    paint.vertex_color_use_as_albedo=true
    paint.disable_fog=true
    paint.render_priority=97
    for j in 17: circle.append(Vector2.from_angle(TAU*j/16.))
    actor.get_node("Contacts").lost.connect(_lost)


func _unhandled_key_input(event: InputEvent) -> void:
    if event is InputEventKey and event.pressed and not event.echo:
        if event.physical_keycode==KEY_F3: supports=not supports
        if event.physical_keycode==KEY_F4: volumes=not volumes


func _lost(_index: int, point: Vector3) -> void:
    if supports:
        lost_points.append(point)
        lifetimes.append(.65)


func _line(a: Vector3,b: Vector3,c: Color) -> void:
    lines.surface_set_color(c)
    lines.surface_add_vertex(a)
    lines.surface_add_vertex(b)


func _cross(p: Vector3,r: float,c: Color) -> void:
    _line(p-UP*r,p+UP*r,c)
    _line(p-RIGHT*r,p+RIGHT*r,c)
    _line(p-FRONT*r,p+FRONT*r,c)


func _ring(p: Vector3,u: Vector3,v: Vector3,c: Color,first:=0,last:=16) -> void:
    var start:=p+circle[first].x*u+circle[first].y*v
    for i in range(first+1,last+1):
        var end:=p+circle[i].x*u+circle[i].y*v
        _line(start,end,c)
        start=end


func _wire(shape: Shape3D, at: Transform3D, c: Color) -> void:
    var p:=at.origin
    if shape is SphereShape3D:
        var r: float=shape.radius
        _ring(p,UP*r,FRONT*r,c)
        _ring(p,RIGHT*r,UP*r,c)
        _ring(p,FRONT*r,RIGHT*r,c)
    elif shape is CapsuleShape3D:
        var r: float=shape.radius
        var b:=at.basis
        var half: Vector3=b.y*(shape.height*.5-r)
        _ring(p-half,b.x*r,b.z*r,c)
        _ring(p+half,b.x*r,b.z*r,c)
        for side: Vector3 in [b.x,b.z]:
            _ring(p-half,side*r,b.y*r,c,8,16)
            _ring(p+half,side*r,b.y*r,c,0,8)
            _line(p-half+side*r,p+half+side*r,c)
            _line(p-half-side*r,p+half-side*r,c)


func _arrow(p: Vector3,d: Vector3,c: Color) -> void:
    if d.length_squared()<.00001: return
    var u:=d.normalized()
    var v:=u.cross(UP if absf(u.y)<.9 else FRONT).normalized()
    var w:=minf(.046,d.length()*.33)
    _line(p,p+d,c)
    _line(p+d,p+d-u*w+v*w*.51,c)
    _line(p+d,p+d-u*w-v*w*.51,c)


func _loads() -> void:
    for arm: Arm in actor.contacts.arms:
        var held:=arm.planted()
        var c:=GRIP if held else (REACH if arm.hold else LOST)
        if arm.phase==Arm.Phase.SNATCH:
            c=MASS
            _arrow(arm.wrist,(actor.assault.gaze-arm.wrist).normalized()*.51,c)
        if arm.phase==Arm.Phase.AIR:c=AXIS
        for i in arm.points.size()-1:
            _line(arm.points[i],arm.points[i+1],AXIS)
            _cross(arm.points[i],.031,AXIS)
        _cross(arm.wrist,.044,c)
        if arm.hold:
            var h:=arm.hold
            var frame:=Query.along(h.normal)
            var size:=.061+arm.load*.22
            _ring(h.point,frame.x*size,frame.z*size,c)
            _line(arm.wrist,h.point,c)
            _arrow(h.point,h.normal*.184,c)
            _arrow(h.point,(arm.force*(force_scale*.001)).limit_length(.7),TORQUE)
        if show_fingers:
            for digit in arm.fingers:
                var valid:=held and digit.locked and digit.surface
                var color:=GRIP if valid else c
                if held and (not valid or digit.goal.distance_to(digit.tip)>.024):
                    color=LOST
                for j in digit.last.size()-1:
                    _line(digit.last[j],digit.last[j+1],color)
                _cross(digit.tip,.017,color)
                if valid and color==LOST: _line(digit.tip,digit.goal,REACH)
    for p in lost_points:
        _cross(p,.13,LOST)
    var center: Vector3=actor.motor.center
    var pressure: Vector3=actor.motor.balance
    _cross(center,.172,MASS)
    _ring(center,RIGHT*.12,UP*.12,MASS)
    _ring(center,FRONT*.12,UP*.12,MASS)
    _line(center,pressure,MASS)
    _ring(pressure,FRONT*.143,RIGHT*.143,TORQUE)
    _arrow(center,actor.motor.motor_force*(force_scale*.001),TORQUE)
    _arrow(center,actor.motor.velocity*.51,AXIS)


func _shapes() -> void:
    var t=actor.tissue
    for j in range(0,t.edges.size(),2):
        _line(t.position[t.edges[j]],t.position[t.edges[j+1]],FLESH)
    for i in t.position.size():
        if t._contact_flags[i]&3:
            _cross(t.position[i],.044,REACH)
            var normal: Vector3=t.normals[i] if t._contact_flags[i]&1 else t.secondary_normals[i]
            _arrow(t.position[i],normal*.139,REACH)
        if t._contact_flags[i]&8:
            _cross(t.position[i],.042,GRIP)
            _arrow(t.position[i],-t.arm_axis[i]*.152,GRIP)
        if t._contact_flags[i]&4:
            var inward: Vector3=-t.arm_inward if i%13==4 else t.arm_inward
            _cross(t.position[i],.036,GRIP)
            _arrow(t.position[i],inward*.104,GRIP)
    for shape in actor.get_children():
        if shape is CollisionShape3D and not shape.disabled:
            _wire(shape.shape,shape.global_transform,HULL)
    for shape in actor.ik.capsules:
        _wire(shape.shape,shape.global_transform,AXIS)
    var face=actor.behavior
    _wire(face.bite_volume,face.bite_frame,LOST if face.strike==3 else REACH)
    _line(face.upper_tooth,face.lower_tooth,REACH)


func _process(dt: float) -> void:
    for i in range(lifetimes.size()-1,-1,-1):
        lifetimes[i]-=dt
        if lifetimes[i]<=.0:
            lost_points.remove_at(i)
            lifetimes.remove_at(i)
    mesh.visible=supports or volumes
    if not mesh.visible or not actor.contacts.initialized: return
    lines.clear_surfaces()
    lines.surface_begin(Mesh.PRIMITIVE_LINES,paint)
    if volumes: _shapes()
    if supports: _loads()
    lines.surface_end()
