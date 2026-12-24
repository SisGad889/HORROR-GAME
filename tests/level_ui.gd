extends SceneTree
## godot --headless --fixed-fps 60 --script tests/level_ui.gd -- --test --combat --props
## Optional --stills NAME writes Forward+ frames under .work/level_ui/NAME.
const Front:=preload("res://ui/Title.tscn")
const HUD:=preload("res://level/hud.gd")
const OptionsFile:=preload("res://ui/options.gd")
const Pack:=preload("res://level/loadout.gd")
var args:=OS.get_cmdline_user_args()
var out:=""
var checks:=0
var failures:=0
var options:OptionsFile
var fixture:Node
var bag:Pack
var hud:HUD
var health:=54
var replayed:=false


func check(success:bool,what:String) -> void:
    checks+=1
    if not success:failures+=1
    print(("PASS " if success else "FAIL ")+what)


func frames(n:int=3) -> void:
    for i in n:await process_frame


func key(code:Key) -> void:
    for pressed in [true,false]:
        var event:=InputEventKey.new()
        event.keycode=code
        event.physical_keycode=code
        event.pressed=pressed
        root.push_input(event,true)
        await process_frame


func action(name_:StringName) -> void:
    for pressed in [true,false]:
        var event:=InputEventAction.new()
        event.action=name_
        event.pressed=pressed
        root.push_input(event,true)
        await process_frame


func click(control:Control,index:MouseButton=MOUSE_BUTTON_LEFT) -> void:
    var at:=control.get_global_rect().get_center()
    var motion:=InputEventMouseMotion.new()
    motion.position=at
    motion.relative=Vector2(3,2)
    root.push_input(motion,true)
    await process_frame
    for pressed in [true,false]:
        var event:=InputEventMouseButton.new()
        event.position=at
        event.global_position=at
        event.button_index=index
        event.pressed=pressed
        root.push_input(event,true)
        await process_frame


func frame(id:String,layer:Node,focus:bool=true) -> void:
    await frames(4)
    var rect:=root.get_visible_rect()
    var outside:=[]
    for c:Control in layer.find_children("*","Control",true,false):
        if c.get_viewport()!=root or not c.is_visible_in_tree():continue
        if not rect.grow(1.).encloses(c.get_global_rect()):outside.append(c.name)
    var owner:=root.gui_get_focus_owner()
    check(outside.is_empty() and (not focus or owner!=null),"%s %s clipped %s focus %s"%[
        id,rect.size,outside,owner.name if owner else "—"])
    if out:
        await RenderingServer.frame_post_draw
        var image:=root.get_texture().get_image()
        check(image.save_png(out+id+".png")==OK,"Capture "+id+" %s"%image.get_size())


func sizes(layer:Node) -> void:
    var original:=root.content_scale_size
    var aspect:=root.content_scale_aspect
    root.content_scale_aspect=Window.CONTENT_SCALE_ASPECT_KEEP
    for logical in [Vector2i(1600,900),Vector2i(2160,900),Vector2i(1600,1200)]:
        root.content_scale_size=logical
        await frame("%s-%d-%d"%[layer.name,logical.x,logical.y],layer)
    root.content_scale_size=original
    root.content_scale_aspect=aspect
    await frames()


func controls(page:Control) -> void:
    await key(KEY_E)
    await key(KEY_E)
    await key(KEY_E)
    await frame("keys",page)
    check(page.current==3 and page.fields.forward.has_focus(),"Keyboard tab navigation")
    await key(KEY_ENTER)
    await key(KEY_ESCAPE)
    check(page.visible and page.listening.is_empty(),"Escape only cancels key capture")
    await key(KEY_ENTER)
    await key(KEY_A)
    check(page.cancel.has_focus(),"Occupied physical key requires a decision")
    await key(KEY_UP)
    await key(KEY_ENTER)
    check(InputMap.action_get_events("left")[0].physical_keycode==KEY_W and options.key_name(&"forward")=="A","Swap both bindings")
    await click(page.fields.flashlight)
    await click(page.fields.flashlight,MOUSE_BUTTON_XBUTTON1)
    check(InputMap.action_get_events("flashlight")[0].button_index==MOUSE_BUTTON_XBUTTON1,"Map an extra mouse button")
    await click(page.fields.inventory)
    await key(KEY_I)
    await click(page.fields.interact)
    await key(KEY_G)
    check(options.key_name(&"inventory")=="I" and options.key_name(&"interact")=="G","Remap inventory and prompt")
    await click(page.tabs[2])
    await frame("game",page)
    await key(KEY_RIGHT)
    await key(KEY_DOWN)
    await key(KEY_RIGHT)
    await click(page.fields.invert_y)
    await click(page.fields.crosshair)
    check(options.invert_y and options.crosshair and is_equal_approx(options.fov,59.) and
        is_equal_approx(options.sensitivity,.002),"Gameplay sliders and switches")
    await click(page.tabs[1])
    await frame("sound",page)
    var master:=AudioServer.get_bus_volume_db(0)
    var chest:=AudioServer.get_bus_index("Chest")
    var throat:=AudioServer.get_bus_index("Throat")
    var ch:=AudioServer.get_bus_volume_db(chest)
    var th:=AudioServer.get_bus_volume_db(throat)
    await key(KEY_HOME)
    check(AudioServer.get_bus_volume_db(0)<=-95.,"Master mute")
    await key(KEY_END)
    page.fields.creature.value=50.
    check(is_equal_approx(AudioServer.get_bus_volume_db(0),master) and
        is_equal_approx(AudioServer.get_bus_volume_db(chest),ch+linear_to_db(.5)) and
        is_equal_approx(AudioServer.get_bus_volume_db(throat),th+linear_to_db(.5)),"Mix preserves relative gains")


func graphics(page:Control) -> void:
    await frame("graphics",page)
    await key(KEY_END)
    check(Engine.max_fps==0 and page.fields.cap.value==241,"Unlimited frame rate")
    await key(KEY_HOME)
    await key(KEY_RIGHT)
    check(Engine.max_fps==31,"FPS unit increments")
    page.fields.cap.value=120
    page.fields.scale_percent.value=81
    await key(KEY_DOWN)
    await key(KEY_DOWN)
    await key(KEY_ENTER)
    check(is_equal_approx(root.scaling_3d_scale,.81) and not options.environment.ssr_enabled,"Render scale and reflections")
    await click(page.fields.fog_quality)
    await key(KEY_RIGHT)
    check(not options.environment.volumetric_fog_enabled,"Volumetric fog changes the actual environment")
    await click(page.fields.shadows)
    await key(KEY_RIGHT)
    check(root.positional_shadow_atlas_size==2048,"Shadow atlas responds to quality")
    await click(page.fields.antialias)
    check(not root.use_taa and root.screen_space_aa==Viewport.SCREEN_SPACE_AA_DISABLED,"Disable default TAA")
    await key(KEY_RIGHT)
    check(root.screen_space_aa==Viewport.SCREEN_SPACE_AA_FXAA,"FXAA")
    await key(KEY_RIGHT)
    check(root.screen_space_aa==Viewport.SCREEN_SPACE_AA_SMAA,"SMAA")
    await key(KEY_RIGHT)
    check(root.use_taa and root.screen_space_aa==Viewport.SCREEN_SPACE_AA_DISABLED,"TAA replaces spatial AA")
    await key(KEY_LEFT)
    page.fields.brightness.value=128
    check(is_equal_approx(options.environment.adjustment_brightness,1.28),"Scene brightness")
    if args.has("--display-test") and DisplayServer.get_name()!="headless":
        await click(page.fields.sync)
        check(DisplayServer.window_get_vsync_mode()==DisplayServer.VSYNC_ENABLED,"VSync")
        await key(KEY_ENTER)
        await click(page.fields.screen)
        check(root.borderless and root.mode==Window.MODE_WINDOWED,"Borderless")
        await key(KEY_ENTER)
        await frames(8)
        check(root.mode==Window.MODE_FULLSCREEN,"Fullscreen")
        await key(KEY_ENTER)
        await frames(8)
        check(root.mode==Window.MODE_WINDOWED and not root.borderless,"Windowed")


func title() -> void:
    var room:=Front.instantiate()
    root.add_child(room)
    current_scene=room
    var menu=room.menu
    var page=menu.options
    await frames(14)
    await frame("title",menu)
    await sizes(menu.actions)
    await action(&"ui_down")
    check(menu.settings.has_focus(),"Directional menu action")
    await key(KEY_ENTER)
    check(page.visible and page.fields.cap.has_focus(),"Settings page starts at frame limiter")
    await graphics(page)
    await controls(page)
    await sizes(page)
    await key(KEY_ESCAPE)
    check(menu.settings.has_focus() and menu.actions.visible and not paused,"Restore title focus")
    var config:=ConfigFile.new()
    check(config.load(options.storage)==OK and config.get_value("keys","inventory")==KEY_I and
        config.get_value("video","cap")==120 and config.get_value("game","invert_y")==true,"Preferences persisted")
    options.reset()
    options.restore()
    check(options.key_name(&"inventory")=="I" and options.key_name(&"left")=="W" and options.invert_y
        and options.cap==120 and options.creature==50,"Reload configuration including swapped keys")
    await room.drain()
    room.free()
    await frames()


func build_fixture() -> void:
    fixture=load("res://combat/Gallery.tscn").instantiate()
    bag=Pack.new()
    bag.name="Loadout"
    fixture.add_child(bag)
    hud=HUD.new()
    hud.name="Interface"
    fixture.add_child(hud)
    current_scene=null
    root.add_child(fixture)
    current_scene=fixture
    fixture.get_node("Hunter").set_physics_process(false)
    var player=fixture.get_node("Player")
    player.enabled=false
    player.camera.rotation=Vector3(-.133,.0,.0)
    hud.set_health(health,100)
    hud.set_area("Служебное помещение")
    hud.set_prompt("Подобрать предохранитель")
    hud.set_objective("Найти недостающий предохранитель и включить насос в машинном зале")
    hud.toast("Получено 9 патронов")
    hud.equip_requested.connect(bag.equip)
    hud.use_medkit.connect(func():
        if bag.consume(&"medkit"):
            health=100
            hud.set_health(100,100))
    bag.changed.connect(func():hud.set_inventory(bag.snapshot()))
    await frames(8)


func chapter() -> void:
    await build_fixture()
    check(is_equal_approx(fixture.get_node("Player").sensitivity,.002) and
        is_equal_approx(fixture.get_node("Player/Eyes").fov,59.),"Camera and sensitivity on fresh scene")
    check(hud._interact.text=="G" and hud._bag_key.text=="I","Prompt and objective follow current bindings")
    await key(KEY_TAB)
    check(not paused,"Original inventory binding removed")
    await key(KEY_I)
    await frame("empty",hud)
    check(paused and hud.inventory.back.has_focus(),"Empty inventory focuses close")
    await key(KEY_ESCAPE)
    bag.collect(&"pistol",11)
    bag.collect(&"revolver",4)
    bag.collect(&"pistol_ammo",39)
    bag.collect(&"revolver_ammo",23)
    bag.collect(&"medkit",2)
    bag.collect(&"keycard")
    bag.collect(&"fuse",2)
    await frames(20)
    await frame("play",hud,false)
    var actor:=fixture.get_node("Hunter")
    var clock:float=actor.frenzy.clock
    await key(KEY_I)
    await frame("inventory",hud)
    await sizes(hud.inventory)
    check(paused and not hud.display.visible and hud.inventory.buttons[0].has_focus(),"Pause for inventory")
    await key(KEY_DOWN)
    await key(KEY_ENTER)
    check(bag.slot==2 and hud.readout.loaded==4 and hud.readout.reserve==23,"Equip second weapon and show live ammunition")
    await click(hud.inventory.medkit)
    check(bag.count_item(&"medkit")==1 and hud.readout.hp==100 and hud.inventory.medkit.disabled,"Consume exactly one medkit")
    check(actor.frenzy.clock==clock and paused,"Inventory does not tick gameplay")
    await key(KEY_I)
    check(not paused and hud.display.visible,"Resume from inventory")
    await key(KEY_ESCAPE)
    await frame("pause",hud)
    await click(hud.settings)
    await click(hud.options.reset)
    await frame("reset",hud)
    await key(KEY_ESCAPE)
    check(hud.options.reset.has_focus() and options.invert_y,"Cancel reset")
    await key(KEY_ENTER)
    await click(hud.options.confirm)
    check(not options.invert_y and options.key_name(&"inventory")=="Tab" and hud._interact.text=="E"
        and options.creature==100 and options.cap==60,"Reset keys, audio, graphics and live prompts")
    await key(KEY_ESCAPE)
    await key(KEY_ESCAPE)
    check(not paused and not hud.active,"Esc from pause settings and resume")
    await key(KEY_TAB)
    await key(KEY_ESCAPE)
    check(not paused,"Esc closes inventory without also opening pause")
    hud.finish(false,{"time":325.19,"hits":19,"shots":35,"cause":"Смертельная рана","items":4})
    await frame("death",hud)
    await key(KEY_ESCAPE)
    await key(KEY_TAB)
    check(paused and hud.outcome.visible and not hud.inventory.visible,"No escape from defeat")
    hud.replay_requested.connect(func():replayed=true)
    await click(hud.outcome.find_child("Again",true,false))
    check(replayed and not paused,"Optional replay signal")
    if current_scene==fixture:fixture.free()
    await frames()
    await build_fixture()
    hud.finish(true,{"time":752.19,"hits":41,"shots":53,"items":10,"kills":1,"health":76})
    await frame("win",hud)
    check(paused and root.gui_get_focus_owner().name==&"Home","Completion focuses title")
    await key(KEY_ENTER)
    await frames(12)
    check(not paused and current_scene and current_scene.scene_file_path=="res://ui/Title.tscn","Return to title")
    if current_scene:
        if current_scene.has_method("drain"):await current_scene.drain()
        current_scene.free()


func _initialize() -> void:
    await process_frame
    if not args.has("--test"):
        print("Use -- --test --combat --props")
        quit(2)
        return
    if args.has("--stills") and DisplayServer.get_name()!="headless":
        out="res://.work/level_ui/"+args[args.find("--stills")+1].validate_filename()+"/"
        DirAccess.make_dir_recursive_absolute(out)
    options=root.get_node("Options")
    options.storage="user://level-ui-%d.cfg"%OS.get_process_id()
    await title()
    await chapter()
    if FileAccess.file_exists(options.storage):DirAccess.remove_absolute(options.storage)
    options.storage=""
    await frames()
    print("LEVEL UI checks=",checks," failures=",failures)
    quit(1 if failures>0 else 0)
