extends RefCounted
## Each suspended span receives the component of a real impact that
## reaches its anchors. No proximity timer shakes an empty corridor.
const Arm=preload("res://creature/limb.gd")
const GRIT=preload("res://level/house/grit.gdshader")
const UP:=Vector3.UP
const SHOWER_LIMIT:=3

class Span:
    var node:Node3D
    var rest:Transform3D
    var axis:Vector3
    var side:Vector3
    var extent:float
    var omega:float
    var decay:float
    var offset:=Vector3.ZERO
    var velocity:=Vector3.ZERO
    var awake:=false

    func _init(piece:Node3D,index:int) -> void:
        node=piece
        rest=piece.global_transform
        axis=piece.get_meta(&"axis")
        axis=axis.normalized()
        side=axis.cross(Vector3.UP)
        extent=piece.get_meta(&"length")*.5
        var paired:=index%2
        omega=TAU*(6.47+paired*1.67+2.3/extent)
        decay=4.13+.47*paired+.11*extent

    func excite(amount:float,along:float,sign_:float) -> void:
        # x and y translate the support, z measures deflection at its end.
        var pulse:=Vector3(.357*sign_,-.438,.177*along/extent)
        velocity=(velocity+pulse*amount).limit_length(.72)
        awake=true

    func advance(dt:float) -> bool:
        if not awake:return false
        # Exact solution of the underdamped oscillator for this physics dt.
        var e:=exp(-decay*dt)
        var s:=sin(omega*dt)
        var c:=cos(omega*dt)
        var u:=(velocity+offset*decay)/omega
        var q:=(offset*c+u*s)*e
        velocity=(u*c-offset*s)*(omega*e)-q*decay
        offset=q
        if velocity.length_squared()<.000007 and offset.length_squared()<.000000006:
            offset=Vector3.ZERO
            velocity=Vector3.ZERO
            node.global_transform=rest
            awake=false
            return false
        var basis:=Basis(side,offset.z/extent)*rest.basis
        node.global_transform=Transform3D(basis,rest.origin+side*offset.x+Vector3.UP*offset.y)
        return true


class Shower:
    var node:=MultiMeshInstance3D.new()
    var mat:=ShaderMaterial.new()
    var age:=1.15

    func _init(host:Node3D,mesh:Mesh,random:RandomNumberGenerator) -> void:
        var batch:=MultiMesh.new()
        batch.transform_format=MultiMesh.TRANSFORM_3D
        batch.use_custom_data=true
        batch.mesh=mesh
        batch.instance_count=22
        for i in batch.instance_count:
            batch.set_instance_transform(i,Transform3D.IDENTITY)
            batch.set_instance_custom_data(i,Color(random.randf(),random.randf(),random.randf(),random.randf()))
        mat.shader=GRIT
        node.multimesh=batch
        node.material_override=mat
        node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
        node.custom_aabb=AABB(Vector3(-.72,-2.61,-.39),Vector3(1.44,2.77,.78))
        node.physics_interpolation_mode=Node.PHYSICS_INTERPOLATION_MODE_OFF
        node.hide()
        host.add_child(node)

    func start(source:Vector3,span:Span,power:float,depth:float) -> void:
        node.global_transform=Transform3D(Basis(span.axis,Vector3.UP,span.side),source)
        mat.set_shader_parameter("load",power)
        mat.set_shader_parameter("floor_below",source.y-depth)
        age=.0
        mat.set_shader_parameter("age",age)
        node.show()

    func advance(dt:float) -> bool:
        if not node.visible:return false
        age+=dt
        if age>=1.14:
            node.hide()
            return false
        mat.set_shader_parameter("age",age)
        return true


var active:=false
var _spans:Array[Span]=[]
var _showers:Array[Shower]=[]
var _display:=false
var _hunter:CharacterBody3D
var _water:Node
var _machines:Node
var _shots:Node
var _quiet:=.0
var _random:=RandomNumberGenerator.new()
var _last_hand:=-1
var _last_frame:=-1
var _zone:AABB


func bind_spans(host:Node3D,support:Node) -> void:
    _hunter=host.get_node("../Hunter")
    _water=host.get_node("../Water")
    _machines=host.get_node("../Machines")
    _shots=host.get_node("../Ballistics")
    _display=DisplayServer.get_name()!="headless"
    _random.seed=528087
    for i in 6:
        var node:=support.get_node_or_null("Motion"+str(i)) as Node3D
        if not node or not node.has_meta(&"length") or not node.has_meta(&"axis"):continue
        var span:=Span.new(node,i)
        if _spans.is_empty():_zone=AABB(span.rest.origin,Vector3.ZERO)
        _zone=_zone.expand(span.rest.origin-span.axis*span.extent)
        _zone=_zone.expand(span.rest.origin+span.axis*span.extent)
        _spans.append(span)
    if _spans.is_empty():return
    _zone=_zone.grow(2.84)
    if _display:
        for i in SHOWER_LIMIT:
            _showers.append(Shower.new(host,_shots.spall.geometry[i*3],_random))
    _hunter.balance.bumped.connect(_collision)
    _hunter.assault.hammer.slammed.connect(_slam)
    _hunter.assault.landed.connect(_land)
    _hunter.contacts.placed.connect(_plant)


func _collision(at:Vector3,_normal:Vector3,speed:float) -> void:
    _impact(at,.38+.74*smoothstep(.37,2.81,speed))


func _slam(index:int,at:Vector3,normal:Vector3,v:Vector3,_rid:RID) -> void:
    _last_hand=index
    _last_frame=Engine.get_physics_frames()
    _impact(at,.32+.97*smoothstep(.68,8.48,-v.dot(normal)))


func _land(at:Vector3,speed:float) -> void:
    _impact(at,.31+.98*smoothstep(.64,4.2,speed))


func _plant(index:int,at:Vector3,pipe:bool) -> void:
    if _last_hand==index and _last_frame==Engine.get_physics_frames():return
    if not _zone.has_point(at) or not _hunter.contacts.initialized:return
    var hand:Arm=_hunter.contacts.arms[index]
    if not hand or not hand.planted() or hand.hold.deck:return
    if not pipe and (hand.hold.normal.y<.76 or not hand.grounded()):return
    var speed:=PI*absf(hand.arc.dot(hand.hold.normal))/maxf(.04,hand.duration)
    var motion:float=_hunter.motor.velocity.slide(UP).length()
    var size:=minf(1.,hand.palm_size/.205)
    var power:=size*(.077*speed+.138*motion)
    if pipe:power+=.427
    _impact(at,minf(.92,power))


func _impact(at:Vector3,intensity:float) -> void:
    if intensity<.214 or _hunter.dead or _hunter.passive or not _zone.has_point(at):return
    var leading:Span
    var load:=.0
    var location:=Vector3.ZERO
    for i in _spans.size():
        var span:=_spans[i]
        var offset:=at-span.rest.origin
        var along:=clampf(offset.dot(span.axis),-span.extent,span.extent)
        var closest:=span.rest.origin+span.axis*along
        var side:=(at-closest).slide(UP).length()
        if side>=1.99:continue
        var vicinity:=1.-smoothstep(.76,1.99,side)
        var amount:=intensity*vicinity*(1.-.17*absf(along)/span.extent)
        if amount<.088:continue
        span.excite(amount,along,1. if i%2==0 else -.87)
        active=true
        if amount>load:
            load=amount
            leading=span
            location=closest
    if not leading or _quiet>.0 or load<.28:return
    _quiet=.461+.154*load
    location.y-=.069
    # Negative radius tags an effect caused by the pursuer. It is audible
    # to the player but must not lure the pursuer towards its own footfall.
    _machines.sound_event.emit(&"pipe",location,-(5.1+9.76*load))
    if _display:_shed(leading,location,load)


func _shed(span:Span,source:Vector3,amount:float) -> void:
    for burst in _showers:
        if burst.node.visible:continue
        burst.start(source,span,amount,_water.SURFACE if _water.wet(source) else .0)
        break
    # Reuse the game's airborne dust and chipped concrete. Reserve space
    # for incoming shots and leave the combat RNG streams unchanged.
    var haze:Node=_shots.powder
    var dust_state:int=haze.dice.state
    for i in 4:
        if haze.puffs.size()>=haze.MAX_PUFFS-24:break
        var point:=source+span.axis*_random.randf_range(-.277,.277)
        var flow:=span.side*_random.randf_range(-.23,.23)-UP*_random.randf_range(.27,.69)
        haze.veil(point,flow,.125+.221*amount,.194+.163*amount,.731+.167*i,
            Color(.32,.276,.218,.0),-.84,1.59,.046*i)
    haze.dice.state=dust_state
    var spall:Node=_shots.spall
    var store:Node=spall.debris
    var spin_state:int=store.random.state
    for i in ceili(2.12*amount):
        if store.debris.size()>=74:break
        var level:=1 if i==0 and amount>.64 else 0
        var choice:=level+3*_random.randi_range(0,2)
        var pos:=source+span.axis*_random.randf_range(-.234,.234)+Vector3.DOWN*.026
        var velocity:=span.side*_random.randf_range(-.37,.37)+Vector3.DOWN*_random.randf_range(.23,.82)
        var mass:=.003+.0029*level
        var chip:RigidBody3D=store._launch("Stone",pos,velocity,mass,
            spall.geometry[choice],spall.masonry,spall.hulls[choice])
        chip.angular_velocity=Vector3(_random.randfn(),_random.randfn(),_random.randfn())*16.1
        for child in chip.get_children():
            if child is MeshInstance3D:child.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    store.random.state=spin_state


func advance(dt:float) -> void:
    _quiet=maxf(.0,_quiet-dt)
    active=_quiet>.0
    for span in _spans:
        if span.advance(dt):active=true
    for shower in _showers:
        if shower.advance(dt):active=true
