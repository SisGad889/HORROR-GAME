extends RefCounted
## Finite volumes in a moving oral passage. Each cell stores millilitres.
## A bolus moves behind the tongue, spreads across the lower dental arch
## and spills over the rim. Each lateral column has its own spill rate.
## Only the flux across the last section is released to the free solver.

const Pose=preload("res://creature/pose.gd")
const COUNT:=14
const WIDTH:=11
var edge:=PackedVector3Array()
var prior:=PackedVector3Array()
var share:=PackedFloat64Array()
var forward:=Vector3.BACK
var lateral:=Vector3.RIGHT
var crest:=.0
var swell:=.0
var slosh:=.0
var contents:=PackedFloat64Array()
var section:=PackedVector4Array()
var path:=PackedVector3Array()
var lengths:=PackedFloat32Array()
var throat:=Vector3.ZERO
var tip:=Vector3.ZERO
var remaining:=.0
var throughput:=.0
var depth:=.0
var peak_radius:=.0
var age:=.0


func _init() -> void:
    contents.resize(COUNT)
    path.resize(COUNT+1)
    lengths.resize(COUNT)
    section.resize((COUNT+1)*WIDTH)
    share.resize(WIDTH)
    edge.resize(WIDTH)
    prior.resize(WIDTH)


func clear() -> void:
    remaining=.0
    throughput=.0
    peak_radius=.0
    age=.0
    slosh=.0
    crest=.0
    swell=.0
    prior.fill(Vector3.ZERO)
    contents.fill(.0)
    section.fill(Vector4.ZERO)


func place(skull:Transform3D,jaw:Transform3D,teeth:Vector3) -> void:
    throat=(skull*(Vector3(.069,1.173,.843)*Pose.size)).lerp(jaw*(Vector3(.069,1.051,.863)*Pose.size),.493)
    var center:Vector3=(skull*(Vector3(.067,1.206,1.127)*Pose.size)).lerp(jaw*(Vector3(.07,1.091,1.171)*Pose.size),.422)
    forward=skull.basis.z.slide(Vector3.UP).normalized()
    lateral=jaw.basis.x
    tip=teeth+Vector3.UP*.009+forward*.046-lateral*.002
    for i in WIDTH:
        var q:=(2.*i)/(WIDTH-1)-1.
        # Uneven enamel and the tongue split the leading edge. The sides
        # of the arch become wetted only after a contraction fills it.
        var tooth:=.011*sin(i*3.612)+.009*cos(i*2.71)
        var nappe:=.021*sin(i*1.77+age*18.7)+.017*cos(i*2.54-age*26.9)
        edge[i]=tip+lateral*((.147+.036*swell)*Pose.size*q)+forward*(nappe-.033*q*q-.006*q)+Vector3.UP*(.032*q*q+tooth)
        if prior[i].is_zero_approx():prior[i]=edge[i]
    crest=edge[0].distance_to(edge[WIDTH-1])
    depth=.0
    for i in COUNT+1:
        var t:=float(i)/COUNT
        path[i]=throat.bezier_interpolate(throat.lerp(center,.827),center.lerp(tip,.628)-Vector3.UP*.048,tip,t)
        if i:
            lengths[i-1]=maxf(path[i].distance_to(path[i-1]),.003)
            depth+=lengths[i-1]


func advance(ml:float,speed:float,dt:float) -> float:
    var shortest:=lengths[0]
    for ds in lengths:shortest=minf(shortest,ds)
    var steps:=maxi(1,ceili(speed*dt/shortest))
    var step:=speed*dt/float(steps)
    var out:=.0
    age+=dt
    remaining+=ml
    for k in steps:
        var inflow:=ml/steps
        for i in COUNT:
            var flux:=contents[i]*minf(1.,step/lengths[i])
            contents[i]+=inflow-flux
            inflow=flux
        out+=inflow
    remaining-=out
    if ml<=.0 and remaining<.00005:
        out+=remaining
        contents.fill(.0)
        remaining=.0
    throughput+=out
    # A roll lowers one corner of the mouth. The tail breaks up first
    # at the higher edge and along the uneven tops of the lower teeth.
    var body:=smoothstep(.0,147.,out)
    swell=lerpf(swell,body,1.-exp(-dt*17.))
    slosh=lerpf(slosh,-lateral.y*.973+.063*sin(age*13.),1.-exp(-dt*11.4))
    var total:=.0
    for k in WIDTH:
        var q:=2.*k/(WIDTH-1)-1.
        var depth_head:=.246+body*.656-.437*q*q+q*slosh
        depth_head+=.217*sin(1.89*k+age*12.1)+.142*cos(4.32*k-.8)+.089*sin(age*34.7-k*3.34)
        share[k]=pow(maxf(.0,depth_head),1.5)
        total+=share[k]
    for k in WIDTH:share[k]/=maxf(total,.000001)
    for i in COUNT+1:
        var p:=path[i]
        var j:=maxi(0,i-1)
        var k:=mini(i,COUNT-1)
        var area:=(contents[j]+contents[k])*1.e-6/(lengths[j]+lengths[k])
        var u:=float(i)/COUNT
        var spread:=.469+.531*smoothstep(.13,.96,u)
        for column in WIDTH:
            var surge:=sin(27.*age-5.67*u+column*2.273)
            var h:=area*lerpf(share[column],1./WIDTH,.244*(1.-swell))
            var radius:=minf(.059,sqrt(maxf(.0,h)/PI)*(1.69+.367*surge))
            peak_radius=maxf(peak_radius,radius)
            var ripple:=.034*surge+.017*sin(35.*age+column*.33-13.2*u)
            var pt:=p+(edge[column]-tip)*spread+Vector3.UP*ripple*sin(PI*u)
            section[i*WIDTH+column]=Vector4(pt.x,pt.y,pt.z,radius)
    return out


func spill(solver:BloodField,ml:float,source:int,velocity:Vector3,dt:float) -> void:
    for k in WIDTH:
        var volume:=ml*share[k]
        if volume<.0000001:continue
        var q:=(2.*k)/(WIDTH-1)-1.
        var current:=velocity+lateral*(.081*slosh+.087*q+.069*cos(age*21.-k))
        current+=Vector3.DOWN*(.197*sin(k*1.72-age*11.7)-.128*q*q)
        current+=forward*(.153*sin(2.31*k+age*16.4)+.083*cos(age*7.7+k*1.8))
        # Gravity draws short ropes through gaps in the teeth while most
        # of the volume pours over the lower row as one irregular sheet.
        var side:=.109+.144*absf(q)
        var drip:=volume*side
        var fleck:=volume*(.013+.011*absf(q))
        solver.emit_stream(prior[k],edge[k]-current*dt,current,volume-drip-fleck,.266+.11*absf(q),source*32+k,true)
        var wide:=current+lateral*(.22*q+.26*sin(k*3.1-age*27.))+forward*(.28+.18*cos(age*22.3+k))
        wide.y*=.671+.228*cos(age*7.54+k)
        solver.emit_stream(prior[k],edge[k]-wide*dt,wide,drip,.476,source*32+WIDTH+k)
        solver.emit_stream(prior[k],edge[k]-current*dt,current, fleck,.373,-1)


func remember() -> void:
    for k in WIDTH:prior[k]=edge[k]
