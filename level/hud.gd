extends "res://ui/pause.gd"
## Campaign overlay. The level owns the entire inventory, mission and health.
## This layer displays snapshots and asks the level to perform actions.
signal use_medkit()
signal equip_requested(slot:int)

const Inventory:=preload("res://ui/inventory.gd")
const Readout:=preload("res://ui/readout.gd")
var inventory:Inventory
var readout:Readout
var display:Control
var prompt:Control
var objective:Label
var area:Label
var notice:Label
var outcome:Control
var _task:Control
var _message:Label
var _interact:Label
var _bag_key:Label
var _last_notice:Tween
var _last_task:Tween
var _location:=""
var _mission:=""
var _snapshot:Dictionary={}
var _hp:=100
var _maximum:=100
var _finished:=false


func _ready() -> void:
    super._ready()
    display=Control.new()
    display.name="Play"
    display.process_mode=Node.PROCESS_MODE_PAUSABLE
    display.mouse_filter=Control.MOUSE_FILTER_IGNORE
    display.theme=frame.theme
    add_child(display)
    P.full(display)
    readout=Readout.new()
    display.add_child(readout)
    _task=P.box(display,0,554,7)
    _task.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
    _task.offset_left=55
    _task.offset_top=43
    _task.offset_right=609
    _task_shade()
    area=P.label(_task,"",18,P.AMBER,P.MONO)
    objective=P.label(_task,"",22,P.IVORY,P.face(510))
    objective.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
    P.gap(_task,3)
    _bag_key=P.hotkey(_task,video.key_name(&"inventory"),"Инвентарь")
    _task.hide()
    prompt=CenterContainer.new()
    prompt.name="Prompt"
    display.add_child(prompt)
    _center(prompt,.635)
    var panel:=PanelContainer.new()
    panel.add_theme_stylebox_override(&"panel",P.panel(Color("080909bc"),14))
    prompt.add_child(panel)
    var row:=P.row(panel)
    row.custom_minimum_size.y=54
    _interact=P.hotkey(row,video.key_name(&"interact"))
    _message=P.label(row,"",22,P.IVORY)
    prompt.hide()
    notice=P.label(display,"",21,P.IVORY,P.face(500))
    notice.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
    _center(notice,.813)
    notice.hide()
    for control in display.find_children("*","Control",true,false):
        control.mouse_filter=Control.MOUSE_FILTER_IGNORE
        if control is Label:
            control.add_theme_constant_override(&"outline_size",4)
            control.add_theme_color_override(&"font_outline_color",Color(.0,.0,.0,.78))
    inventory=Inventory.new()
    inventory.chapter=get_parent().get_meta(&"chapter","01  /  ВОДООТЛИВ")
    inventory.name="Inventory"
    frame.add_child(inventory)
    inventory.hide()
    inventory.closed.connect(close)
    inventory.heal.connect(use_medkit.emit)
    inventory.equip.connect(equip_requested.emit)
    outcome=Control.new()
    outcome.name="Outcome"
    frame.add_child(outcome)
    P.full(outcome)
    outcome.hide()
    video.changed.connect(_change_keys)
    _refresh()


func _task_shade() -> void:
    # A ceiling lamp can cross the objective. Feather the shade into the
    # scene and let it disappear with the text, including wrapped missions.
    var shade:=GradientTexture2D.new()
    shade.width=192
    shade.height=80
    shade.fill=GradientTexture2D.FILL_RADIAL
    shade.fill_from=Vector2(.36,.29)
    shade.fill_to=Vector2(.99,.29)
    shade.gradient=Gradient.new()
    shade.gradient.colors=PackedColorArray([Color(.0,.0,.0,.67),Color(.0,.0,.0,.585),Color(.0,.0,.0,.0)])
    shade.gradient.offsets=PackedFloat32Array([.0,.563,1.])
    _task.draw.connect(func():
        var size:=Vector2(_task.size.x+234.,1.62*_task.size.y+134.)
        _task.draw_texture_rect(shade,Rect2(-_task.position,size),false)
    )


func _center(control:Control,fraction:float) -> void:
    control.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
    control.anchor_top=fraction
    control.anchor_bottom=fraction
    control.offset_left=-560
    control.offset_right=560
    control.offset_top=-34
    control.offset_bottom=34


func _change_keys(key:StringName) -> void:
    if key!=&"keys":return
    _bag_key.text=video.key_name(&"inventory")
    _interact.text=video.key_name(&"interact")
    _refresh()


func set_prompt(text:String) -> void:
    if _message.text==text:return
    _message.text=text
    prompt.visible=not text.is_empty()


func _flash(node:Control,previous:Tween,seconds:float) -> Tween:
    if previous and previous.is_valid():previous.kill()
    node.show()
    node.modulate.a=1.
    var tween:=display.create_tween()
    tween.tween_interval(seconds)
    tween.tween_property(node,"modulate:a",.0,.38)
    tween.tween_callback(node.hide)
    return tween


func toast(text:String) -> void:
    notice.text=text
    _last_notice=_flash(notice,_last_notice,2.4)


func set_area(text:String,announce:=true) -> void:
    if _location==text:return
    _location=text
    area.text=text.to_upper()
    if announce:_last_task=_flash(_task,_last_task,4.4)


func set_objective(text:String) -> void:
    if _mission==text:return
    _mission=text
    objective.text=text
    _last_task=_flash(_task,_last_task,7.)


func set_health(current:int,maximum:int) -> void:
    if current==_hp and maximum==_maximum:return
    _maximum=maxi(1,maximum)
    _hp=clampi(current,0,_maximum)
    _refresh()


func set_inventory(data:Dictionary) -> void:
    if _snapshot==data:return
    _snapshot=data.duplicate()
    _refresh()


func _refresh() -> void:
    readout.set_counts(_snapshot,_hp,_maximum,video)
    if inventory.visible:inventory.update_state(_snapshot,_hp,_maximum,_location,_mission)


func _input(event:InputEvent) -> void:
    if busy or (active and options.visible):
        super._input(event)
        return
    if _finished:
        if event.is_action_pressed("ui_cancel"):get_viewport().set_input_as_handled()
        return
    if event.is_action_pressed("inventory") and (not active or inventory.visible):
        get_viewport().set_input_as_handled()
        if active:close()
        elif not get_tree().paused:
            _freeze()
            _veil(true)
            actions.hide()
            inventory.show()
            _refresh()
            inventory.focus_first()
        return
    super._input(event)


func _freeze() -> void:
    display.hide()
    super._freeze()


func close() -> void:
    if _finished or not active or busy:return
    inventory.hide()
    super.close()
    display.show()


func finish(success:bool,stats:Dictionary) -> void:
    if _finished or busy:return
    _finished=true
    if not active:_freeze()
    actions.hide()
    inventory.hide()
    options.hide()
    _veil(true)
    outcome.show()
    var column:=P.column(outcome,860)
    P.label(column,inventory.chapter,21,P.AMBER,P.MONO)
    P.gap(column,14)
    var won:="ВЫ ВЫБРАЛИСЬ" if get_parent().has_meta(&"chapter") else "СМЕНА ОКОНЧЕНА"
    P.label(column,won if success else "ВЫ ПОГИБЛИ",66,P.IVORY,P.face(760))
    var cause:String=stats.get("cause","")
    if not success and not cause.is_empty():
        var why:=P.label(column,cause,23,P.MUTED)
        why.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
    P.gap(column,33)
    var seconds:=maxi(0,floori(stats.get("time",0.)))
    var elapsed:="%02d:%02d"%[floori(seconds/60.),seconds%60]
    var shots:int=stats.get("shots",0)
    var hits:int=stats.get("hits",0)
    var figures:=P.box(column,0,570)
    figures.size_flags_horizontal=Control.SIZE_SHRINK_BEGIN
    P.rule(figures)
    _stat(figures,"Время",elapsed)
    _stat(figures,"Попадания / выстрелы","%d / %d"%[hits,shots])
    _stat(figures,"Устранено",str(stats.get("kills",0)))
    _stat(figures,"Найдено предметов",str(stats.get("items",0)))
    if success:_stat(figures,"Здоровье",str(stats.get("health",_hp)))
    P.rule(figures)
    P.gap(column,35)
    var replay:=P.choice(column,"Again","Начать заново",_finish_session.bind(true))
    var home:=P.choice(column,"Home","В главное меню",_return_to_title)
    P.vertical([replay,home])
    if success:home.grab_focus()
    else:replay.grab_focus()


func _stat(parent:Control,name_:String,text:String) -> void:
    var row:=P.row(parent)
    row.custom_minimum_size.y=48
    P.label(row,name_,22,P.MUTED).size_flags_horizontal=Control.SIZE_EXPAND_FILL
    P.label(row,text,22,P.IVORY,P.MONO)
