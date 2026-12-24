extends SceneTree
## Changing the view can defer uploads, never move the waterline, alter a
## parcel or leave an old image in a reassigned slot. No renderer required.
const DT:=1./60.
const ALPHA:=.371
var failures:=0
var checks:=0


func check(ok:bool,label:String) -> void:
    checks+=1
    if ok:return
    if failures<5:push_error(label)
    failures+=1


func sample() -> BloodField:
    var s:=BloodField.new()
    s.configure(4896,.924,.524,99234)
    s.add_shape(Transform3D(Basis.IDENTITY,Vector3(0.,-.1,0.)),Vector3(25.,.2,25.),false)
    s.add_shape(Transform3D(Basis.IDENTITY,Vector3(0.,1.4,-3.1)),Vector3(24.,2.8,.2),false)
    for k in 16:
        var xf:=Transform3D(Basis.IDENTITY,Vector3((k-7.5)*.81,.153,2.1))
        var id:=s.add_shape(xf,Vector3(.32,.306,.32),k%2==0)
        s.move_shape(id,xf,Vector3.ZERO)
    return s


func spill(s:BloodField,step:int) -> void:
    for k in 16:
        var p:=Vector3((k-7.5)*.81,.42,2.1)
        if step%5==1:s.emit_stream(p,p,Vector3.DOWN*4.,12.,.31,k)
        # One band straddles the boundary between two 128-texel pages.
        p=Vector3((k-8)*.896,.06,((step/20)%5-2)*.896)
        if step%4==0:s.emit_stream(p,p,Vector3.DOWN*3.,21.,.12,k+50)
        if step%6==0:
            p=Vector3((k-8)*.896,.077,-2.97)
            s.emit_stream(p,p,Vector3.FORWARD*2.,16.,.13,k+100)


func turn_away(s:BloodField) -> void:
    var sides:=[]
    var center:=Vector3(55.,20.,10.)
    for axis in [Vector3.RIGHT,Vector3.UP,Vector3.BACK]:
        for sign_ in [-1.,1.]:
            var n:Vector3=axis*sign_
            sides.append(Plane(n,center+n))
    s.set_view(sides,center)


func capture(s:BloodField,tiles:Dictionary,coats:Dictionary) -> int:
    var changes:=s.take_film()
    for mark in changes:tiles[mark.slot]=[mark.transform,mark.data]
    var parts:=s.take_coatings()
    for part in parts:coats[part.shape]=part.data
    return changes.size()+parts.size()


func _initialize() -> void:
    var direct:=sample()
    var batch:=sample()
    var all_tiles:={}
    var seen_tiles:={}
    var all_coats:={}
    var seen_coats:={}
    var skipped:=0
    var turns:=0
    var retained:=PackedByteArray()
    var fingerprint:=0
    for step in 134:
        for s:BloodField in [direct,batch]:
            spill(s,step)
            if s==batch:s.prepare_step(DT,2)
            s.step(DT,2,ALPHA if s==batch else -1.)
        if step%7<=1 and step!=133:continue
        var away:=step%17<12 and step<130
        if away:turn_away(batch)
        else:batch.set_view([],Vector3.ZERO)
        var a:=capture(direct,all_tiles,all_coats)
        var b:=capture(batch,seen_tiles,seen_coats)
        check(direct.metrics(true)==batch.metrics(true),"Mass at %d"%step)
        check(direct.draw_buffer(ALPHA,false)==batch.draw_buffer(ALPHA,false),"Droplets at %d"%step)
        var buffer:=batch.visible_buffer(ALPHA,false)
        var counts:=batch.instance_counts()
        if away:
            check(counts.x==0 and buffer.is_empty(),"Camera faces away from the liquid")
        else:
            check(counts.x==counts.y and buffer.slice(0,counts.x*16)==direct.draw_buffer(ALPHA,false),
                "Full particle set on re-entry")
        if away:
            skipped+=a-b
        else:
            turns+=1
            check(all_tiles==seen_tiles,"Tile update after turning at %d"%step)
            check(all_coats==seen_coats,"Object update after turning at %d"%step)
            if retained.is_empty() and not seen_tiles.is_empty():
                retained=seen_tiles[0][1]
                fingerprint=hash(retained)
    check(seen_tiles.size()>=48 and seen_coats.size()==16,"Both particle buffers exercised")
    check(turns>=12 and skipped>64,"Off-screen transfer work is deferred")
    check(not retained.is_empty() and hash(retained)==fingerprint,"Retained image is immutable")
    for step in 6:
        spill(batch,step)
        batch.step(DT,2,ALPHA)
    batch.clear()
    check(batch.take_film().is_empty() and batch.take_coatings().is_empty(),"Reset during a job")
    for repeat in 3:
        var s:=sample()
        spill(s,0)
        for k in 5:s.step(DT,2,ALPHA)
        # Simulate closing the game between physics and the next image.
        s=null
    print("Film views ",checks-failures,"/",checks," tiles ",seen_tiles.size()," objects ",seen_coats.size()," skipped ",skipped)
    quit(1 if failures>0 else 0)

