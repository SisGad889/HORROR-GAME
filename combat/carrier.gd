extends RefCounted
## A short-stroke slider and a 6-DOF body in the local rest frame of the grip.
## Position and momentum refer to the combined centre of mass, including
## the moving slide. Gravity is already balanced at the resting pose.
const Data=preload("res://combat/moments.gd")
const FOREARM:=preload("res://combat/view/avatar.gd").LENGTH
const SLIDE_TRAVEL:=.031
const RAIL:=Vector3.BACK
# Per-arm stiffness and damping in N/m, N s/m, N m/rad, and N m s/rad.
const LINEAR_K:=Vector3(11200.,15400.,16100.)
const LINEAR_D:=Vector3(78.,87.,87.)
const ROTARY_K:=Vector3(31.,12.,11.4)
const ROTARY_D:=Vector3(.805,.46,.48)
const OVERTRAVEL:=Vector3(.355,.283,.34)
const BRAKE_LIMIT:=2.15
const BORE:=[Vector3(0.,0.,-.19303),Vector3(0.,.022,-.22951)]

var mass:=1.
var centre:=Vector3.ZERO
var mass_shift:=.0
var tensor:=Basis.IDENTITY
var axis:=Basis.IDENTITY
var spin:=Vector3.ZERO
var slide:=.0
var slide_speed:=.0
var caught:=false
var peak_slide:=.0
var bottomed:=false
var type:=-1
var support:=.0
var stiffness:=1.
var drag:=1.
var elbow_inertia_ratio:=1.
var brake:=1.
var right:=Vector3.ZERO
var left:=Vector3.ZERO
var reaction:=Vector3.ZERO
var moment:=Vector3.ZERO
var main_force:=Vector3.ZERO
var off_force:=Vector3.ZERO
var arm_moment:=Vector3.ZERO
var rotary:=Vector3.ZERO
var grip_torque:=Vector3.ZERO
var pressure_shift:=.0
var main_reach:=Vector3.ZERO
var off_reach:=Vector3.ZERO
var impulse:=Vector3.ZERO
var recoil_torque:=Vector3.ZERO
var _rest:=Basis.IDENTITY
var _offset:=Vector3.ZERO
var _orbit:=Vector3.ZERO
var _inverse:=Basis.IDENTITY
var _inertia_key:=-1.
var _support_key:=-1.
var _type_key:=-1


func load_grip(id:int,brace:float,aim:float,strain:float,pace:float,pressure:=.68) -> void:
    type=id
    support=brace
    if brace!=_support_key or id!=_type_key:
        _support_key=brace
        _type_key=id
        _inertia_key=-1.
        mass=lerpf(Data.MASS[id].x,Data.MASS[id].y,brace)
        # Interpolate first and second moments in a common frame. Interpolating
        # tensors about two different centres directly would lose this term.
        var ratio:float=brace*Data.MASS[id].y/mass
        centre=Data.CENTRE[id][0].lerp(Data.CENTRE[id][1],ratio)
        var a:Basis=Data.INERTIA[id][0]
        var b:Basis=Data.INERTIA[id][1]
        _rest=Basis(a.x.lerp(b.x,brace),a.y.lerp(b.y,brace),a.z.lerp(b.z,brace))
        var d:Vector3=Data.CENTRE[id][1]-Data.CENTRE[id][0]
        var coeff:=ratio*(1.-ratio)*mass
        _rest.x+=coeff*(Vector3.RIGHT*d.length_squared()-d*d.x)
        _rest.y+=coeff*(Vector3.UP*d.length_squared()-d*d.y)
        _rest.z+=coeff*(RAIL*d.length_squared()-d*d.z)
        _offset=Data.SLIDE_CENTRE-centre
        _orbit=_offset.cross(RAIL)*Data.SLIDE_MASS
        # The hand is in the mass tensor. Its compliant attachment lies
        # between the wrist joint and the centre of pressure on the palm.
        right=Data.WRIST[id].lerp(Data.GRIP[id],.16)-centre
        left=Data.SUPPORT_WRIST[id].lerp(Data.GUARD[id],.16)-centre
        var main:=Vector3(-.069,.175,-.229).normalized()*FOREARM
        var off:=Vector3(.096,.162,-.228).normalized()*FOREARM
        main_reach=main+right+centre-Data.WRIST[id]
        off_reach=off+left+centre-Data.SUPPORT_WRIST[id]
        # Parallel-axis inertia about the elbow, relative to a neutral
        # grip with the same number of hands (kg m²). The controller
        # recruits more muscle for a larger load on the extended arm.
        var r:=main_reach-right
        elbow_inertia_ratio=(_rest.x.x+mass*(r.y*r.y+r.z*r.z))/(.174+.037*brace)
    stiffness=(.8+.2*aim)*(1.-.075*brace)*(1.-.13*strain)*(1.-.13*pace)
    stiffness*=1.+.12*(pressure-.68)
    drag=sqrt(stiffness)*(1.-.035*strain)
    # The wrist can only recruit so much extra damping for heavy loads.
    brake=drag*(1.+BRAKE_LIMIT*tanh(1.43*(elbow_inertia_ratio-1.)/BRAKE_LIMIT))
    _mass_properties()


func off_load() -> float:
    # Transfer compliance between the palms without creating a third load.
    return support*(1.-pressure_shift)


func _mass_properties() -> void:
    var q:=slide if type==0 else .0
    if q==_inertia_key:return
    _inertia_key=q
    tensor=_rest
    mass_shift=q*Data.SLIDE_MASS/mass
    if q>.0:
        var mz:=q*Data.SLIDE_MASS
        var diagonal:=mz*(2.*_offset.z+q-mass_shift)
        tensor.x+=Vector3(diagonal,.0,-mz*_offset.x)
        tensor.y+=Vector3(.0,diagonal,-mz*_offset.y)
        tensor.z-=Vector3(mz*_offset.x,mz*_offset.y,.0)
    _inverse=tensor.inverse()


func _internal() -> Vector3:
    return _orbit*slide_speed if type==0 else Vector3.ZERO


func rigid_momentum(omega:Vector3) -> Vector3:
    return axis*(tensor*(axis.transposed()*omega))


func momentum(omega:Vector3) -> Vector3:
    return axis*(tensor*(axis.transposed()*omega)+_internal())


func velocity(angular:Vector3) -> Vector3:
    return axis*(_inverse*(axis.transposed()*angular-_internal()))


func angular_response(angular_impulse:Vector3) -> Vector3:
    # Linear part of velocity(), holding the internal rail speed fixed.
    return axis*(_inverse*(axis.transposed()*angular_impulse))


func centre_rate() -> Vector3:
    return axis.z*(slide_speed*Data.SLIDE_MASS/mass) if type==0 else Vector3.ZERO


func discharge(power:float,hold_open:bool) -> void:
    # Reaction on the bore line. No sampled yaw/pitch or stance multiplier.
    impulse=axis.z*power
    var lever:Vector3=BORE[type]-centre-RAIL*mass_shift
    recoil_torque=(axis*lever).cross(impulse)
    spin+=recoil_torque
    if type==0:
        slide_speed+=power*.222/Data.SLIDE_MASS
        peak_slide=slide
        bottomed=false
        caught=hold_open


func _rail(dt:float) -> void:
    if type!=0 or (slide==.0 and slide_speed<=.0) or (caught and slide==SLIDE_TRAVEL):return
    # Return spring, pretension and drag along a finite rail. When the slide
    # stops the remaining spin is automatically taken up by the main frame.
    slide_speed-=(4.8+342.*slide+1.92*slide_speed)*dt/Data.SLIDE_MASS
    slide+=slide_speed*dt
    if slide>=SLIDE_TRAVEL:
        slide=SLIDE_TRAVEL
        slide_speed=.0
        bottomed=true
    elif slide<=.0:
        slide=.0
        slide_speed=.0
    peak_slide=maxf(peak_slide,slide)
    _mass_properties()


func _contact(rest:Vector3,reach:Vector3,amount:float,displacement:Vector3,speed:Vector3,
        omega:Vector3,forearm:Basis,rate:Vector3) -> Vector3:
    var pin:=axis*(rest-RAIL*mass_shift)
    var lever:=forearm*reach
    var joint:=displacement+pin-rest+reach
    var error:=joint-lever
    var relative:=speed+omega.cross(pin)-rate.cross(lever)
    relative-=centre_rate()
    var force:=-(LINEAR_K*error*stiffness+LINEAR_D*relative*drag)*amount
    reaction+=force
    moment+=pin.cross(force)
    # Opposite force at this same point, now measured from the elbow.
    arm_moment-=joint.cross(force)
    return force


func advance(dt:float,displacement:Vector3,speed:Vector3,omega:Vector3,forearm:Basis,
        rate:Vector3,imbalance:Vector3) -> void:
    reaction=Vector3.ZERO
    var rotation:=_log(axis*forearm.transposed())
    var relative:=omega-rate
    var excess:Vector3=(rotation.abs()-OVERTRAVEL).max(Vector3.ZERO)
    # Muscle effort and passive resistance exert opposite couples on the
    # grip and forearm. Both torques use the same local rest axes.
    rotary=forearm*grip_torque-(ROTARY_K*rotation*stiffness+ROTARY_D*relative*brake)*(1.+support)
    rotary-=rotation.sign()*excess*74.+relative*excess*2.
    moment=rotary
    arm_moment=-rotary
    var secondary:=off_load()
    main_force=_contact(right+imbalance,main_reach+imbalance,1.+support-secondary,
        displacement,speed,omega,forearm,rate)
    off_force=Vector3.ZERO
    if support>.0:off_force=_contact(left,off_reach,secondary,displacement,speed,omega,forearm,rate)
    spin+=moment*dt
    _rail(dt)
    var next:=velocity(spin)
    var mid:=(next+omega)*.5
    var angular_speed:=mid.length()
    if angular_speed>.000001:axis=(Basis(mid/angular_speed,angular_speed*dt)*axis).orthonormalized()


func deviation() -> Vector3:
    return _log(axis)


static func _log(basis:Basis) -> Vector3:
    var q:=basis.get_rotation_quaternion()
    # get_axis() can return the unnormalised imaginary part near identity.
    # The quaternion logarithm stays linear there, so small residuals settle.
    var v:=Vector3(q.x,q.y,q.z)
    if q.w<.0:v=-v
    var n:=v.length()
    return v*(2.*atan2(n,absf(q.w))/n) if n>.00001 else v*2.


func translation() -> Vector3:
    return centre-axis*(centre+RAIL*mass_shift)

