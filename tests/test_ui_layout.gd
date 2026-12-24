extends SceneTree
## godot --headless --script tests/test_ui_layout.gd -- --test --props --ui-test
const MAIN=preload("res://Main.tscn")
const MENU=preload("res://ui/pause.gd")
var failures:=0
var checks:=0
var render:=false
var stage:String="res://Main.tscn"


func check(ok:bool,what:String) -> void:
    checks+=1
    if not ok:failures+=1
    print(("PASS " if ok else "FAIL ")+what)


func key(code:Key) -> void:
    for down in [true,false]:
        var event:=InputEventKey.new()
        event.keycode=code
        event.physical_keycode=code
        event.pressed=down
        root.push_input(event,true)
        await process_frame


func frames(count:int) -> void:
    for i in count:await process_frame


func verify(menu:CanvasLayer) -> void:
    var rect:=root.get_visible_rect()
    var off:=[]
    for node in menu.find_children("*","Control",true,false):
        var c:=node as Control
        if c.is_visible_in_tree() and not rect.grow(1.).encloses(c.get_global_rect()):off.append(c.name)
    check(off.is_empty() and root.gui_get_focus_owner()!=null,"Controls inside %s, focus %s, clipped %s"%[rect.size,root.gui_get_focus_owner().name if root.gui_get_focus_owner() else "",off])


func screenshot(id:String) -> void:
    if render:
        await RenderingServer.frame_post_draw
        var image:=root.get_texture().get_image()
        image.save_png("res://.work/menu-"+id+".png")


func _initialize() -> void:
    await process_frame
    var args:=OS.get_cmdline_user_args()
    if not args.has("--ui-test") or not args.has("--test") or not args.has("--props"):
        print("Test requires -- --test --props --ui-test")
        quit(2)
        return
    if args.has("--combat"):stage="res://combat/Gallery.tscn"
    render=DisplayServer.get_name()!="headless"
    if FileAccess.file_exists(MENU.TEST_PATH):DirAccess.remove_absolute(MENU.TEST_PATH)
    var scene=load(stage).instantiate()
    root.add_child(scene)
    current_scene=scene
    var hunter=scene.get_node("Hunter")
    var rack=scene.get_node("Debris")
    var player=scene.get_node("Player")
    var menu=scene.get_node("Pause")
    var body_count:int=rack.bodies.size()
    var initial:Vector3=hunter.position
    if render:RenderingServer.render_loop_enabled=false
    player.camera.rotation.x=-.11
    player.rotation.y=.17
    for i in 200:
        if render and i==178:RenderingServer.render_loop_enabled=true
        await physics_frame
    await screenshot("play")
    var old_mute:=AudioServer.is_bus_mute(0)
    await key(KEY_ESCAPE)
    await frames(3)
    check(paused and menu.visible and AudioServer.is_bus_mute(0),"Escape freezes game and mutes audio")
    var before:Transform3D=hunter.global_transform
    var body_before:Transform3D=rack.bodies.front().global_transform
    var time:float=hunter.frenzy.clock
    check(menu.resume.has_focus(),"Continue focused on opening")
    verify(menu)
    await screenshot("pause")
    await key(KEY_DOWN)
    await key(KEY_DOWN)
    await key(KEY_ENTER)
    await frames(4)
    check(menu.options.visible and menu.cap.has_focus(),"Enter opens graphics and focuses the FPS slider")
    verify(menu)
    await screenshot("video")
    await key(KEY_END)
    check(Engine.max_fps==0 and menu.cap.value==241,"Unlimited mode")
    await key(KEY_HOME)
    check(Engine.max_fps==30,"Minimum FPS")
    await key(KEY_RIGHT)
    check(Engine.max_fps==31,"Increment by one")
    menu.cap.value=117
    menu.scale_slider.value=85
    await key(KEY_DOWN)
    await key(KEY_DOWN)
    await key(KEY_ENTER)
    check(not scene.get_node("World").environment.ssr_enabled and is_equal_approx(root.scaling_3d_scale,.85),"SS reflections and render scale")
    if render:await screenshot("changed")
    var size_before:=root.content_scale_size
    for logical in [Vector2i(1600,900),Vector2i(2134,900),Vector2i(1600,1200)]:
        root.content_scale_mode=Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
        root.content_scale_aspect=Window.CONTENT_SCALE_ASPECT_KEEP
        root.content_scale_size=logical
        await frames(3)
        verify(menu)
    root.content_scale_aspect=Window.CONTENT_SCALE_ASPECT_EXPAND
    root.content_scale_size=size_before
    await key(KEY_ESCAPE)
    check(paused and menu.actions.visible and menu.settings.has_focus(),"Escape returns from graphics with focus")
    check(time==hunter.frenzy.clock and hunter.global_transform==before and (rack.bodies.front().global_transform==body_before),"Simulation, monster and props did not advance")
    await key(KEY_ESCAPE)
    check(not paused and not menu.visible and old_mute==AudioServer.is_bus_mute(0),"Resumed audio and game")
    for i in 12:await physics_frame
    check(hunter.frenzy.clock>time,"Simulation continues")
    player.position.x=.75
    player.set_lamp(false)
    var old_id:int=scene.get_instance_id()
    await key(KEY_ESCAPE)
    await key(KEY_DOWN)
    await key(KEY_ENTER)
    for i in 80:
        await process_frame
        if current_scene and current_scene.get_instance_id()!=old_id:break
    check(current_scene!=null and current_scene.get_instance_id()!=old_id and not paused,"Fresh instance on restart")
    if current_scene:
        scene=current_scene
        menu=scene.get_node("Pause")
        rack=scene.get_node("Debris")
        check(scene.get_node("Hunter").position.distance_to(initial)<.16 and rack.bodies.size()==body_count and rack.broken==0 and rack.dents==0,"Monster, barriers and drums restored")
        check(scene.get_node("Player").lamp_on and absf(scene.get_node("Player").position.x)<.05,"Player restored")
        check(Engine.max_fps==117 and not menu.video.reflections and menu.scale_slider.value==85,"Settings retained after reload")
        await key(KEY_ESCAPE)
        await frames(3)
        verify(menu)
        menu.close()
        if scene.get_node("Acoustics").active_audio:
            scene.get_node("Acoustics").silence()
            await create_timer(.125,true,false,true).timeout
    if FileAccess.file_exists(MENU.TEST_PATH):DirAccess.remove_absolute(MENU.TEST_PATH)
    print("PAUSE checks=",checks," failures=",failures)
    quit(1 if failures>0 else 0)

