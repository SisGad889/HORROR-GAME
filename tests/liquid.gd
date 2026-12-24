extends SceneTree
## Check particle and film storage independently of the visual compositor.
const DT:=1./60.
var fails:=0
var checks:=0
var max_error:=.0
var peak:=0
var budget:=PackedInt32Array()


func expect(ok:bool,what:String) -> void:
    checks+=1
    if not ok:fails+=1
    print(("PASS " if ok else "FAIL ")+what)


func pool(limit:=3200) -> BloodField:
    var s:=BloodField.new()
    s.configure(limit,.58,.21,116)
    s.add_shape(Transform3D(Basis.IDENTITY,Vector3(0.,-.1,0.)),Vector3(20.,.2,20.),false)
    return s


func account(s:BloodField,label:String) -> void:
    var m:=s.metrics(true)
    var err:=absf(m.injected-m.airborne-m.adhered-m.deposited-m.pending-m.missed)
    err=maxf(err,absf(m.stored+m.retired-m.deposited))
    err=maxf(err,absf(m.painted-m.adhered))
    max_error=maxf(max_error,err)
    peak=maxi(peak,m.peak)
    print("Liquid ",label," ml ",snappedf(m.injected,.001)," fixed ",snappedf(m.stored,.001)," moving ",snappedf(m.painted,.001)," runoff ",m.runoff," leak ",m.missed," peak ",m.peak," error ",err)
    expect(err<.015 and m.missed<.001 and m.retired<.001 and m.particles==0,label+" mass and settling")


func wall() -> void:
    var s:=pool()
    s.add_shape(Transform3D(Basis.IDENTITY,Vector3(0.,1.51,1.15)),Vector3(4.,3.02,.16),false)
    var panels:=0
    var ground:=0
    var triangles:=0
    var ribbons:=0
    for i in 300:
        var start=Time.get_ticks_usec()
        if i<32:
            s.emit_stream(Vector3(0.,1.24,0.),Vector3(0.,1.21,.06),Vector3(-.84,.5,5.2),36.,.89,1)
        s.step(DT,2)
        budget.append(Time.get_ticks_usec()-start)
        var mesh:=s.draw_stream(.5)
        if mesh.size()==3:triangles=maxi(triangles,mesh[2].size()/3)
        ribbons=maxi(ribbons,s.draw_buffer(.5).size()/16)
        for t in s.take_film():
            if absf(t.transform.basis.z.y)<.2:panels+=1
            if t.transform.basis.z.y>.99:ground+=1
        s.take_impacts()
    account(s,"concrete")
    expect(panels>0 and ground>0 and s.metrics(false).secondary>80,"gravity, wall and floor splashes")
    expect(triangles>250 and ribbons>120,"connected stream, ribbons and spray")
    s.clear()
    expect(s.draw_stream(.2).is_empty() and s.draw_buffer(.4).is_empty() and not s.metrics(false).tiles,"clear leaves no rendered fluid")
    for i in 12:
        s.emit_stream(Vector3(0.,.97,.78),Vector3(.0,.97,.78),Vector3.BACK*14.,6.,.12,2)
        s.step(DT,2)
    expect(s.metrics(true).stored>.0,"retains scene proxies after reset")


func tumble(round_barrel:bool) -> void:
    var s:=pool()
    var dims:=Vector3(.58,.872,.58) if round_barrel else Vector3(1.11,.037,.193)
    var center:=Vector3(0.,.777,0.)
    var rest:=Transform3D(Basis.IDENTITY,center)
    var id:=s.add_shape(rest,dims,round_barrel)
    var before:=.0
    var peak_held:=.0
    var top:=false
    var last:=.0
    var wet_image:=false
    var tilted:=false
    for i in 360:
        var angle:=smoothstep(41.,102.,i)*2.46
        var transform:=Transform3D(Basis(Vector3.FORWARD,angle),center+Vector3.RIGHT*angle*.18)
        var turn:=(angle-last)/DT
        s.move_rigid(id,transform,Vector3.RIGHT*turn*.18,Vector3.FORWARD*turn)
        last=angle
        if i<18:
            var drop:=center+Vector3(.006,dims.y*.5+.246,.003)
            s.emit_stream(drop,drop,Vector3.DOWN*4.58,18.3,.24,1)
        s.step(DT,2)
        var m:=s.metrics(false)
        peak_held=maxf(peak_held,m.adhered)
        if i==40:before=m.adhered
        var events:=s.take_impacts()
        for k in range(0,events.size(),2):
            if events[k+1].z==float(id) and absf(events[k].y-center.y-dims.y*.5)<.004:top=true
        if i%7==0:
            for t in s.take_coatings():
                if t.shape!=id:continue
                if t.data.size()==t.width*t.height*2 and t.data.has(255) and t.rects.size()==6:
                    wet_image=true
                    if i>92:tilted=true
        if i%24==0:s.take_film()
    var kind:="drum" if round_barrel else "plank"
    var m:=s.metrics(true)
    account(s,kind)
    expect(top and wet_image and tilted and m.on_objects>12,kind+" local wet map survives rotation, top face at correct height")
    expect(peak_held>90. and before>45. and m.adhered<before*.89 and m.runoff>24,kind+" shedding only excess film after rotation (%.2f to %.2f ml)"%[before,m.adhered])
    s.clear()
    expect(s.take_coatings().is_empty() and s.metrics(true).painted==.0,"clears "+kind+" material")


func lateral() -> void:
    var s:=pool()
    var center:=Vector3(-.126,1.16,.0)
    s.add_shape(Transform3D(Basis.IDENTITY,Vector3(2.4,1.95,0.)),Vector3(.28,3.90,12.),false)
    var id:=s.add_shape(Transform3D(Basis.IDENTITY,center),Vector3(.021,1.26,.68),false)
    s.emit_stream(Vector3(0.,1.24,0.),Vector3(0.,1.21,.06),Vector3.DOWN*.2,13.,.01,17)
    s.move_rigid(id,Transform3D(Basis.IDENTITY,-center*Vector3(1,-1,1)),Vector3.RIGHT*15.12,Vector3.ZERO)
    s.step(DT,1)
    expect(s.metrics(true).on_objects>0,"moving board caught slow stream in one frame")
    for i in 330:
        s.move_rigid(id,Transform3D(Basis.IDENTITY,Vector3(.126,1.16,.0)),Vector3.ZERO,Vector3.ZERO)
        s.step(DT,2)
    account(s,"moving plane")


func limit() -> void:
    var s:=pool(64)
    for i in 220:
        if i<18:s.emit_stream(Vector3(0.,1.36,0.),Vector3(.12,1.44,.0),Vector3(1.35,1.23,.0),24.,.75,-1)
        s.step(DT,2)
    var m:=s.metrics(true)
    account(s,"overload")
    expect(m.peak<=64 and m.merged>0,"bounded particle count and conservative merging")


func _initialize() -> void:
    wall()
    tumble(false)
    tumble(true)
    lateral()
    limit()
    budget.sort()
    print("LIQUID checks=%d failures=%d peak=%d max_error=%.6f ml wall_p95=%d usec"%[checks,fails,peak,max_error,budget[284]])
    quit(1 if fails else 0)
