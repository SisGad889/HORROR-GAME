extends "res://ui/menu.gd"
## Shared by Gallery and the campaign. Interface replaces the inherited
## Pause layer whenever a chapter supplies a HUD.
signal replay_requested()
const TEST_PATH:=Pref.TEST_PATH
var resume:Button
var restart:Button
var cap:HSlider
var scale_slider:HSlider
var active:=false
var previous_mode:=Input.MOUSE_MODE_CAPTURED
var previous_mute:=false
var _enabled:=false
var _campaign:=false


func _ready() -> void:
    var owner_ui:=get_parent().get_node_or_null("Interface")
    _campaign=owner_ui==self
    var args:=OS.get_cmdline_user_args()
    var automated:=args.has("--test") or DisplayServer.get_name()=="headless"
    if (owner_ui and not _campaign) or (not _campaign and automated and not args.has("--ui-test")):
        hide()
        set_process_input(false)
        return
    _enabled=true
    setup(false)
    cap=options.fields.cap
    scale_slider=options.fields.scale_percent
    var column:=P.column(actions,620)
    var chapter:String=get_parent().get_meta(&"chapter","01  /  ВОДООТЛИВ") if _campaign else "ТРЕНИРОВОЧНАЯ ГАЛЕРЕЯ"
    P.label(column,chapter,20,P.AMBER,P.MONO)
    P.gap(column,11)
    P.label(column,"ПАУЗА",77,P.IVORY,P.face(780,1))
    P.gap(column,47)
    resume=P.choice(column,"Resume","Продолжить",close)
    restart=P.choice(column,"Replay","Начать заново",_finish_session.bind(true))
    settings=P.choice(column,"Graphics","Настройки",_settings)
    var front:=P.choice(column,"Title","В главное меню",_return_to_title)
    var leave:=P.choice(column,"Exit","Выйти из игры",_finish_session.bind(false))
    P.vertical([resume,restart,settings,front,leave])
    P.gap(column,39)
    P.hotkey(column,"Esc","Продолжить")
    visible=_campaign
    frame.hide()
    if not automated:get_window().focus_exited.connect(_focus_lost)


func _focus_lost() -> void:
    if active or busy or not is_inside_tree():return
    await get_tree().process_frame
    if is_inside_tree() and not busy and not active and get_tree().current_scene and not get_window().has_focus():
        open()


func _input(event:InputEvent) -> void:
    if not _enabled:return
    if busy:
        get_viewport().set_input_as_handled()
        return
    if active and options.visible:
        super._input(event)
        return
    if event.is_action_pressed("ui_cancel"):
        get_viewport().set_input_as_handled()
        if active:close()
        else:open()


func _freeze() -> void:
    active=true
    previous_mode=Input.mouse_mode
    previous_mute=AudioServer.is_bus_mute(0)
    AudioServer.set_bus_mute(0,true)
    get_tree().paused=true
    Input.mouse_mode=Input.MOUSE_MODE_VISIBLE
    show()
    frame.show()


func open() -> void:
    if not _enabled or busy or active or get_tree().paused:return
    _freeze()
    options.hide()
    actions.show()
    _veil(false)
    resume.grab_focus()


func close() -> void:
    if not active or busy:return
    video.save()
    frame.hide()
    visible=_campaign
    Input.mouse_mode=previous_mode
    _unfreeze()


func _unfreeze() -> void:
    if not active:return
    active=false
    get_tree().paused=false
    AudioServer.set_bus_mute(0,previous_mute)


func _return_to_title() -> void:
    await _leave(false,true)


func _finish_session(replay:bool) -> void:
    if replay and replay_requested.has_connections():
        frame.hide()
        Input.mouse_mode=previous_mode
        _unfreeze()
        replay_requested.emit()
    else:await _leave(replay,false)


func _leave(replay:bool,title:bool) -> void:
    if busy or not active:return
    _loading()
    var sound:=get_parent().get_node_or_null("Acoustics")
    if sound and sound.active_audio:await sound.stop_and_drain()
    var tree:=get_tree()
    if not replay and not title:
        tree.quit()
        return
    _unfreeze()
    var result:=tree.reload_current_scene() if replay else tree.change_scene_to_file(TITLE)
    if result!=OK:
        _failure()
        _freeze()


func _exit_tree() -> void:
    if not _enabled:return
    video.save()
    _unfreeze()
