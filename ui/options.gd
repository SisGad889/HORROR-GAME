extends "res://ui/video.gd"
## One input map drives gameplay, the inventory and key prompts. Mouse buttons
## are negative codes. All keyboard bindings use physical keys on any layout.
signal changed(key:StringName)
signal save_failed()

const CONFIG:="user://graphics.cfg"
const TEST_PATH:="user://pause-test.cfg"
const GAME:={
    "fov":[48.,86.,.5], "sensitivity":[.0004,.005,.00005], "invert_y":[],
    "tremor_scale":[0.,1.,.01], "crosshair":[],
}
const GROUPS:={
    "master":[&"Master"], "ambience":[&"Ambience"], "player":[&"Player"],
    "creature":[&"Foley",&"Chest",&"Throat"], "weapon":[&"Muzzle",&"Tissue"],
    "objects":[&"Objects",&"Rubble"]
}
const KEYS:={
    "forward":KEY_W, "back":KEY_S, "left":KEY_A, "right":KEY_D,
    "sprint":KEY_SHIFT, "crouch":KEY_CTRL, "interact":KEY_E, "flashlight":KEY_F,
    "inventory":KEY_TAB, "medkit":KEY_H, "fire":-MOUSE_BUTTON_LEFT, "aim":-MOUSE_BUTTON_RIGHT,
    "reload":KEY_R, "grip":KEY_Q, "inspect":KEY_X,
    "weapon_1":KEY_1, "weapon_2":KEY_2, "weapon_3":KEY_3,
}
const MOUSE:={
    MOUSE_BUTTON_LEFT:"ЛКМ", MOUSE_BUTTON_RIGHT:"ПКМ", MOUSE_BUTTON_MIDDLE:"СКМ",
    MOUSE_BUTTON_XBUTTON1:"Мышь 4", MOUSE_BUTTON_XBUTTON2:"Мышь 5",
}
var bindings:=KEYS.duplicate()
var fov:=58.5
var sensitivity:=.00195
var invert_y:=false
var tremor_scale:=1.
var crosshair:=false
var master:=100
var ambience:=100
var player:=100
var creature:=100
var weapon:=100
var objects:=100
var storage:=CONFIG
var _mix:={}
var _defaults:={}
var _saving:=Timer.new()
var _dirty:=false


func _ready() -> void:
    process_mode=Node.PROCESS_MODE_ALWAYS
    set_process(false)
    get_window().size_changed.connect(_output_resized)
    for key in VIEW.keys()+GAME.keys()+GROUPS.keys():_defaults[key]=get(key)
    for i in AudioServer.bus_count:_mix[i]=AudioServer.get_bus_volume_db(i)
    _saving.one_shot=true
    _saving.wait_time=.3
    add_child(_saving)
    _saving.timeout.connect(save)
    var args:=OS.get_cmdline_user_args()
    if args.has("--test") or DisplayServer.get_name()=="headless":
        storage=TEST_PATH if args.has("--ui-test") else ""
        _install_keys()
        return
    restore()


func _output_resized() -> void:
    if dlss and _dlss_size!=get_window().size:_refresh_dlss()
    elif not dlss and dlss_issue and dlss_available():
        dlss_issue=""
        changed.emit(&"dlss")


func _process(_delta:float) -> void:
    # Only scheduled while DLSS is active. NGX may fail on a later frame.
    if not dlss_available():_refresh_dlss()


func _refresh_dlss() -> void:
    _apply_resolution()
    if dlss:changed.emit(&"dlss")
    else:_notify(&"dlss")


func _exit_tree() -> void:
    save()
    if _dlss_mode:_restore_resolution(_dlss_service())


func _section(key:StringName) -> String:
    if key in VIEW:return "video"
    return "sound" if key in GROUPS else "game"


func limits(key:StringName) -> Array:
    if key in VIEW:return VIEW[key]
    return GAME.get(key,[0,100,1])


func _valid(key:StringName,value:Variant) -> Variant:
    var normal:Variant=_defaults[key]
    if typeof(value)!=typeof(normal):return normal
    if value is bool:return value
    var bounds:=limits(key)
    if key in [&"dlss",&"dlss_model"] and (value<bounds[0] or value>bounds[1]):return normal
    if value is int:return clampi(value,bounds[0],bounds[1])
    if not is_finite(value):return normal
    return clampf(value,bounds[0],bounds[1])


func restore() -> void:
    var ini:=ConfigFile.new()
    var path:=storage
    if path==CONFIG and not FileAccess.file_exists(path):
        # The public prototype had a longer application name.
        var parent:=OS.get_user_data_dir().get_base_dir()
        path=parent.path_join("Подвал — испытание ползуна/graphics.cfg")
    if not path.is_empty() and FileAccess.file_exists(path) and ini.load(path)==OK:
        for key in _defaults:set(key,_valid(key,ini.get_value(_section(key),key,_defaults[key])))
        if not ini.has_section_key("video","fog_quality") and ini.get_value("video","fog",true)==false:
            fog_quality=0
        if not ini.has_section_key("video","screen") and ini.get_value("video","fullscreen",false)==true:
            screen=2
        # Resolve one binding at a time so a damaged entry cannot orphan an action.
        for key in KEYS:
            var code:Variant=ini.get_value("keys",key,0)
            if code is int and can_bind(code):_assign(key,code)
    _install_keys()
    _apply_audio()
    apply_video()
    changed.emit(&"dlss")


func save() -> void:
    if not _dirty or storage.is_empty():return
    var ini:=ConfigFile.new()
    for key in _defaults:ini.set_value(_section(key),key,get(key))
    ini.set_value("video","fog",fog_quality>0)
    ini.set_value("video","fullscreen",screen==2)
    for action in bindings:ini.set_value("keys",action,bindings[action])
    if ini.save(storage)==OK:
        _dirty=false
    else:save_failed.emit()


func _notify(key:StringName) -> void:
    changed.emit(key)
    if storage.is_empty():return
    _dirty=true
    _saving.start()


func change(key:StringName,value:Variant) -> void:
    if not _defaults.has(key):return
    var correct:Variant=_valid(key,value)
    if get(key)==correct:return
    set(key,correct)
    if key in VIEW:apply_video(key)
    if key in GROUPS:_apply_audio()
    _notify(key)


func reset() -> void:
    for key in _defaults:change(key,_defaults[key])
    bindings=KEYS.duplicate()
    _install_keys()
    _notify(&"keys")


func _apply_audio() -> void:
    # Preserve the authored balance and the shared vault reverb. Child
    # channels such as Steel and Water already pass through Objects.
    for category in GROUPS:
        var level:float=get(category)*.01
        var gain:=linear_to_db(level) if level>0. else -100.
        for channel in GROUPS[category]:
            var index:=AudioServer.get_bus_index(channel)
            if index>=0:AudioServer.set_bus_volume_db(index,_mix[index]+gain)


func _install_keys() -> void:
    for action in bindings:
        var code:int=bindings[action]
        if not InputMap.has_action(action):
            InputMap.add_action(action)
        else:
            InputMap.action_erase_events(action)
        if code<0:
            var mouse:=InputEventMouseButton.new()
            mouse.button_index=-code as MouseButton
            InputMap.action_add_event(action,mouse)
        else:
            var key:=InputEventKey.new()
            key.physical_keycode=code as Key
            InputMap.action_add_event(action,key)


func key_name(action:StringName) -> String:
    var code:int=bindings.get(action,0)
    if code<0:return MOUSE.get(-code,"")
    var label:=OS.get_keycode_string(code as Key)
    return {"Space":"Пробел","Shift":"Shift","Control":"Ctrl"}.get(label,label)


func can_bind(code:int) -> bool:
    if code<0:return MOUSE.has(-code)
    return code>0 and code<KEY_UNKNOWN and code not in [KEY_ESCAPE,KEY_F3,KEY_F4] and not OS.get_keycode_string(code as Key).is_empty()


func _assign(action:StringName,code:int) -> void:
    var previous:Variant=bindings.find_key(code)
    if previous!=null:bindings[previous]=bindings[action]
    bindings[action]=code


func rebind(action:StringName,code:int) -> bool:
    if not bindings.has(action) or not can_bind(code):return false
    _assign(action,code)
    _install_keys()
    _notify(&"keys")
    return true
