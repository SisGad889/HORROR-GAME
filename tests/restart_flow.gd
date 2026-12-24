extends SceneTree
## Pause precisely between the physics step and delivery of its blood mesh.
## Reload via the real pause menu, checking both the old and new solvers.
const MAIN=preload("res://Main.tscn")
var failed:=false


func verify(condition:bool,what:String) -> void:
    if not condition:failed=true
    print(("PASS " if condition else "FAIL ")+what)


func _initialize() -> void:
    await process_frame
    var args:=OS.get_cmdline_user_args()
    if not (args.has("--ui-test") and args.has("--props") and args.has("--test")):
        print("Use -- --test --props --ui-test")
        quit(2)
        return
    var lab:=MAIN.instantiate()
    root.add_child(lab)
    current_scene=lab
    var render:=DisplayServer.get_name()!="headless"
    var runs:=6 if args.has("--repeat") else 2
    for run in runs:
        lab=current_scene
        var h=lab.get_node("Hunter")
        var field=h.blood
        var menu=lab.get_node("Pause")
        var solver_ref:WeakRef=weakref(field.solver)
        h.frenzy.next_spit=1.48
        h.frenzy.next_roar=5.56
        var population:=0
        for i in 310:
            await process_frame
            population=field.solver.metrics(false).particles
            if population>=926+133*(run%5):break
        verify(population>=926,"Live outpour, %d particles before pause"%population)
        var sample:Dictionary=field.solver.metrics(true)
        var id:=lab.get_instance_id()
        menu.open()
        for i in 5:await process_frame
        verify(paused and sample==field.solver.metrics(true),"Pause preserves the complete liquid state")
        if run%2:
            menu.close()
            for i in 4:await process_frame
            verify(not paused and field.solver.metrics(true)!=sample,"Blood resumes")
            if render:verify(field.surface_triangles>600,"Surface renders after resume")
            menu.open()
        if args.has("--quit-wet") and run==runs-1:
            verify(not failed,"Ready to quit during flow")
            if not failed:menu._finish_session(false)
            else:quit(1)
            return
        menu._finish_session(true)
        var until:=Time.get_ticks_msec()+4000
        while Time.get_ticks_msec()<until:
            await process_frame
            if current_scene and current_scene.get_instance_id()!=id:break
        verify(current_scene!=null and current_scene.get_instance_id()!=id and not paused,"Scene reloaded")
        if not current_scene:break
        var fresh=current_scene.get_node("Hunter/Blood")
        verify(fresh.solver.metrics(true).injected==0. and fresh.surface_triangles==0,"No old blood on a new run")
        verify(not solver_ref.get_ref(),"Previous worker and solver released")
        if failed:break
    if current_scene:
        var sound=current_scene.get_node("Acoustics")
        if sound.active_audio:await sound.stop_and_drain()
    print("RESTART fail=",failed," runs=",runs)
    quit(1 if failed else 0)
