extends RefCounted
## Active forearm control and passive gun/hand dynamics. Real input and
## contact forces continuously drive the pose, including between shots.
const Carrier=preload("res://combat/carrier.gd")
const SOLVER_HZ:=720.
const PALM_SPAN:=.065
const BORE_DEVIATION:=.00061

class Spring:
    var offset:=Vector3.ZERO
    var velocity:=Vector3.ZERO

    func step(dt:float,goal:Vector3,omega:float,damping:float) -> void:
        # Exact solution with a constant goal over this step, 0 < damping < 1.
        var decay:=omega*damping
        var freq:=omega*sqrt(1.-damping*damping)
        var fall:=exp(-decay*dt)
        var c:=cos(freq*dt)*fall
        var s:=sin(freq*dt)*fall/freq
        var error:=offset-goal
        offset=goal+error*(c+decay*s)+velocity*s
        velocity=velocity*(c-decay*s)-error*(omega*omega*s)


var random:=RandomNumberGenerator.new()
var body:=Carrier.new()
var wrist:=Spring.new()
var travel:=Spring.new()
var arm:=Spring.new()
var sway:=Spring.new()
var trunk:=Spring.new()
var elbow:=Spring.new()
var alignment:=Spring.new()
var fatigue:=.0
var clock:=.0
var held:=.0
var focused:=.0
var speed:=.0
var direction:=Basis.IDENTITY
var gait_driven:=false
var head:=Vector2.ZERO
var shift:=Vector3.ZERO
var heavy:=false
var pressure:=.51
var clasp:=.0
var load_bias:=Vector3.ZERO
var strain:=.0
var balance:=Vector3.ZERO
var slip:=.0
var pull:=.0
var roll:=.0
var lift:=Spring.new()
var view:=Spring.new()
var _seed_key:=-1
var _pulses:=Vector3.ZERO
var _motor:=Vector3.ZERO
var _effort:=.0


func _load() -> void:
    var id:=1 if heavy else 0
    if body.type<0 or (held==body.support and body.type==id):
        body.load_grip(id,held,focused,strain,speed,pressure)
        return
    var origin:=body.translation()
    var centre:=body.centre+Carrier.RAIL*body.mass_shift
    var rate:=body.centre_rate()
    # In the moving support arm's frame the incoming hand is stationary.
    # Preserve momentum relative to that frame, including the cycling rail.
    var joining:=held>body.support and body.type==id
    var reach:=travel.offset-elbow.offset+body.off_reach-body.left
    var transport:=elbow.velocity+arm.velocity.cross(reach)
    var linear:=(travel.velocity-transport)*body.mass
    var angular:=body.spin-body.rigid_momentum(arm.velocity)
    body.load_grip(id,held,focused,strain,speed,pressure)
    var delta:=body.axis*(body.centre+Carrier.RAIL*body.mass_shift-centre)
    travel.offset+=origin-body.translation()
    if joining:
        travel.velocity=transport+arm.velocity.cross(delta)+linear/body.mass
        body.spin=body.rigid_momentum(arm.velocity)+angular-delta.cross(linear)
        wrist.velocity=body.velocity(body.spin)
    else:
        # A releasing hand carries away its share at the local grip speed.
        travel.velocity+=wrist.velocity.cross(delta)+body.centre_rate()-rate
        body.spin=body.momentum(wrist.velocity)


func _control(dt:float) -> void:
    fatigue*=exp(-dt*(1.71+held*.87+focused*.26))
    strain=fatigue*(1.-.69*held)*(1.-.42*focused)
    # Convert the contact couple into an equivalent load across the palm.
    var couple:=body.rotary.length()/(PALM_SPAN*(1.+held))
    var load:=sqrt(body.main_force.length_squared()+couple*couple)
    _effort=lerpf(_effort,clampf(load*.027,.0,1.),1.-exp(-dt*59.))
    var squeeze:=.51+focused*.235+held*.067+pull*.073+_effort*.312-strain*.092
    pressure=lerpf(pressure,squeeze,1.-exp(-dt*(39. if squeeze>pressure else 12.)))
    clasp=lerpf(clasp,held*(.754+focused*.101+_effort*.141),1.-exp(-dt*42.))
    # The centre of pressure can move even while the skin is in static
    # contact. Combine thumb pressure, last trigger pull and hand tremor.
    var phase:=_pulses+Vector3(10.13,15.37,18.79)*clock
    var beat:=.79*sin(phase.y*.49+phase.z*.38)
    _motor=Vector3(sin(phase.x+beat)+.33*sin(phase.y*2.7),sin(phase.y),cos(phase.z))
    var transfer:=(_motor.y-.43*_motor.x)*.25*(1.-.36*focused+.24*speed)
    transfer+=.11*(pressure-clasp)
    body.pressure_shift=lerpf(body.pressure_shift,clampf(transfer,-.38,.38),1.-exp(-dt*27.))
    var bias:=(.7+1.25*strain)*(1.-.51*held)
    var goal:=_motor*Vector3(.0078,.006,.0038)*bias
    goal.x+=.0031*pull-.005*balance.x+.028*sway.offset.y
    goal.y+=.018*sway.offset.x-.0038*(1.-pressure)
    load_bias=load_bias.lerp(goal.limit_length(.019),1.-exp(-dt*43.))
    var reserve:=(24.+pressure*29.+clasp*16.)*(1.-.5*strain)
    var excess:=maxf(.0,load-reserve)/reserve
    slip=lerpf(slip,minf(1.,excess),1.-exp(-dt*(78. if excess>slip else 13.)))
    # Uneven flexor recruitment while the wrist yields. Convert differential
    # forces across the palm (N) into an active contact couple (N m).
    # After several fast pulls the hand can yield to either side.
    var weakness:=(1.-held*.73)*(1.-focused*.31)
    var wear:=smoothstep(.25,.83,fatigue*(1.-.59*held)*(1.-.15*focused))
    var yield_load:=weakness*(.36+.63*wear)*slip
    var ulnar:=tanh(load_bias.x/.016+.71*_motor.x+.25*_motor.y-.33)
    var roll_error:=.46*_motor.z-ulnar
    var effort:=Vector3(12.*(_motor.z+.2),68.*ulnar,14.*roll_error)
    effort-=Vector3(.0,balance.x,balance.z)*11.
    alignment.step(dt,effort*(PALM_SPAN*yield_load),40.,.718)
    body.grip_torque=alignment.offset


func arm_inertia() -> Vector3:
    # Effective kg m² about the elbow. Extending into the sights couples
    # part of the upper arm to the forearm swing.
    return Vector3(.042,.041,.016)*(1.+held)*(1.+.37*focused)


func elbow_mass() -> Vector3:
    return Vector3(2.74,2.74,1.86)*(1.+held*.65)


func _transmit(dt:float) -> void:
    # Coupled forearm swing and elbow displacement against the shoulder.
    # Both hands share these modes while braced. The reaction and the
    # contact couple are exactly opposite those applied to the carrier.
    var count:=1.+held
    var spring:=Vector3(58.,114.,42.)*(count*body.stiffness)*body.elbow_inertia_ratio
    var damper:=Vector3(7.2,5.6,1.92)*(count*body.drag)*sqrt(body.elbow_inertia_ratio)
    var torque:=body.arm_moment-spring*arm.offset-damper*arm.velocity
    arm.velocity+=torque/arm_inertia()*dt
    arm.offset+=arm.velocity*dt
    # Axial shoulder resistance saturates when the elbow folds. Keep
    # positive residual stiffness and damping beyond the initial range.
    var restoring:=elbow.offset*12000.
    var damping:=elbow.velocity*235.
    restoring.z=480.*elbow.offset.z+46.08*tanh(elbow.offset.z/.004)
    damping.z=30.*elbow.velocity.z+49.2*tanh(elbow.velocity.z/.24)
    var anchor:=(restoring*body.stiffness+damping*body.drag)*count
    elbow.velocity+=(-body.reaction-anchor)*dt/elbow_mass()
    elbow.offset+=elbow.velocity*dt


func _integrate(dt:float) -> void:
    _control(dt)
    body.load_grip(1 if heavy else 0,held,focused,strain,speed,pressure)
    var angle:=arm.offset.length()
    var forearm:=Basis(arm.offset/angle,angle) if angle>.000001 else Basis.IDENTITY
    body.advance(dt,travel.offset-elbow.offset,travel.velocity-elbow.velocity,wrist.velocity,
        forearm,arm.velocity,load_bias)
    _transmit(dt)
    var linear:=travel.velocity+body.reaction*(dt/body.mass)
    travel.offset+=(travel.velocity+linear)*(.5*dt)
    travel.velocity=linear
    wrist.offset=body.deviation()
    wrist.velocity=body.velocity(body.spin)


func _point(dt:float,turn:Vector2,step:float,jolt:float) -> void:
    # turn is the camera's angular increment. The shoulder and wrist retain
    # their world headings while the view turns, then catch up independently.
    var delta:=Vector3(-turn.y,-turn.x,turn.x*.438)
    var focus:=1.-.605*focused
    var coupled:=1.-.206*held
    var lag:=delta*focus*coupled
    sway.offset=(sway.offset+lag*.78).limit_length(.214*focus)
    trunk.offset=(trunk.offset+lag*.59).limit_length(.178*focus)
    var target:=Vector3(-.34,.24,.63)*jolt
    var k:=(.94 if heavy else 1.)*(1.+focused*.31+held*.099)
    sway.step(dt,target,25.*k,.516)
    trunk.step(dt,target*.68,13.3*k,.733)
    var stride:=Vector3(sin(2.*step-.61)*.021,cos(step+.27)*.026,sin(step)*.047)*speed
    var inertia:=Vector3(-balance.z,-balance.x,-balance.x*1.72)*.036
    var bob:=Vector3.ZERO if gait_driven else (stride+inertia)*focus*coupled
    var breath:=Vector3(sin(clock*1.83),cos(clock*1.33),sin(clock*1.57))*.00325
    var tremor:=Vector3(sin(clock*43.1+_pulses.y),sin(clock*35.6),cos(clock*50.3+_pulses.x)*1.14)
    var fine:=(breath+tremor*(.00086+strain*.008))*focus*(1.-held*.294)
    var aim_error:=sway.offset*.71+trunk.offset*.29+bob+fine
    var base:=Basis.from_euler(aim_error)
    direction=base*body.axis
    var translation:=Vector3(-trunk.offset.y*.566,trunk.offset.x*.364,absf(trunk.offset.y)*.243)
    if not gait_driven:
        translation+=Vector3(sin(step)*.018,cos(2.*step)*.012,-cos(step)*.008)*speed*focus
        translation+=Vector3(-balance.x*.031,absf(balance.x)*-.012,balance.z*.036)*focus
    translation+=Vector3(-fine.y,fine.x,.0)*(.40*focused)
    shift=translation+base*(travel.offset+body.translation())
    head=Vector2(wrist.offset.x*.073+arm.offset.x*.137,wrist.offset.y*.056+arm.offset.y*.091).limit_length(.035)
    # The upper body carries the camera across the line of sight. Apply
    # the opposite angular offset to the presentation so the physical
    # muzzle does not inherit the camera movement twice.
    var step_view:=Vector3.ZERO if gait_driven else Vector3(cos(step*2.)*.022,sin(step-.32)*.029,.0)*speed
    var swing:=Vector3(trunk.offset.x*.19,trunk.offset.y*.24,.0)
    view.step(dt,step_view+swing,16.7,.77)
    roll=clampf(-trunk.offset.y*.374+balance.x*.079+arm.offset.z*.18,-.119,.119)


func tick(dt:float,support:float,aim:float,movement:float,turn:Vector2,step:float,jolt:float) -> void:
    if dt<=.0 or not is_finite(dt):return
    if _seed_key!=random.seed:
        _seed_key=random.seed
        _pulses=Vector3(random.randf(),random.randf(),random.randf())*TAU
    held=clampf(support,.0,1.)
    focused=clampf(aim,.0,1.)
    speed=clampf(movement,.0,1.)
    _load()
    var duration:=minf(dt,.25)
    var n:=maxi(1,ceili(duration*SOLVER_HZ-.00001))
    var h:=duration/n
    for i in n:
        clock+=h
        _integrate(h)
    _point(duration,turn,step,jolt)


func shot(axis:=direction) -> Vector3:
    # Only ammunition variation is sampled here. The displaced muzzle
    # already contains every contribution from movement, load and grip.
    var d:=Vector2.from_angle(random.randf()*TAU)*(sqrt(random.randf())*BORE_DEVIATION)
    return (axis*Vector3(d.x,d.y,-1.)).normalized()


func _impact(delta_omega:Vector3,rail:Vector3) -> void:
    # Over the impulse the hands share one centre of pressure. Solve its
    # 3x3 inverse effective mass so the contacting points acquire the same
    # velocity increment. Each wrist then yields independently in advance().
    var ratio:=body.off_load()/(1.+held)
    var local:=(body.right+load_bias).lerp(body.left,ratio)
    var pin:=body.axis*(local-Carrier.RAIL*body.mass_shift)
    var reach:=(body.main_reach+load_bias).lerp(body.off_reach,ratio)
    reach+=travel.offset-elbow.offset+pin-local
    var relative:=body.impulse/body.mass+delta_omega.cross(pin)-rail
    var response:=Basis.IDENTITY
    var inertia:=arm_inertia()
    var mass:=elbow_mass()
    for i in 3:
        var axis:=response[i]
        var spin:=body.angular_response(pin.cross(axis))
        var swing:=reach.cross(axis)/inertia
        response[i]=axis/body.mass+axis/mass+spin.cross(pin)+swing.cross(reach)
    var contact:=-(response.inverse()*relative)
    body.spin+=pin.cross(contact)
    travel.velocity+=contact/body.mass
    arm.velocity-=reach.cross(contact)/inertia
    elbow.velocity-=contact/mass
    wrist.velocity=body.velocity(body.spin)


func impulse(large:bool,hold_open:=false) -> void:
    heavy=large
    _load()
    # Net impulse in N s. Grip and sighting act through the solver.
    var rate:=body.centre_rate()
    var power:=(9.63 if heavy else 4.56)*random.randf_range(.986,1.014)
    body.discharge(power,hold_open)
    travel.velocity+=body.impulse/body.mass
    _impact(body.velocity(body.spin)-wrist.velocity,body.centre_rate()-rate)
    var shock:=body.impulse.length()/body.mass
    fatigue=minf(1.,fatigue+.069*shock*(1.-held*.5)*(1.+speed*.234))
