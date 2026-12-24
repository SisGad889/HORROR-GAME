extends Control
signal closed()
const P:=preload("res://ui/print.gd")
const Pref:=preload("res://ui/options.gd")
const TABS:=["Графика","Звук","Игра","Управление"]
const CAPTIONS:={
    "cap":"Лимит FPS", "scale_percent":"Масштаб рендера", "reflections":"Отражения (SSR)",
    "fog_quality":"Объёмный туман", "shadows":"Тени", "dlss":"DLSS Super Resolution",
    "antialias":"Сглаживание", "dlss_model":"Модель DLSS",
    "brightness":"Яркость", "sync":"Вертикальная синхронизация", "screen":"Режим экрана",
    "master":"Общая громкость", "ambience":"Фон", "player":"Игрок", "creature":"Существо",
    "weapon":"Оружие и попадания", "objects":"Предметы и вода", "fov":"Поле зрения",
    "sensitivity":"Чувствительность мыши", "invert_y":"Инверсия мыши по вертикали",
    "tremor_scale":"Тряска камеры", "crosshair":"Точка прицеливания",
}
const VALUES:={
    "fog_quality":["Выкл","Низкий","Средний","Высокий"],
    "shadows":["Низкие","Средние","Высокие"],
    "dlss":["Выкл","Качество","Баланс","Производительность"],
    "dlss_model":["Авто NVIDIA","M (DLSS 4.5)","K (DLSS 4)"],
    "antialias":["Выкл","FXAA","SMAA","TAA"],
    "screen":["В окне","Окно без рамки","Полный экран"],
}
const ACTIONS:={
    "forward":"Вперёд", "back":"Назад", "left":"Влево", "right":"Вправо", "sprint":"Бег",
    "crouch":"Красться", "interact":"Взаимодействие", "flashlight":"Фонарь", "inventory":"Инвентарь",
    "medkit":"Аптечка", "fire":"Огонь", "aim":"Прицел", "reload":"Перезарядка", "grip":"Сменить хват",
    "inspect":"Осмотреть оружие", "weapon_1":"Пистолет", "weapon_2":"Револьвер / нож", "weapon_3":"Револьвер"
}
const HEIGHT:=53
const VIDEO_HEIGHT:=43
var tabs:Array[Button]=[]
var pages:Array[Control]=[]
var fields:Dictionary={}
var labels:Dictionary={}
var records:Array[Array]=[]
var current:=0
var listening:StringName
var back:Button
var reset:Button
var hint:Label
var sheet:Control
var question:Control
var message:Label
var confirm:Button
var cancel:Button
var previous:Control
var pending:Callable
var _source:Pref


func _ready() -> void:
    _source=get_node("/root/Options")
    P.full(self)
    sheet=P.column(self,970)
    var head:=P.row(sheet)
    P.label(head,"НАСТРОЙКИ",54,P.IVORY,P.face(740,1)).size_flags_horizontal=SIZE_EXPAND_FILL
    P.hotkey(head,"Q / E","Разделы")
    P.gap(sheet,26)
    var nav:=P.row(sheet,0)
    for i in TABS.size():
        var tab:=P.button(nav,"Tab%d"%i,TABS[i],select.bind(i),52)
        tab.alignment=HORIZONTAL_ALIGNMENT_CENTER
        tab.size_flags_horizontal=SIZE_EXPAND_FILL
        tab.add_theme_font_override(&"font",P.face(560))
        tabs.append(tab)
    P.rule(sheet)
    P.gap(sheet,14)
    for entries in [Pref.VIEW,Pref.GROUPS,Pref.GAME,Pref.KEYS]:
        var page:=P.box(sheet,9*HEIGHT)
        pages.append(page)
        var controls:=[]
        if entries==Pref.KEYS:
            _keyboard(page,controls)
        else:
            for key in entries:
                # The AA row switches between the native and DLSS preferences.
                if key==&"dlss_taa":continue
                if key in VALUES or _source.get(key) is bool:
                    _cycle(page,key)
                else:
                    _slider(page,key)
                controls.append(fields[key])
        records.append(controls)
    P.gap(sheet,12)
    P.rule(sheet)
    P.gap(sheet,12)
    var foot:=P.row(sheet)
    back=P.button(foot,"Back","Назад",closed.emit,51)
    P.gap(foot).size_flags_horizontal=SIZE_EXPAND_FILL
    reset=P.button(foot,"Reset","Сбросить настройки",_reset_question,51)
    P.gap(sheet,15)
    hint=P.label(sheet,"",19,P.MUTED,P.MONO)
    _dialog()
    _source.changed.connect(_update)
    _source.save_failed.connect(func():hint.text="Не удалось сохранить настройки")
    for key in labels:_update(key)
    _update(&"keys")


func _keyboard(page:Control,controls:Array) -> void:
    var columns:=P.row(page,38)
    var a:=P.box(columns)
    var b:=P.box(columns)
    a.size_flags_horizontal=SIZE_EXPAND_FILL
    b.size_flags_horizontal=SIZE_EXPAND_FILL
    for action in ACTIONS:
        var parent:=a if controls.size()<9 else b
        var item:=P.button(parent,action,ACTIONS[action],_listen.bind(action),HEIGHT)
        item.add_theme_font_size_override(&"font_size",21)
        fields[action]=item
        _value(item,action)
        controls.append(item)
    for i in controls.size():
        var side:Control=controls[(i+9)%18]
        controls[i].focus_neighbor_left=side.get_path()
        controls[i].focus_neighbor_right=side.get_path()


func _cycle(page:Control,key:StringName) -> void:
    var item:=P.button(page,key,CAPTIONS[key],_increment.bind(key,1),VIDEO_HEIGHT if key in Pref.VIEW else HEIGHT)
    fields[key]=item
    _value(item,key)


func _value(item:Button,key:StringName) -> void:
    var display:=P.label(item,"",21,P.AMBER,P.MONO)
    P.full(display)
    display.offset_right=-18
    display.horizontal_alignment=HORIZONTAL_ALIGNMENT_RIGHT
    labels[key]=display


func _bar(tint:Color) -> StyleBoxFlat:
    var bar:=P.panel(tint)
    bar.content_margin_top=3
    bar.content_margin_bottom=3
    return bar


func _slider(page:Control,key:StringName) -> void:
    var row:=PanelContainer.new()
    var plain:=P.panel(Color.TRANSPARENT,16)
    row.add_theme_stylebox_override(&"panel",plain)
    page.add_child(row)
    var inside:=P.row(row)
    inside.custom_minimum_size.y=VIDEO_HEIGHT if key in Pref.VIEW else HEIGHT
    var caption:=P.label(inside,CAPTIONS[key])
    caption.custom_minimum_size.x=381
    var slider:=HSlider.new()
    slider.name=key
    inside.add_child(slider)
    slider.size_flags_horizontal=SIZE_EXPAND_FILL
    slider.size_flags_vertical=SIZE_SHRINK_CENTER
    slider.custom_minimum_size.y=36
    slider.focus_mode=FOCUS_ALL
    slider.mouse_default_cursor_shape=CURSOR_POINTING_HAND
    var bounds:=_source.limits(key)
    slider.min_value=bounds[0]
    slider.max_value=bounds[1]
    slider.step=bounds[2]
    slider.value=_source.get(key)
    slider.add_theme_stylebox_override(&"focus",StyleBoxEmpty.new())
    slider.add_theme_stylebox_override(&"slider",_bar(Color("535658")))
    slider.add_theme_stylebox_override(&"grabber_area",_bar(P.AMBER))
    slider.add_theme_stylebox_override(&"grabber_area_highlight",_bar(P.HOT))
    for state in [&"grabber",&"grabber_highlight"]:
        var grip:=Image.create_empty(10,23,false,Image.FORMAT_RGBA8)
        grip.fill(P.AMBER if state==&"grabber" else P.IVORY)
        slider.add_theme_icon_override(state,ImageTexture.create_from_image(grip))
    slider.add_theme_icon_override(&"grabber_disabled",slider.get_theme_icon(&"grabber"))
    var highlight:=P.panel(P.GLOW,16,P.AMBER)
    P.hover(slider)
    slider.focus_entered.connect(row.add_theme_stylebox_override.bind(&"panel",highlight))
    slider.focus_exited.connect(row.add_theme_stylebox_override.bind(&"panel",plain))
    slider.value_changed.connect(func(value:float):
        if _source.get(key) is int:_source.change(key,roundi(value))
        else:_source.change(key,value)
    )
    var readout:=P.label(inside,"",21,P.AMBER,P.MONO)
    readout.custom_minimum_size.x=159
    readout.horizontal_alignment=HORIZONTAL_ALIGNMENT_RIGHT
    labels[key]=readout
    fields[key]=slider


func _increment(key:StringName,delta:int) -> void:
    if fields[key].disabled:return
    if key==&"antialias" and _source.dlss:
        _source.change(&"dlss_taa",not _source.dlss_taa)
    elif key in VALUES:
        _source.change(key,posmod(int(_source.get(key))+delta,VALUES[key].size()))
    else:
        _source.change(key,not _source.get(key))


func _upscaler() -> void:
    var available:=_source.dlss_available()
    var active:=available and _source.dlss!=0
    var mode:Button=fields.dlss
    var aa:Button=fields.antialias
    var model:Button=fields.dlss_model
    var scale:HSlider=fields.scale_percent
    var owner:=get_viewport().gui_get_focus_owner()
    mode.disabled=not available
    aa.disabled=active and not _source.dlss_supports(&"set_stabilization")
    model.visible=active and _source.dlss_supports(&"set_transformer")
    model.disabled=not model.visible
    for button:Button in [mode,aa,model]:
        button.focus_mode=FOCUS_NONE if button.disabled else FOCUS_ALL
        button.mouse_default_cursor_shape=CURSOR_ARROW if button.disabled else CURSOR_POINTING_HAND
        labels[button.name].add_theme_color_override(&"font_color",P.MUTED if button.disabled else P.AMBER)
    mode.tooltip_text="" if available else "В этой конфигурации DLSS недоступен."
    aa.tooltip_text="Дополнительное сглаживание уменьшает рябь в движении." if active and not aa.disabled else ""
    labels.dlss.text="‹  %s  ›"%VALUES.dlss[_source.dlss] if available else "Недоступно"
    labels.dlss_model.text="‹  %s  ›"%VALUES.dlss_model[_source.dlss_model]
    var smoothing:String=VALUES.antialias[_source.antialias]
    if active:smoothing="DLSS + TAA" if _source.dlss_taa and not aa.disabled else "DLSS"
    labels.antialias.text=smoothing if aa.disabled else "‹  %s  ›"%smoothing
    scale.editable=not active
    scale.focus_mode=FOCUS_NONE if active else FOCUS_ALL
    scale.mouse_filter=MOUSE_FILTER_IGNORE if active else MOUSE_FILTER_STOP
    scale.get_parent().modulate.a=.6 if active else 1.
    var percent:=roundi(_source.get_viewport().scaling_3d_scale*100.) if active else _source.scale_percent
    scale.set_value_no_signal(percent)
    labels.scale_percent.text="%d %%"%percent
    if current==0:
        _navigation()
        _guide()
        if active and (owner==scale or (owner==aa and aa.disabled)):mode.grab_focus()
        elif owner==model and model.disabled:
            if available:mode.grab_focus()
            else:aa.grab_focus()
        elif not available and owner==mode:aa.grab_focus()


func _update(key:StringName) -> void:
    if key==&"keys":
        for action in ACTIONS:
            var button:Button=fields[action]
            button.text=ACTIONS[action]
            labels[action].text=_source.key_name(action)
        return
    if key in [&"dlss",&"dlss_taa",&"dlss_model"]:
        _upscaler()
        return
    if _source.dlss and key in [&"scale_percent",&"antialias"]:return
    if key not in CAPTIONS:return
    var number:Variant=_source.get(key)
    var readout:Label=labels[key]
    if key in VALUES:
        readout.text="‹  %s  ›"%VALUES[key][number]
    elif number is bool:
        readout.text="Вкл" if number else "Выкл"
        readout.add_theme_color_override(&"font_color",P.AMBER if number else P.MUTED)
    else:
        fields[key].set_value_no_signal(number)
        match key:
            &"cap":readout.text="Без лимита" if number==Pref.UNLIMITED else "%d FPS"%number
            &"fov":readout.text=("%.1f°"%number).replace(".",",")
            &"sensitivity":readout.text=("%.2f×"%(number/.00195)).replace(".",",")
            &"tremor_scale":readout.text="%d %%"%roundi(number*100.)
            _:readout.text="%d %%"%number


func select(index:int=0) -> void:
    current=posmod(index,TABS.size())
    for i in pages.size():
        pages[i].visible=i==current
        var selected:=P.panel(Color.TRANSPARENT,16)
        selected.border_width_bottom=3 if i==current else 0
        selected.border_color=P.AMBER
        tabs[i].add_theme_stylebox_override(&"normal",selected)
        tabs[i].add_theme_color_override(&"font_color",P.AMBER if i==current else P.MUTED)
        tabs[i].focus_neighbor_left=tabs[i-1].get_path()
        tabs[i].focus_neighbor_right=tabs[(i+1)%tabs.size()].get_path()
        tabs[i].focus_neighbor_bottom=records[current][0].get_path()
        tabs[i].focus_neighbor_top=back.get_path()
    if current==0:_upscaler()
    else:
        _navigation()
        _guide()
    records[current][0].grab_focus()


func _navigation() -> void:
    var actions:=records[current].filter(func(c:Control):return c.focus_mode!=FOCUS_NONE)
    P.vertical(actions+[back,reset])
    actions[0].focus_neighbor_top=tabs[current].get_path()
    if current==3:
        actions[9].focus_neighbor_top=tabs[current].get_path()
        actions[8].focus_neighbor_bottom=back.get_path()
    reset.focus_neighbor_top=actions[-1].get_path()
    reset.focus_neighbor_bottom=tabs[current].get_path()
    back.focus_neighbor_bottom=tabs[current].get_path()


func _guide() -> void:
    hint.text=[
        "← →  Изменить      Home / End  Пределы      Esc  Назад",
        "← →  Громкость      Home  Отключить звук      Esc  Назад",
        "← →  Изменить      Esc  Назад",
        "Enter  Назначить клавишу или кнопку мыши      Esc  Назад"
    ][current]
    if current==0:
        if _source.dlss_issue:hint.text=_source.dlss_issue
        elif fields.dlss_model.visible:hint.text="На старых RTX модель M может снизить FPS.      ← →  Изменить      Esc  Назад"
        elif _source.dlss:hint.text="DLSS задаёт масштаб.      ← →  Изменить      Esc  Назад"


func _dialog() -> void:
    question=P.column(self,860)
    P.label(question,"ПОДТВЕРЖДЕНИЕ",21,P.AMBER,P.MONO)
    P.gap(question,24)
    message=P.label(question,"",36,P.IVORY,P.face(560))
    message.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
    P.gap(question,43)
    confirm=P.choice(question,"Confirm","Подтвердить",_accept)
    cancel=P.choice(question,"Cancel","Отмена",_dismiss)
    P.vertical([confirm,cancel])
    question.hide()


func _ask(title:String,ok:String,callback:Callable) -> void:
    pending=callback
    previous=get_viewport().gui_get_focus_owner()
    message.text=title
    confirm.text=ok
    sheet.hide()
    question.show()
    cancel.grab_focus()


func _accept() -> void:
    var callback:=pending
    _dismiss()
    callback.call()


func _dismiss() -> void:
    pending=Callable()
    question.hide()
    sheet.show()
    if previous:previous.grab_focus()


func _reset_question() -> void:
    _ask("Вернуть исходные настройки и раскладку клавиш?","Сбросить всё",_source.reset)


func _listen(action:StringName) -> void:
    listening=action
    labels[action].text="…"
    hint.text="Нажмите новую клавишу или кнопку мыши.    Esc  Отмена"


func _capture(event:InputEvent) -> void:
    var code:=0
    if event.is_action_pressed("ui_cancel"):
        listening=&""
        _guide()
        _update(&"keys")
        return
    if event is InputEventKey and event.pressed and not event.echo:
        code=event.physical_keycode if event.physical_keycode else event.keycode
    elif event is InputEventMouseButton and event.pressed:
        code=-event.button_index
    else:return
    if not _source.can_bind(code):
        hint.text="Клавиша занята системой. Нажмите другую или Esc для отмены."
        return
    var active:=listening
    listening=&""
    _guide()
    _update(&"keys")
    var other:Variant=_source.bindings.find_key(code)
    if other!=null and other!=active:
        _ask("Поменять клавиши действий «%s» и «%s» местами?"%[ACTIONS[other],ACTIONS[active]],
            "Поменять местами",_source.rebind.bind(active,code))
    else:_source.rebind(active,code)


func consume(event:InputEvent) -> bool:
    if not listening.is_empty():
        _capture(event)
        return true
    if event.is_action_pressed("ui_cancel"):
        if question.visible:_dismiss()
        else:closed.emit()
        return true
    if question.visible:return false
    var owner:=get_viewport().gui_get_focus_owner()
    if event is InputEventKey and event.pressed:
        var code:int=event.physical_keycode if event.physical_keycode else event.keycode
        if not event.echo and code in [KEY_Q,KEY_E,KEY_PAGEUP,KEY_PAGEDOWN]:
            select(current+(-1 if code in [KEY_Q,KEY_PAGEUP] else 1))
            return true
        if owner is HSlider and owner.editable and code in [KEY_HOME,KEY_END]:
            owner.value=owner.min_value if code==KEY_HOME else owner.max_value
            return true
    if owner is Button and owner.name in CAPTIONS:
        var direction:=int(event.is_action_pressed("ui_right",true))-int(event.is_action_pressed("ui_left",true))
        if direction!=0:
            _increment(owner.name,direction)
            return true
    return false
