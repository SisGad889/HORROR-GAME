extends SceneTree
## godot --headless --fixed-fps 60 --script tests/ward/upscaler.gd -- --test
## Exercise the same singleton boundary as the export, without rendering a frame.
const Menu:=preload("res://ui/menu.gd")
const Pref:=preload("res://ui/options.gd")
const SERVICE:=&"BasementDLSS"
var checks:=0
var failures:=0
var options:Pref
var menu:Menu


class Backend extends Object:
    var available:=true
    var reject:=false
    var mode:=0
    var output:=Vector2i.ZERO
    var resets:=0
    var requests:=0

    func is_available() -> bool:
        return available

    func get_status() -> String:
        return "Test size rejected" if reject else "Test runtime failure"

    func set_quality(value:int,size:Vector2i) -> float:
        requests+=1
        output=size
        mode=0 if reject else value
        return [1.,2./3.,.58,.5][mode]

    func reset_history() -> void:
        resets+=1


class ModernBackend extends Backend:
    var stabilized:=false
    var model:=0
    var at_quality:=Vector2i.ZERO

    func set_stabilization(value:bool) -> void:
        stabilized=value

    func set_transformer(value:int) -> void:
        model=value

    func set_quality(value:int,size:Vector2i) -> float:
        at_quality=Vector2i(int(stabilized),model)
        return super.set_quality(value,size)


func check(ok:bool,label:String) -> void:
    checks+=1
    if not ok:
        failures+=1
        print("FAIL ",label)


func action(key:StringName) -> void:
    for pressed in [true,false]:
        var event:=InputEventAction.new()
        event.action=key
        event.pressed=pressed
        root.push_input(event,true)
        await process_frame


func click(control:Control) -> void:
    var center:=control.get_global_rect().get_center()
    for pressed in [true,false]:
        var event:=InputEventMouseButton.new()
        event.button_index=MOUSE_BUTTON_LEFT
        event.position=center
        event.global_position=center
        event.pressed=pressed
        root.push_input(event,true)
        await process_frame


func ordinary() -> bool:
    return options.dlss==0 and root.scaling_3d_mode==Viewport.SCALING_3D_MODE_BILINEAR and \
        is_equal_approx(root.scaling_3d_scale,.83) and root.use_taa and \
        root.screen_space_aa==Viewport.SCREEN_SPACE_AA_DISABLED and not options.is_processing()


func inspect_layout() -> void:
    for size in [Vector2i(1280,720),Vector2i(2560,1080),Vector2i(1280,960)]:
        root.size=size
        for i in 3:await process_frame
        var sheet:=menu.options
        var visible:=root.get_visible_rect().grow(1.)
        var ok:=root.gui_get_focus_owner()!=null
        for c:Control in sheet.find_children("*","Control",true,false):
            if c.is_visible_in_tree() and not visible.encloses(c.get_global_rect()):ok=false
        var last:=.0
        for field:Control in sheet.records[0]:
            if not field.is_visible_in_tree():continue
            var rect:=field.get_global_rect()
            if rect.position.y<last:ok=false
            last=rect.end.y
        check(ok,"Video controls, focus and margins at %s"%size)


func exercise(backend:Backend) -> bool:
    root.size=Vector2i(1280,720)
    menu=Menu.new()
    root.add_child(menu)
    menu.setup(false)
    menu._settings()
    var sheet:=menu.options
    var fields:=sheet.fields
    options.change(&"scale_percent",83)
    check(fields.dlss.disabled and not fields.dlss_model.visible and ordinary(),"Stock engine defaults to TAA")
    options.change(&"dlss",1)
    check(ordinary(),"No FSR2 substitution without the singleton")
    Engine.register_singleton(SERVICE,backend)
    sheet.select(0)
    fields.dlss.grab_focus()
    await action(&"ui_right")
    check(backend.mode==1 and backend.output==root.size and backend.resets==1,"Quality and physical output")
    check(root.scaling_3d_mode==Viewport.SCALING_3D_MODE_FSR2 and is_equal_approx(root.scaling_3d_scale,2./3.)
        and not root.use_taa and root.screen_space_aa==Viewport.SCREEN_SPACE_AA_DISABLED,"DLSS owns scaling and AA")
    check(not fields.scale_percent.editable and fields.antialias.disabled and not fields.dlss_model.visible
        and fields.scale_percent.focus_mode==Control.FOCUS_NONE,"Older runtime only supports standard DLSS")
    await action(&"ui_down")
    check(fields.brightness.has_focus(),"Skip locked AA")
    fields.cap.grab_focus()
    await action(&"ui_down")
    check(fields.reflections.has_focus(),"Skip locked scale")
    fields.dlss.grab_focus()
    await action(&"ui_right")
    check(backend.mode==2 and is_equal_approx(root.scaling_3d_scale,.58),"Balanced")
    await action(&"ui_right")
    check(backend.mode==3 and is_equal_approx(root.scaling_3d_scale,.5),"Performance")
    var world:=WorldEnvironment.new()
    world.environment=Environment.new()
    var requests:=backend.requests
    var previous:=backend.resets
    options.bind_world(world)
    check(backend.resets==previous+1 and backend.requests==requests,"New world resets history without rebuilding DLSS")
    world.free()
    options.bind_world(null)
    previous=backend.resets
    await inspect_layout()
    check(backend.resets>previous and backend.output==root.size,"Resize reconfigures history")
    options.save()
    var ini:=ConfigFile.new()
    check(ini.load(options.storage)==OK and ini.get_value("video","dlss")==3 and
        ini.get_value("video","antialias")==3 and ini.get_value("video","scale_percent")==83,
        "Quality is persisted independently from manual preferences")
    await action(&"ui_right")
    check(backend.mode==0 and ordinary() and fields.scale_percent.editable and
        not fields.antialias.disabled and fields.scale_percent.value==83,"Off restores TAA and scale")
    options.restore()
    check(backend.mode==3 and options.dlss==3 and not fields.scale_percent.editable,"Reload saved mode")
    paused=true
    backend.reject=true
    root.size=Vector2i(1291,733)
    await process_frame
    check(ordinary() and not fields.dlss.disabled and options.dlss_issue!="","Rejected output allows retry")
    backend.reject=false
    root.size=Vector2i(1280,720)
    check(ordinary() and options.dlss_issue.is_empty(),"Resizing clears stale resolution hint without enabling DLSS")
    fields.dlss.grab_focus()
    await action(&"ui_right")
    check(backend.mode==1 and options.is_processing(),"Retry while paused")
    backend.available=false
    for i in 3:await process_frame
    check(ordinary() and fields.dlss.disabled and fields.antialias.has_focus(),
        "Runtime failure restores ordinary rendering and moves keyboard focus")
    paused=false
    backend.available=true
    sheet.select(0)
    options.change(&"dlss",1)
    Engine.unregister_singleton(SERVICE)
    for i in 3:await process_frame
    check(ordinary() and fields.dlss.disabled,"Native service disappearing cannot leave FSR2 running")
    Engine.register_singleton(SERVICE,backend)
    ini.set_value("video","dlss",99)
    check(ini.save(options.storage)==OK,"Save invalid test preset")
    options.restore()
    check(ordinary(),"Unknown preset is off")
    ini.erase_section_key("video","dlss")
    check(ini.save(options.storage)==OK,"Save old configuration")
    options.change(&"dlss",1)
    options.restore()
    check(ordinary() and backend.mode==0,"Legacy preferences default to off")
    root.scaling_3d_mode=Viewport.SCALING_3D_MODE_NEAREST
    options.change(&"dlss",2)
    options.change(&"dlss",0)
    check(root.scaling_3d_mode==Viewport.SCALING_3D_MODE_NEAREST,"Return the previously selected ordinary scaler")
    root.scaling_3d_mode=Viewport.SCALING_3D_MODE_BILINEAR
    options.change(&"dlss",1)
    options.reset()
    check(backend.mode==0 and options.dlss==0 and root.use_taa and
        root.screen_space_aa==Viewport.SCREEN_SPACE_AA_DISABLED and is_equal_approx(root.scaling_3d_scale,1.),
        "Reset returns default TAA and 100 percent")
    return true


func stabilization(backend:ModernBackend) -> bool:
    Engine.register_singleton(SERVICE,backend)
    var sheet:=menu.options
    var fields:=sheet.fields
    var ini:=ConfigFile.new()
    ini.set_value("video","antialias",1)
    ini.set_value("video","dlss",1)
    check(ini.save(options.storage)==OK,"Save previous version preferences")
    options.restore()
    sheet.select(0)
    check(backend.at_quality==Vector2i(1,0) and options.antialias==1 and not root.use_taa,
        "Enable post-DLSS stabilization before first quality request and retain existing FXAA")
    check(fields.dlss_model.visible and not fields.antialias.disabled and not fields.scale_percent.editable and
        "DLSS + TAA" in sheet.labels.antialias.text and "Авто" in sheet.labels.dlss_model.text,
        "Model and stabilization are exposed in separate rows")
    fields.dlss.grab_focus()
    await action(&"ui_down")
    check(fields.antialias.has_focus(),"AA row accepts gamepad focus")
    var requests:=backend.requests
    await action(&"ui_left")
    check(not backend.stabilized and not root.use_taa and fields.antialias.has_focus() and
        "TAA" not in sheet.labels.antialias.text,"DLSS without extra stabilization")
    await action(&"ui_down")
    check(fields.dlss_model.has_focus(),"Model row accepts gamepad focus")
    await action(&"ui_right")
    check(backend.model==1 and "M (DLSS 4.5)" in sheet.labels.dlss_model.text and
        "RTX" in sheet.hint.text,"Model M warning")
    await click(fields.dlss_model)
    check(backend.model==2 and "K (DLSS 4)" in sheet.labels.dlss_model.text and
        backend.requests==requests,"Model K via mouse without rebuilding resolution")
    await click(fields.antialias)
    check(backend.stabilized and options.antialias==1 and not root.use_taa,"Mouse toggles only DLSS AA")
    await inspect_layout()
    check(backend.at_quality==Vector2i(1,2),"Resize retains model K and stabilization")
    await click(fields.antialias)
    options.save()
    check(ini.load(options.storage)==OK and ini.get_value("video","dlss_model")==2 and
        ini.get_value("video","dlss_taa")==false and ini.get_value("video","antialias")==1,
        "Model and stabilization persist separately from FXAA")
    fields.dlss_model.grab_focus()
    options.change(&"dlss",0)
    check(backend.mode==0 and backend.at_quality==Vector2i.ZERO and not fields.dlss_model.visible and
        fields.dlss.has_focus() and root.screen_space_aa==Viewport.SCREEN_SPACE_AA_FXAA,
        "Off restores FXAA and moves focus off the hidden model")
    options.restore()
    check(backend.at_quality==Vector2i(0,2) and options.dlss==1,"Reload DLSS preferences")
    fields.dlss_model.grab_focus()
    backend.available=false
    for i in 3:await process_frame
    check(backend.mode==0 and not fields.dlss_model.visible and fields.antialias.has_focus() and
        root.screen_space_aa==Viewport.SCREEN_SPACE_AA_FXAA,"Loss of service restores original AA and focus")
    backend.available=true
    ini.set_value("video","dlss_model",42)
    ini.set_value("video","dlss_taa","bad")
    check(ini.save(options.storage)==OK,"Save malformed model preferences")
    options.restore()
    check(backend.at_quality==Vector2i(1,0),"Malformed preferences use auto and stabilization")
    options._exit_tree()
    check(backend.mode==0 and not backend.stabilized and not options.is_processing() and
        root.scaling_3d_mode==Viewport.SCALING_3D_MODE_BILINEAR,"Exit clears the native service")
    return true


func _initialize() -> void:
    await process_frame
    if DisplayServer.get_name()!="headless" or Engine.has_singleton(SERVICE) or not OS.get_cmdline_user_args().has("--test"):
        print("Use the stock engine with --headless and -- --test")
        quit(2)
        return
    options=root.get_node("Options")
    options.storage="user://ward-upscaler-%d.cfg"%OS.get_process_id()
    var backend:=Backend.new()
    check(await exercise(backend),"All cases finished")
    paused=false
    if Engine.has_singleton(SERVICE):Engine.unregister_singleton(SERVICE)
    backend.free()
    var modern:=ModernBackend.new()
    check(await stabilization(modern),"Stabilization cases finished")
    if Engine.has_singleton(SERVICE):Engine.unregister_singleton(SERVICE)
    modern.free()
    if menu:menu.free()
    if FileAccess.file_exists(options.storage):DirAccess.remove_absolute(options.storage)
    options.storage=""
    print("Upscaler checks ",checks-failures,"/",checks)
    quit(1 if failures else 0)
