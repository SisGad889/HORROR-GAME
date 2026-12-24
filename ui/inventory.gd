extends Control
signal closed()
signal equip(slot:int)
signal heal()
const P:=preload("res://ui/print.gd")
const Preview:=preload("res://ui/preview.gd")
var medkit:Button
var back:Button
var area:Label
var objective:Label
var health:Label
var credentials:Label
var fuses:Label
var buttons:Dictionary={}
var status:Dictionary={}
var rounds:Dictionary={}
var models:Dictionary={}
var chapter:="01  /  ВОДООТЛИВ"
var current:=-1


func _ready() -> void:
    P.full(self)
    var body:=P.column(self,1130)
    var header:=P.row(body)
    P.label(header,"ИНВЕНТАРЬ",56,P.IVORY,P.face(750,1)).size_flags_horizontal=SIZE_EXPAND_FILL
    P.label(header,chapter,20,P.AMBER,P.MONO)
    P.gap(body,23)
    P.rule(body)
    P.gap(body,29)
    var columns:=P.row(body,70)
    var left:=P.box(columns,492,468)
    left.size_flags_horizontal=SIZE_EXPAND_FILL
    area=P.label(left,"",21,P.AMBER,P.MONO)
    area.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
    P.gap(left,9)
    objective=P.label(left,"",27,P.IVORY,P.face(500))
    objective.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
    objective.size_flags_vertical=SIZE_EXPAND_FILL
    objective.vertical_alignment=VERTICAL_ALIGNMENT_TOP
    P.gap(left,20)
    health=_item(left,"Здоровье")
    P.gap(left,10)
    medkit=P.button(left,"UseMedkit","",heal.emit,60)
    P.gap(left,26)
    P.rule(left)
    P.gap(left,16)
    credentials=_item(left,"Вентиль" if chapter.begins_with("02") else "Пропуск")
    fuses=_item(left,"Короткие пути" if chapter.begins_with("02") else "Предохранители")
    var right:=P.box(columns,0,582)
    P.label(right,"ОРУЖИЕ",21,P.AMBER,P.MONO)
    P.gap(right,9)
    _weapon(right,0,"Пистолет")
    P.rule(right)
    _weapon(right,2,"Револьвер")
    P.gap(body,21)
    P.rule(body)
    P.gap(body,14)
    var row:=P.row(body,24)
    back=P.button(row,"Close","Закрыть",closed.emit,55)
    P.gap(row).size_flags_horizontal=SIZE_EXPAND_FILL
    P.hotkey(row,"Enter","Выбрать")
    P.hotkey(row,"Esc","К игре")


func _item(parent:Control,text:String) -> Label:
    var entry:=P.row(parent)
    entry.custom_minimum_size.y=55
    P.label(entry,text,23,P.MUTED).size_flags_horizontal=SIZE_EXPAND_FILL
    return P.label(entry,"",23,P.IVORY,P.MONO)


func _weapon(parent:Control,slot:int,title:String) -> void:
    var item:=P.button(parent,"Slot%d"%slot,"",equip.emit.bind(slot),223)
    buttons[slot]=item
    var row:=P.row(item,28)
    P.full(row)
    row.offset_left=21
    row.offset_right=-12
    row.mouse_filter=MOUSE_FILTER_IGNORE
    var model:=Preview.new()
    model.size_flags_horizontal=SIZE_EXPAND_FILL
    row.add_child(model)
    models[slot]=model
    var caption:=P.box(row,0,231,8)
    caption.mouse_filter=MOUSE_FILTER_IGNORE
    caption.alignment=BoxContainer.ALIGNMENT_CENTER
    P.label(caption,title,27,P.IVORY,P.face(590))
    status[slot]=P.label(caption,"",18,P.AMBER,P.MONO)
    rounds[slot]=P.label(caption,"",21,P.MUTED,P.MONO)


func update_state(data:Dictionary,hp:int,maximum:int,location:String,mission:String) -> void:
    current=data.get("slot",-1)
    area.text=location.to_upper()
    objective.text=mission
    var count:int=data.get("medkit",0)
    medkit.text="Применить аптечку    × %d"%count
    medkit.disabled=count<=0 or hp>=maximum or hp<=0
    health.text="%d / %d"%[hp,maximum]
    health.add_theme_color_override("font_color",P.AMBER if hp<=maximum*.4 else P.IVORY)
    credentials.text="Есть" if data.get("keycard",0)>0 else "Нет"
    fuses.text="%d / 3"%data.get("fuse",0)
    if data.has("steam"):
        credentials.text="Открыт" if data.steam else "Перекрыт"
        fuses.text="%d / %d"%[data.opened,data.routes]
    for slot:int in buttons:
        var name_:String="pistol" if slot==0 else "revolver"
        var owned:bool=data.get(name_,false)
        var equipped:=current==slot and owned
        var item:Button=buttons[slot]
        item.disabled=not owned
        item.modulate.a=1. if owned else .65
        models[slot].visible=owned
        if owned:models[slot].expose(slot)
        status[slot].text="В руках" if equipped else ("Взять" if owned else "Не найден")
        status[slot].add_theme_color_override("font_color",P.AMBER if equipped else P.MUTED)
        var loaded:int=data.get(name_+"_loaded",0)
        var reserve:int=data.get(name_+"_ammo",0)
        rounds[slot].text="%02d / %02d"%[loaded,reserve] if owned else "В запасе  %02d"%reserve
    P.vertical([buttons[0],buttons[2],medkit,back])
    var owner_control:=get_viewport().gui_get_focus_owner()
    if owner_control is Button and owner_control.disabled:focus_first()


func focus_first() -> void:
    if current in buttons and not buttons[current].disabled:
        buttons[current].grab_focus()
    elif not buttons[0].disabled:buttons[0].grab_focus()
    elif not buttons[2].disabled:buttons[2].grab_focus()
    elif not medkit.disabled:medkit.grab_focus()
    else:back.grab_focus()
