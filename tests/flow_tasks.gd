extends SceneTree
## The asynchronous path must have no frame lag and must give exactly
## the same particles, liquid surface and deposit events as a serial step.
const DT:=1./60.
var fails:=0
var comparisons:=0
var max_tris:=0


func check(ok:bool,label:String) -> void:
    comparisons+=1
    if ok:return
    if fails<8:push_error(label)
    fails+=1


func sample() -> BloodField:
    var s:=BloodField.new()
    s.configure(3200,.924,.524,99181)
    s.add_shape(Transform3D(Basis.IDENTITY,Vector3(0.,-.1,0.)),Vector3(6.,.2,6.),false)
    s.add_shape(Transform3D(Basis.IDENTITY,Vector3(.66,.34,0.)),Vector3(.07,.68,.79),false)
    return s


func inject(s:BloodField,i:int) -> void:
    var lip:=Vector3(.12*sin(.35*i),1.27+.11*sin(.17*i),.0)
    var rings:=PackedVector4Array()
    if i<32:
        for j in 9:
            var p:=lip+Vector3((j%3-1)*.025,.06-(j/3)*.03,-.03+(j/3)*.015)
            rings.push_back(Vector4(p.x,p.y,p.z,.026))
        for j in 3:
            var p:=lip+Vector3.RIGHT*(j-1)*.031
            s.emit_stream(p,p+Vector3.DOWN*.026,Vector3(.26,-1.,.04),58.,.28,32+j,true)
        s.emit_stream(lip,lip+.12*Vector3.RIGHT,Vector3(.56,-.63,.24),14.,.61,-1)
    s.set_throat(rings,3)


func compare(overlap:bool) -> void:
    var direct:=sample()
    var scheduled:=sample()
    for i in 106:
        var alpha:=fmod(.377*i,1.)
        var steps:=1+i%3
        for s:BloodField in [direct,scheduled]:
            inject(s,i)
            if s==scheduled:s.prepare_step(DT,steps if i!=14 else 6)
            if i==17:
                # A wound appearing after the pressure job started.
                s.emit_stream(Vector3.UP,Vector3.UP*1.1,Vector3.DOWN,74.,.1,64)
            var moving:=.66-i*.021 if i<52 else -.411
            s.move_rigid(1,Transform3D(Basis(Vector3.UP,sin(i*.17)*.21),Vector3(moving,.34,.0)),Vector3.LEFT*1.26,Vector3.ZERO)
            if overlap and s==scheduled:
                s.start_step(DT,steps)
            else:
                s.step(DT,steps,alpha if s==scheduled else -1.)
            if overlap:
                # The wound update can issue several jets before the flight
                # worker finishes sweeping the previous tick's particles.
                for j in i%5:
                    var origin:=Vector3(.1*j,.38,.15)
                    s.emit_stream(origin,origin+Vector3.RIGHT*.02,Vector3.DOWN*1.7,7.+j,.21,131+j)
                if s==scheduled:
                    if i%6!=1:s.finish_step()
                    if i%7!=3:s.prepare_surface(alpha)
        check(direct.metrics(true)==scheduled.metrics(true),"Particle state at tick %d"%i)
        check(direct.take_impacts()==scheduled.take_impacts(),"Surface impacts at tick %d"%i)
        if i%7==3:continue # Two physics ticks between presented frames.
        for j in (2 if i%11==4 else 1):
            var t:=fmod(alpha+.419*j,1.) if i!=16 else .91
            var a:=direct.draw_stream(t)
            var b:=scheduled.draw_stream(t)
            check(a==b,"Triangle or vertex mismatch at tick %d"%i)
            check(direct.draw_buffer(t,true)==scheduled.draw_buffer(t,true),"Drop mismatch at tick %d"%i)
            var packed:=scheduled.visible_buffer(t,not b.is_empty())
            var expected:=direct.draw_buffer(t,not b.is_empty())
            var counts:=scheduled.instance_counts()
            check(counts.x==counts.y and counts.x*16==expected.size() and
                packed.slice(0,counts.x*16)==expected,"Worker presentation at tick %d"%i)
            if b.size()==3:max_tris=maxi(max_tris,b[2].size()/3)
    check(scheduled.metrics(true).peak>900 and max_tris>2500,"Insufficient fluid in test")
    check(scheduled.metrics(true).on_objects>0,"Moving obstacle never touched liquid")


func interrupt() -> void:
    for trial in 16:
        var s:=sample()
        for i in 12:inject(s,i)
        s.prepare_step(DT,2)
        if trial%2:s.step(DT,2,.61)
        else:
            s.start_step(DT,2)
            s.emit_stream(Vector3.UP,Vector3.UP*1.2,Vector3.DOWN,100.,.4,23)
        if trial%4<2:
            s.clear()
            check(s.draw_stream(.61).is_empty() and s.metrics(true).particles==0,"Stale data on restart")
        # Otherwise release the last reference while a job is still pending.


func _initialize() -> void:
    compare(false)
    compare(true)
    interrupt()
    print("Flow scheduling checks=%d failures=%d triangles=%d"%[comparisons,fails,max_tris])
    quit(1 if fails else 0)
