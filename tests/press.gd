extends "res://tests/obstacles.gd"
## Real palm sweep with a free rigid drum. --flat lays it on its side.
var folds_heard:=0


func _initialize() -> void:
    await process_frame
    var lab:=SCENE.instantiate()
    root.add_child(lab)
    var h=lab.get_node("Hunter")
    var p=lab.get_node("Player")
    var d=lab.get_node("Debris")
    var args:=OS.get_cmdline_user_args()
    var flat:=args.has("--flat")
    if not d.enabled_here:
        push_error("Use -- --test --props")
        lab.free()
        quit(1)
        return
    var drum=d.get_node("Oxide")
    var shell:DrumShell=drum.shell
    var hammer=h.assault.hammer
    d.noise.connect(func(kind,_point,_speed):
        if kind=="fold":folds_heard+=1)
    list=h.blood.mounts.values()
    if args.has("--dense"):start_recording(h.pose,"press-side" if flat else "press-cap")
    p.enabled=false
    p.position=Vector3(.897,.301,-3.86)
    h.frenzy.next_spit=28.
    h.frenzy.next_roar=14.
    h.rush.next_rush=15.
    h.assault.next_grab=.644
    h.assault.next_jump=7.24
    h.assault.last_hand=1
    h.assault.random.seed=5197
    hammer.probability=1.
    var steady:=true
    var floor_min:=.0
    var monotone:=true
    var top:=.0
    var widest:=.0
    var low_speed:=INF
    var prev:=.0
    var from:=.0
    var descent:=.0
    var start:=0
    var finish:=0
    var mass_before:float=drum.mass
    var height:=.0
    for i in 209:
        await physics_frame
        if i==3:
            var u:=Vector3.UP
            var point:Vector3=drum.position+u*.44
            expect(not drum.press(point,u,Vector3.DOWN*2.,48.),"A light tap does not collapse the shell")
            expect(not drum.press(point,Vector3.LEFT,Vector3(10.,-7.,.0),48.),"Lateral hit leaves the barrel mobile")
            drum.position.y+=1.
            expect(not drum.press(point+u,u,Vector3.DOWN*12.,48.),"An unsupported drum cannot be flattened in midair")
            drum.transform=Transform3D(Basis(u,1.27),Vector3(-1.106,.446,-5.368))
            if flat:drum.transform=Transform3D(Basis(Vector3.RIGHT,PI*.5),Vector3(-1.06,.294,-5.368))
            drum.reset_physics_interpolation()
        if i>=96:p.position=Vector3(.897,.301,-3.86)
        await process_frame
        if out:record(h.pose,h.global_position)
        var c:=shell.reduction()
        monotone=monotone and c>=prev
        prev=c
        if i<4:continue
        floor_min=minf(floor_min,drum.floor_distance(drum.global_transform))
        if not start and drum.crushing:
            start=i
            from=h.contacts.arms[hammer.impact_arm].points[-1].y
        if not start:continue
        var n:Vector3=drum.global_basis.transposed().y
        var axis:=shell.load_axis()
        height=(shell.support(axis)-shell.support(-axis)).dot(axis)
        var across:=Vector3.UP.cross(axis) if flat else Vector3.RIGHT
        widest=maxf(widest,(shell.support(across)-shell.support(-across)).dot(across))
        if not finish:
            low_speed=minf(low_speed,h.motor.velocity.length())
            descent=from-h.contacts.arms[hammer.impact_arm].points[-1].y
            if not drum.crushing:finish=i
        elif i>finish+14:
            steady=steady and absf(n.dot(axis))>.989
            top=maxf(top,drum.position.y+n.dot(shell.support(n)))
    expect(start>0 and hammer.impacts==1 and d.walloped==1 and hammer.hit_speed>7.5,"Single overhead collision at %.2f m/s"%hammer.hit_speed)
    expect(d.collapsed==1 and folds_heard==1,"Exactly one buckle sound for sustained compression")
    expect(monotone and finish>=start+4 and finish<=start+14,"Monotone deformation over %d ticks"%(finish-start))
    expect(drum.crush_work>762. and drum.mass==mass_before,"Plastic work %.1f J at %.2f kg, no lost mass"%[drum.crush_work,drum.mass])
    expect(height<(.124 if flat else .181) and widest>.641,"Residual thickness %.1f mm, spread %.1f mm"%[1000.*height,1000.*widest])
    expect(steady and top<(.163 if flat else .198) and floor_min>-.005,"Final upper surface %.1f mm, lowest contact %.1f mm"%[top*1000.,floor_min*1000.])
    expect(descent>(.345 if flat else .535) and low_speed>1.82,"Wrist follows %.3f m at %.2f m/s or more"%[descent,low_speed])
    var analytic:=DrumShell.new()
    var direction:=Vector3(.86,0.,.48).normalized() if flat else Vector3.UP
    analytic.press(direction,.823)
    var error:=.0
    for i in 73:
        var pt:=Vector3(.286*cos(i*.458),.44*cos(i*2.166),.286*sin(i*.458))
        error=maxf(error,pt.distance_to(analytic.chart_position(analytic.material(pt))))
    expect(error<.00002 and not analytic.press(direction,.2),"Invertible paint coordinates, no elastic reset (%.4f mm)"%(error*1000.))
    if out:
        out.close()
        shapes.close()
        folds.close()
    lab.free()
    print("Press ",("side" if flat else "lid")," failures ",failures)
    quit(1 if failures else 0)
