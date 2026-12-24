extends RigidBody3D
## Queue contact data during the Jolt callback. The rack can then split
## welded boards in the next physics tick, outside the locked physics step.
enum Kind { BOARD, PALLET, DRUM, STONE, SLAT, PANEL, LEG }
var kind:=Kind.BOARD
const DRUM_HALF:=Vector3(.2905,.4405,.2905)
var shell:DrumShell
var dents:=0
var crushing:=false
var crush_axis:=Vector3.UP
var crush_rate:=.0
var crush_mass:=.0
var crush_span:=.0
var press_load:=.0
var crushed_at:=Vector3.ZERO
var crush_work:=.0
var crush_time:=.0
var next_dent:=.0
var members:Array[CollisionShape3D]=[]
var stress:=.0
var loaded_at:=Vector3.ZERO
var normal:=Vector3.ZERO
var impact:=.0
var shock:=.0
var contact_point:=Vector3.ZERO
var contact_normal:=Vector3.ZERO
var last_surface:=0
var touches_ground:=false
var slip:=.0
var roll:=.0
var seam:=.0
var next_sound:=.0
var last_push:=-1.
var stepped:=false
var toppled:=false
var initial:=Transform3D.IDENTITY
var age:=.0
var strongest:=.0
var last_speed:=Vector3.ZERO
var hull_usec:=0
var fold_usec:=0
var mesh_usec:=0
var part_masses:=PackedFloat32Array()
var frame_speed:=.0
var diameter:=.0


func _init() -> void:
    collision_layer=64
    collision_mask=1|2|4|64
    continuous_cd=true
    max_contacts_reported=8
    can_sleep=true
    linear_damp=.077
    angular_damp=.31


func strain(point:Vector3,axis:Vector3,force:float) -> void:
    if members.size()<2:return
    if force>stress*.371:
        loaded_at=point
        normal=axis
    stress+=force


func flattened() -> bool:
    return shell and shell.reduction()>.623 and absf(global_basis.transposed().y.dot(shell.load_axis()))>.846 and floor_distance(global_transform)<.054


func crush(at:Vector3,n:Vector3,energy:float) -> float:
    if not shell:return .0
    var deformation:=shell.crush(to_local(at),global_basis.transposed()*n,energy)
    if deformation<=.0:return .0
    dents+=1
    _rebuild()
    return deformation


# Only an opposing support can turn the incoming momentum into sustained
# compression. Otherwise the impact dents the wall and propels the drum.
func press(point:Vector3,n:Vector3,velocity:Vector3,effective_mass:float) -> bool:
    if not shell or crushing or shell.reduction()>.82 or n.y<.56:return false
    var down:=-(velocity-linear_velocity).dot(Vector3.UP)
    if down<3.65 or floor_distance(global_transform)>.049:return false
    var vertical:=global_basis.transposed().y
    var align:=absf(vertical.y)
    if align>.81:
        crush_axis=Vector3.UP
        crush_span=2.*DRUM_HALF.y
    elif align<.32:
        crush_axis=vertical.slide(Vector3.UP).normalized()
        crush_span=2.*DRUM_HALF.x
    else:return false
    if shell.reduction()>.001:
        crush_axis=shell.load_axis()
        if absf(vertical.dot(crush_axis))<.826:return false
    var local:=to_local(point)
    var off:=local.slide(crush_axis)
    var radius:=.29 if align>.81 else .441
    var quality:=1.-.337*smoothstep(radius*.5,radius*1.17,off.length())
    crush_mass=maxf(8.,effective_mass*quality)
    crush_rate=minf(13.45,down*quality*crush_mass/(crush_mass+.426*mass))
    if .5*crush_mass*crush_rate*crush_rate<268.:return false
    crushed_at=shell.chart_position(local)
    crush_work=.0
    crush_time=.0
    crushing=true
    sleeping=false
    return true


func advance_press(dt:float) -> float:
    if not crushing:return .0
    var floor_before:=floor_distance(global_transform)
    var before:=shell.reduction()
    var progress:=before
    var step:=dt/5.
    crush_time+=dt
    for sub in 5:
        # Force plateaus as each hoop kinks, then steeply increases when
        # crushed folds bear against one another. Only plastic work is kept.
        var hardening:=smoothstep(.543,.887,progress)
        var resistance:=1139.+409.*cos(18.9*progress)+7446.*hardening*hardening
        var next:=maxf(.0,crush_rate+(press_load-resistance)*step/crush_mass)
        var ds:=minf((crush_rate+next)*.5*step,(.854-progress)*crush_span)
        progress+=ds/crush_span
        crush_work+=resistance*ds
        crush_rate=next
        if next<=.01 or progress>=.85399 or crush_time>.368:
            crushing=false
            crush_rate=.0
            break
    press_load=.0
    if shell.press(crush_axis,progress):
        _rebuild()
        # The body origin is still the centre of mass. Move it down by the
        # change of the lowest material point while the base stays loaded.
        global_position.y+=clampf(floor_before,.001,.006)-floor_distance(global_transform)
        linear_velocity.y=minf(.0,linear_velocity.y)*.161
        angular_velocity*=exp(-10.8*dt)
        return (progress-before)*crush_span
    return .0


func _rebuild() -> void:
    var started:=Time.get_ticks_usec()
    var collider:=members[0]
    # The Jolt hull carries rolling contacts. The skin solver and liquid
    # sweeps resolve individual concave folds within this envelope.
    var hull:=ConvexPolygonShape3D.new()
    hull.margin=.002
    hull.points=shell.envelope()
    collider.shape=hull
    hull_usec+=Time.get_ticks_usec()-started
    var surface:=collider.get_node_or_null("Surface") as MeshInstance3D
    if not surface:return
    # Keep one immutable drawing mesh. Only the plastic strain changes.
    started=Time.get_ticks_usec()
    var folds:=shell.description()
    var count:=folds.size()/3
    folds.resize(30)
    var axis:=shell.load_axis()
    var pressure:=Vector4(axis.x,axis.y,axis.z,shell.reduction())
    fold_usec+=Time.get_ticks_usec()-started
    started=Time.get_ticks_usec()
    var metal:=surface.material_override as ShaderMaterial
    surface.extra_cull_margin=.43
    metal.set_shader_parameter("folds",folds)
    metal.set_shader_parameter("fold_count",count)
    metal.set_shader_parameter("compression",pressure)
    mesh_usec+=Time.get_ticks_usec()-started


func floor_distance(frame:Transform3D) -> float:
    var height:=INF
    for c in members:
        var pose:=frame*c.transform
        var n:=pose.basis.transposed().y
        var r:=.0
        if c.shape is BoxShape3D:
            r=n.abs().dot(c.shape.size)*.5
        else:
            r=-shell.support(-n).dot(n)
        height=minf(height,pose.origin.y-r)
    return height


func _floor_impact(frame:Transform3D,state:PhysicsDirectBodyState3D) -> void:
    # CCD may yield the body just below the screed before Jolt reports a
    # manifold. Recover the first point and its incoming speed before the
    # floor constraint removes that speed, including rotation about the COM.
    var lowest:=Vector3.INF
    for part in members:
        var xf:=frame*part.transform
        var n:=xf.basis.transposed().y
        var support:=Vector3.ZERO
        if part.shape is BoxShape3D:
            for k in 3:
                if absf(n[k])>.003:support[k]=-signf(n[k])*part.shape.size[k]*.5
        else:
            support=shell.support(-n)
        var point:=xf*support
        if point.y<lowest.y:lowest=point
    var down:=-(state.linear_velocity+state.angular_velocity.cross(lowest-frame.origin-state.center_of_mass)).y
    if down>maxf(.662,impact):
        contact_point=Vector3(lowest.x,.0,lowest.z)
        contact_normal=Vector3.UP
        last_surface=1
        impact=down
        shock=mass*down
        strongest=maxf(strongest,shock)
        touches_ground=true
        if members.size()>1 and down>1.27:strain(contact_point,contact_normal,shock)


func _integrate_forces(state:PhysicsDirectBodyState3D) -> void:
    touches_ground=false
    slip=.0
    roll=.0
    var frame:=state.transform
    var penetration:=-floor_distance(frame)
    if penetration>.0038:
        _floor_impact(frame,state)
        frame.origin.y+=penetration-.001
        state.transform=frame
        if state.linear_velocity.y<.0:state.linear_velocity.y=.0
    var v:=state.linear_velocity
    var w:=state.angular_velocity
    frame_speed=v.length()+w.length()*.123
    if v.length_squared()>64.:state.linear_velocity=v.limit_length(8.)
    if w.length_squared()>374.:state.angular_velocity=w.limit_length(19.34)
    for i in state.get_contact_count():
        var pos:=state.get_contact_local_position(i)
        var axis:=state.get_contact_local_normal(i)
        var other:=state.get_contact_collider_object(i) as CollisionObject3D
        if not other:continue
        var creature:=bool(other.collision_layer&(8|16))
        var dv:=state.get_contact_local_velocity_at_position(i)-state.get_contact_collider_velocity_at_position(i)
        var intensity:=state.get_contact_impulse(i).length()
        if other.collision_layer&1 and axis.y>.781 and pos.y<.073:
            touches_ground=true
            slip=maxf(slip,dv.slide(axis).length())
            if kind==Kind.DRUM:
                var side:=1.-smoothstep(.19,.57,absf(frame.basis.y.y))
                roll=maxf(roll,absf(w.dot(frame.basis.y))*.291*side)
        var speed:=maxf(absf(axis.dot(dv)),absf(axis.dot(last_speed-v)))
        if intensity>.05:speed=maxf(speed,minf(intensity/maxf(mass,.35),8.))
        if speed>impact:
            contact_point=pos
            contact_normal=axis
            impact=speed
            shock=intensity
            last_surface=other.collision_layer
        strongest=maxf(strongest,intensity)
        if members.size()>1 and (creature or (speed>1.27 and other.collision_layer&(1|64))):
            strain(pos,axis,maxf(intensity,minf(speed*mass*.47,53.)))
    if shell and shell.reduction()>.623 and touches_ground:
        # Friction at the wide creased contact patch, including torsion.
        var normal:=frame.basis*shell.load_axis()
        var area:=smoothstep(.796,.994,absf(normal.y))
        state.angular_velocity-=w*(1.-exp(-state.step*18.7*area))
        roll*=1.-area
    elif kind==Kind.DRUM and roll>.003 and slip<1.6:
        # A dented seam dissipates energy even in pure rolling, when the
        # Coulomb friction at the instantaneous contact point is zero.
        var axle:=frame.basis.y
        var spin:=w.dot(axle)
        var retard:=minf(absf(spin),state.step*(2.68+absf(spin)*.236))
        state.angular_velocity-=axle*signf(spin)*retard
    last_speed=v
