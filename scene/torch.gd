extends Node3D
## Shoulder and wrist lag behind the eye. Sweep the real lens and pull the
## hand back at close range before the emitter can cross a wall.

signal placed(dt:float)

const Query=preload("res://creature/solid_queries.gd")
@export var lens_rest := Vector3(.217,-.129,-.438)
@export_range(.01,.21,.01) var inertia := .079
@export_range(.0,.069,.001) var bob := .012
@export_range(.2,18.0,.1) var intensity := 5.64
@onready var hunter: CharacterBody3D=get_node_or_null("../../../Hunter")
@onready var player: CharacterBody3D=$"../.."
@onready var beam: SpotLight3D=$"../Beam"
@onready var glove: MeshInstance3D=$Flashlight/Glove
@onready var barrel: MeshInstance3D=$Flashlight/Barrel
var sweep:=Query.new()
var clock:=.0
var step_offset:=Vector3.ZERO
var step_rotation:=Vector3.ZERO
var wrist:=Vector2.ZERO
var reach:=1.
var shade:=ShaderMaterial.new()
var dim:=1.
var scatter:=1.
@onready var air_power:=beam.light_volumetric_fog_energy
var southpaw:=false
var lower:=.0
var low_pose:=.0
var directed:=.0
var close_work:=.0
var stow:=.0


func set_southpaw(left:bool) -> void:
    southpaw=left
    var side:float=-1. if left else 1.
    lens_rest.x=absf(lens_rest.x)*side
    $Flashlight.scale.x=side


func _ready() -> void:
    process_physics_priority=7
    sweep.ball_query.collision_mask=27
    sweep.ray.collision_mask=27
    barrel.layers=2
    barrel.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    glove.layers=2
    glove.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    if DisplayServer.get_name()!="headless":
        shade.shader=preload("res://shaders/grip.gdshader")
        shade.set_shader_parameter("hide_normal",preload("res://assets/player/hide_normal.jpg"))
        shade.set_shader_parameter("worn",preload("res://assets/player/Abrasion.jpg"))
        glove.material_override=shade
        barrel.material_override=shade


func _face_clearance(eye: Vector3,direction: Vector3,range_limit: float) -> float:
    # The physical body stops the player. The protruding teeth, nose
    # and sides of the snout require a shorter lens-to-eye distance.
    if not hunter or hunter.injuries.head_missing or eye.distance_squared_to(hunter.global_position)>10.:
        return range_limit
    var b=hunter.behavior
    var rot: Basis=hunter.pose.frames[hunter.pose.ids[&"Skull"]].basis
    var length:=range_limit
    var front: Vector3=b.skull_position+rot*Vector3(.028,-.023,.637)
    var centers: Array[Vector3]=[b.upper_tooth,b.lower_tooth,front,front-rot.x*.262,front+rot.x*.262]
    for i in centers.size():
        var vec:=centers[i]-eye
        var distance:=direction.dot(vec)
        if distance<.0:continue
        var radius:=.401 if i<2 else .437
        var lateral:=vec.length_squared()-distance*distance
        if radius*radius>lateral:
            length=minf(length,maxf(.0,distance-sqrt(radius*radius-lateral)))
    return length


func _physics_process(dt: float) -> void:
    clock+=dt
    sweep.space=get_world_3d().direct_space_state
    var c: Camera3D=player.camera
    var speed: float=player.speed_fraction
    var t: float=player.phase
    var jolt: float=player.jolt
    wrist=wrist.lerp(player.sway,1.-exp(-dt/inertia))
    var hand:=lens_rest
    var side:float=-1. if southpaw else 1.
    low_pose=lerpf(low_pose,lower,1.-exp(-dt*14.))
    hand+=Vector3(.034*side,-.243,.118)*low_pose
    hand+=Vector3(-.037*side,.039,-.013)*directed
    hand.x+=sin(clock*1.52)*.002+cos(t+.17)*speed*bob+wrist.x*.27
    hand.y+=sin(clock*1.811)*.0032+sin(t*2.-.74)*speed*bob*.67-wrist.y*.26-jolt*.223
    hand.z+=speed*sin(t*2.)*bob*.34+jolt*.31
    # The left hand drops the torch into a chest clip while bracing
    # the firearm. Keep the actual beam and its occlusion test there.
    # When the right arm reaches out with a knife, the left wrist folds
    # back to keep light on its working distance, including the point.
    hand+=step_offset
    hand=hand.lerp(Vector3(-.121,-.052,-.401),close_work)
    hand=hand.lerp(Vector3(-.119,-.365,-.198),stow)
    var d:=hand.normalized()
    var far:=c.to_global(hand+d*.026)
    var limit:=sweep.sphere_sweep(c.global_position,far,.048)
    var cast:=far-c.global_position
    var room:=_face_clearance(c.global_position,cast.normalized(),cast.length())
    limit=minf(limit,room/cast.length())
    reach=minf(limit,lerpf(reach,limit,1.-exp(-dt*7.)))
    reach=clampf(reach,.132,1.)
    var retract:=1.-reach
    var r:=Vector3(-.075+sin(clock*1.81)*.006+speed*cos(t*2.)*.016+wrist.y+.13*jolt,(.072+directed*.031)*side+wrist.x,.014*cos(t)*speed)
    var view_size:=1. if southpaw else lerpf(1.,reach,.834)
    position=hand*reach
    position.y-=retract*.091*view_size
    rotation=r+step_rotation+Vector3(.077*retract-.036*low_pose,side*(.031+.139*retract),-side*(.23*retract+.17*low_pose))
    if close_work>.001:
        var focus:=Vector3(.028,.0,-.823)-position
        var near_angle:=Basis.looking_at(focus).get_euler()
        near_angle.y+=.136
        near_angle.z=-.064
        rotation=rotation.lerp(near_angle,close_work)
    rotation=rotation.lerp(Vector3(-.029,-.041,-.06),stow)
    if southpaw:rotation.z+=(.427+.359*close_work+.224*low_pose)*(1.-.46*stow)
    scale=Vector3.ONE*view_size
    beam.position=position
    beam.rotation=rotation+Vector3(-.01,-side*.031,.0)
    beam.spot_angle=minf(60.,43.1+retract*16.6+close_work*14.5)
    var origin:=beam.global_position
    var hit:=sweep.trace(origin,origin-beam.global_basis.z*3.2)
    var range_to_surface:=origin.distance_to(hit.position) if hit else 3.2
    var target:=lerpf(.167,1.,smoothstep(.051,2.38,range_to_surface))
    dim=lerpf(dim,target,1.-exp(-dt*19.))
    beam.light_energy=intensity*dim
    # Shorten the effective column of illuminated air against near surfaces.
    # Fade over several frames as the beam crosses a shoulder or doorway.
    scatter=lerpf(scatter,lerpf(.493,1.,smoothstep(1.69,3.2,range_to_surface)),1.-exp(-dt*9.))
    beam.light_volumetric_fog_energy=air_power*scatter
    if shade.shader:
        shade.set_shader_parameter("lens_power",1.77 if player.lamp_on else 0.)
    placed.emit(dt)
