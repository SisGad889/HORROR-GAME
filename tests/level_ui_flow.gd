extends SceneTree
## Full scene round trips. Use -- --test --props --combat --ui-test --shift.
const Menu:=preload("res://ui/menu.gd")
var args:=OS.get_cmdline_user_args()
var failed:=false
var checks:=0
var folder:=""


func check(success:bool,what:String) -> bool:
    checks+=1
    if not success:failed=true
    print(("PASS " if success else "FAIL ")+what)
    return success


func snap(id:String) -> void:
    if folder.is_empty():return
    for i in 12:await process_frame
    await RenderingServer.frame_post_draw
    var image:=root.get_texture().get_image()
    check(image.save_png(folder+id+".png")==OK,"Captured "+id+" %s"%image.get_size())


func key(code:Key) -> void:
    for pressed in [true,false]:
        var event:=InputEventKey.new()
        event.keycode=code
        event.physical_keycode=code
        event.pressed=pressed
        root.push_input(event,true)
        await process_frame


func await_scene(target:String,old:int) -> bool:
    var until:=Time.get_ticks_msec()+60000
    while Time.get_ticks_msec()<until:
        await process_frame
        if current_scene and current_scene.get_instance_id()!=old:break
    for i in 5:await process_frame
    return check(current_scene!=null and current_scene.get_instance_id()!=old and
        current_scene.scene_file_path==target and not paused,"Scene "+target)


func chapter_video(menu:Node) -> void:
    var world:=current_scene.get_node("World") as WorldEnvironment
    var environment:=world.environment
    var source:=root.get_node("Options")
    check(environment==source.environment and root.world_3d.environment==environment,
        "Chapter menu controls the active WorldEnvironment")
    var scene:=load(Menu.HOUSE) as PackedScene
    var state:=scene.get_state()
    var authored:Environment
    for i in state.get_node_count():
        if state.get_node_name(i)!=&"World":continue
        for j in state.get_node_property_count(i):
            if state.get_node_property_name(i,j)==&"environment":authored=state.get_node_property_value(i,j)
    if not check(authored!=null and environment!=authored,"Scene presets remain local to the chapter"):return
    check(environment.volumetric_fog_enabled and environment.ssr_enabled and source.fog_quality==2
        and is_equal_approx(root.scaling_3d_scale,1.) and root.use_taa
        and root.screen_space_aa==Viewport.SCREEN_SPACE_AA_DISABLED,
        "Start in full resolution, TAA, SSR and volumetric fog")
    var camera:=current_scene.get_node("Player/Eyes") as Camera3D
    check(root.get_camera_3d()==camera and not camera.environment,
        "No camera override hides the chapter environment")
    await key(KEY_DOWN)
    await key(KEY_DOWN)
    await key(KEY_ENTER)
    if not check(menu.options.visible and paused,"Chapter video controls reachable during pause"):return
    await snap("Graphics")
    var controls:Dictionary=menu.options.fields
    controls.scale_percent.value=81
    controls.reflections.grab_focus()
    await key(KEY_ENTER)
    controls.fog_quality.grab_focus()
    await key(KEY_RIGHT)
    check(source.fog_quality==3 and environment.volumetric_fog_enabled,"High fog quality")
    await key(KEY_RIGHT)
    check(not environment.volumetric_fog_enabled and not environment.ssr_enabled and
        is_equal_approx(root.scaling_3d_scale,.81),"Chapter fog, reflections and resolution react to menu")
    await key(KEY_RIGHT)
    check(source.fog_quality==1 and environment.volumetric_fog_enabled,"Low fog quality")
    await key(KEY_RIGHT)
    controls.reflections.grab_focus()
    await key(KEY_ENTER)
    controls.scale_percent.value=100
    check(source.fog_quality==2 and environment.volumetric_fog_enabled and environment.ssr_enabled
        and is_equal_approx(root.scaling_3d_scale,1.),"Original world quality restored")
    for field in [&"volumetric_fog_density",&"volumetric_fog_albedo",&"volumetric_fog_length",
        &"volumetric_fog_anisotropy",&"adjustment_brightness",&"adjustment_contrast",
        &"adjustment_saturation",&"tonemap_exposure",&"tonemap_white",&"ssao_intensity"]:
        check(environment.get(field)==authored.get(field),"%s remains %s"%[field,authored.get(field)])
    await key(KEY_ESCAPE)
    check(paused and menu.settings.has_focus(),"Settings return to chapter pause")
    menu.resume.grab_focus()


func play(chapter:bool) -> void:
    var path:=Menu.HOUSE if chapter else Menu.GALLERY
    var layer:="Interface" if chapter else "Pause"
    var before:=current_scene.get_instance_id()
    await snap("Title")
    if not chapter:
        await key(KEY_DOWN)
        await key(KEY_DOWN)
        await key(KEY_DOWN)
    if not check(root.gui_get_focus_owner().name==("Begin" if chapter else "Gallery"),"Title selection"):return
    await key(KEY_ENTER)
    if not await await_scene(path,before):return
    var menu=current_scene.get_node(layer)
    var reticle=current_scene.get_node("Weapons").hud
    if reticle:
        check(reticle.show_ammo!=chapter,"Gallery counter is exclusive to the range")
    if chapter:
        var old_pause:=current_scene.get_node("Pause")
        check(menu.readout.is_visible_in_tree() and not old_pause.visible and not old_pause.is_processing_input(),
            "One chapter HUD and no second Escape handler")
    await snap("Shift" if chapter else "Gallery")
    if chapter:
        await key(KEY_TAB)
        check(paused and menu.inventory.visible,"Campaign inventory")
        await snap("Inventory")
        await key(KEY_ESCAPE)
        check(not paused and not menu.active,"Only one layer owns Escape")
    await key(KEY_ESCAPE)
    await snap("PauseShift" if chapter else "PauseGallery")
    if not check(paused and menu.resume.has_focus(),"Actual pause"):return
    if chapter:await chapter_video(menu)
    before=current_scene.get_instance_id()
    await key(KEY_DOWN)
    await key(KEY_ENTER)
    if not await await_scene(path,before):return
    before=current_scene.get_instance_id()
    if chapter:
        menu=current_scene.get_node(layer)
        menu.finish(true,{"time":139.})
    else:
        await key(KEY_ESCAPE)
        for i in 3:await key(KEY_DOWN)
    if not check(root.gui_get_focus_owner().name==("Home" if chapter else "Title"),"Return action selected"):return
    await key(KEY_ENTER)
    await await_scene(Menu.TITLE,before)


func _initialize() -> void:
    await process_frame
    if not (args.has("--test") and args.has("--ui-test")):
        print("Use -- --test --props --combat --ui-test --shift")
        quit(2)
        return
    if args.has("--stills") and DisplayServer.get_name()!="headless":
        folder="res://.work/level_ui/"+args[args.find("--stills")+1].validate_filename()+"/"
        DirAccess.make_dir_recursive_absolute(folder)
    root.get_node("Options").storage=""
    change_scene_to_file(Menu.TITLE)
    if await await_scene(Menu.TITLE,0):
        await play(false)
        if not failed and args.has("--shift"):await play(true)
    if current_scene:
        if current_scene.has_method("drain"):await current_scene.drain()
        var audio:=current_scene.get_node_or_null("Acoustics")
        if audio:await audio.stop_and_drain()
    print("LEVEL UI FLOW checks=",checks," failed=",failed)
    quit(1 if failed else 0)
