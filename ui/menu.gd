extends CanvasLayer
## The same settings sheet is reached from the title, Gallery and chapter.
const P:=preload("res://ui/print.gd")
const Pref:=preload("res://ui/options.gd")
const Settings:=preload("res://ui/settings.gd")
const TITLE:="res://ui/Title.tscn"
const HOUSE:="res://level/house/House.tscn"
const CHAPTER:="res://level/Shift.tscn"
const GALLERY:="res://combat/Gallery.tscn"
var frame:Control
var actions:Control
var options:Settings
var settings:Button
var video:Pref
var veil:ColorRect
var busy:=false
var loading:ColorRect
var error:Label
var _title:=false


func setup(title:bool) -> void:
    _title=title
    process_mode=PROCESS_MODE_ALWAYS
    layer=32
    video=get_node("/root/Options")
    video.bind_world(get_parent().get_node_or_null("World"))
    frame=Control.new()
    frame.name="Menu"
    frame.theme=P.theme()
    add_child(frame)
    P.full(frame)
    veil=ColorRect.new()
    var filter:=ShaderMaterial.new()
    filter.shader=preload("res://ui/veil.gdshader")
    veil.material=filter
    frame.add_child(veil)
    P.full(veil)
    actions=Control.new()
    actions.name="Actions"
    frame.add_child(actions)
    P.full(actions)
    options=Settings.new()
    options.name="Settings"
    frame.add_child(options)
    options.hide()
    options.closed.connect(_back)
    _veil(false)
    error=P.label(frame,"",21,P.AMBER,P.MONO)
    error.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
    error.offset_top=-52
    error.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
    video.save_failed.connect(func():error.text="Не удалось сохранить настройки")
    loading=ColorRect.new()
    loading.color=Color("090a0a")
    loading.hide()
    frame.add_child(loading)
    P.full(loading)
    var wait:=P.column(loading,780)
    P.label(wait,"ПОДВАЛ",54,P.IVORY,P.face(790,2))
    P.gap(wait,12)
    var bar:=P.row(wait,18)
    P.rule(bar,P.AMBER,56,3).size_flags_vertical=Control.SIZE_SHRINK_CENTER
    P.label(bar,"ЗАГРУЗКА",19,P.AMBER,P.MONO)


func _veil(dense:bool) -> void:
    veil.visible=dense or not _title
    veil.material.set_shader_parameter("broad",dense)


func _settings() -> void:
    actions.hide()
    _veil(true)
    options.show()
    options.select()


func _back() -> void:
    video.save()
    options.hide()
    _veil(false)
    actions.show()
    settings.grab_focus()


func _input(event:InputEvent) -> void:
    if not visible:return
    if busy or (options.visible and options.consume(event)):
        get_viewport().set_input_as_handled()


func _loading() -> void:
    busy=true
    video.save()
    loading.show()
    get_viewport().gui_release_focus()


func _failure() -> void:
    busy=false
    loading.hide()
    error.text="Не удалось загрузить сцену"
    if settings.is_visible_in_tree():settings.grab_focus()


func _load_scene(path:String) -> void:
    if busy:return
    _loading()
    # Present the waiting frame before loading the native-backed scene on
    # the main thread. The mixer must finish before the room is replaced.
    var tree:=get_tree()
    if DisplayServer.get_name()!="headless":await RenderingServer.frame_post_draw
    else:await tree.process_frame
    await get_parent().drain()
    tree.auto_accept_quit=true
    if tree.change_scene_to_file(path)!=OK:
        tree.auto_accept_quit=false
        _failure()


func title_actions() -> void:
    setup(true)
    var column:=P.column(actions,600)
    var logo:=preload("res://ui/wordmark.gd").new()
    column.add_child(logo)
    P.gap(column,11)
    var chapter:=P.row(column,17)
    P.label(chapter,"ГЛАВА  02",20,P.AMBER,P.MONO)
    P.rule(chapter,P.LINE,52,2).size_flags_vertical=Control.SIZE_SHRINK_CENTER
    P.label(chapter,"ПОДЪЕЗД № 3",18,P.IVORY,P.face(570,4))
    P.gap(column,46)
    var start:=P.choice(column,"Begin","Начать",_load_scene.bind(HOUSE))
    var old:=P.choice(column,"Ward","Водоотлив",_load_scene.bind(CHAPTER))
    settings=P.choice(column,"Settings","Настройки",_settings)
    var range_button:=P.choice(column,"Gallery","Тренировочная галерея",_load_scene.bind(GALLERY))
    var leave:=P.choice(column,"Quit","Выход",quit)
    P.vertical([start,old,settings,range_button,leave])
    start.grab_focus()


func quit() -> void:
    if busy:return
    busy=true
    video.save()
    if _title:await get_parent().drain()
    get_tree().quit()
