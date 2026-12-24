extends RigidBody3D
## An enamel vessel floats at its own loaded draft. Its four pressure
## samples move with the hull, so a shove off centre can rock or tip it.
const WORLD:=1|2|128|512
const PEOPLE:=4|8|16
const LOOSE:=64|256
const LAYER:=256
const Enamel=preload("res://level/house/enamel.gd")

var shell:=CollisionShape3D.new()
var skin:=MeshInstance3D.new()
var draft:float
var radius:float
var last_wave:Vector3
var player_bump:=.0
var hit_speed:=.0
var quiet:=.0
var _pool:Node3D
var _bottom:=PackedVector3Array()
var _player:RID


func setup(pool:Node3D,label:StringName,at:Vector3,size:Vector3,kilos:float,
        loaded_draft:float,heading:float,cup:bool) -> void:
    _pool=pool
    _player=pool.player.get_rid()
    name=label
    mass=kilos
    draft=loaded_draft
    radius=maxf(size.x,size.z)*.5
    set_meta(&"steel",true)
    collision_layer=LAYER
    collision_mask=WORLD|PEOPLE|LOOSE
    continuous_cd=true
    max_contacts_reported=8
    angular_damp=.84
    linear_damp=.12
    var finish:=PhysicsMaterial.new()
    finish.friction=.42
    finish.bounce=.105
    physics_material_override=finish
    if cup:
        var cylinder:=CylinderShape3D.new()
        cylinder.radius=radius
        cylinder.height=size.y
        shell.shape=cylinder
    else:
        var box:=BoxShape3D.new()
        box.size=size
        shell.shape=box
    shell.shape.margin=.001
    shell.name="Shape"
    skin.name="Skin"
    add_child(shell)
    add_child(skin)
    if DisplayServer.get_name()!="headless":
        Enamel.new().dress(skin,size,cup,pool.SURFACE)
    # The mug rests on its side. Tip the entire cylinder with the rim,
    # including its coating chart, and place the floats in the water plane.
    var heel:=1.154 if cup else .0
    var lean:=Basis(Vector3.BACK,heel)
    var keel:=cos(heel)*size.y*.5+sin(heel)*radius
    for x in [-1.,1.]:
        for z in [-1.,1.]:
            _bottom.append(lean.transposed()*Vector3(x*size.x*.29,-keel,z*size.z*.29))
    top_level=true
    at.y=pool.SURFACE+keel-draft
    transform=Transform3D(Basis(Vector3.UP,heading)*lean,at)
    last_wave=at
    sleeping=true


func _integrate_forces(state:PhysicsDirectBodyState3D) -> void:
    var frame:=state.transform
    var gravity:=maxf(.0,-state.total_gravity.y)
    var damping:=1.16*sqrt(gravity/draft)
    var velocity:=state.linear_velocity
    var spin:=state.angular_velocity
    var shares:=mass*state.step*.25
    for local in _bottom:
        var arm:=frame.basis*local
        var p:=frame.origin+arm
        var depth:float=_pool.SURFACE-p.y
        if depth<=.0 or not _pool.wet(p):continue
        var ratio:=depth/draft
        var wet_part:=minf(ratio,1.)
        var v:=velocity+spin.cross(arm)
        var flow:=v.slide(Vector3.UP)
        var drag:=-flow*(wet_part*minf(1.34+.67*flow.length(),.74/state.step))
        var lift:=clampf(gravity*ratio-damping*v.y*wet_part,.0,gravity*3.4)
        state.apply_impulse((drag+Vector3.UP*lift)*shares,arm)
    # Save the real contact, but dispatch audio and AI signals on the
    # following scene tick. A nearby player is not necessarily the source.
    for i in state.get_contact_count():
        var speed:=state.get_contact_impulse(i).length()/mass
        hit_speed=maxf(hit_speed,speed)
        if state.get_contact_collider(i)!=_player:continue
        var delta:Vector3=frame.origin-_pool.player.global_position
        var away:=delta.slide(Vector3.UP).normalized()
        var closing:float=_pool.player.velocity.dot(away)
        if closing>.12:
            var shove:=maxf(speed,velocity.dot(away))
            player_bump=maxf(player_bump,minf(closing,shove))
