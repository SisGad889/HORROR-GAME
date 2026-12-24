extends RefCounted
## Shared letterpress, spacing and keyboard/mouse focus for the title and field menus.
const FACE:=preload("res://ui/fonts/Rubik.ttf")
const MONO:=preload("res://ui/fonts/JetBrainsMono-Medium.ttf")
const IVORY:=Color("f1ede2")
const MUTED:=Color("b8bbb4")
const AMBER:=Color("ff9c4a")
const HOT:=Color("ffd19d")
const LINE:=Color("e4dbbd47")
const GLOW:=Color("f6a55223")
const SHADE:=Color("0b0b0be5")


static func face(weight:int=460,tracking:int=0) -> FontVariation:
    var font:=FontVariation.new()
    font.base_font=FACE
    font.variation_opentype={0x77676874:float(weight)}
    font.spacing_glyph=tracking
    return font


static func panel(color:Color,padding:int=0,edge:Color=Color.TRANSPARENT) -> StyleBoxFlat:
    var box:=StyleBoxFlat.new()
    box.bg_color=color
    box.content_margin_left=padding
    box.content_margin_right=padding
    box.content_margin_top=0
    box.content_margin_bottom=0
    if edge.a>0:
        box.border_color=edge
        box.border_width_left=3
    return box


static func theme() -> Theme:
    var style:=Theme.new()
    style.default_font=face()
    style.default_font_size=23
    style.set_color(&"font_color",&"Label",IVORY)
    style.set_color(&"font_color",&"Button",IVORY)
    style.set_color(&"font_hover_color",&"Button",AMBER)
    style.set_color(&"font_focus_color",&"Button",AMBER)
    style.set_color(&"font_pressed_color",&"Button",HOT)
    style.set_color(&"font_hover_pressed_color",&"Button",HOT)
    style.set_color(&"font_disabled_color",&"Button",Color("8c8f89"))
    for state in [&"normal",&"focus",&"hover",&"pressed",&"hover_pressed",&"disabled"]:
        var box:=panel(Color.TRANSPARENT,16)
        if state==&"focus":box=panel(GLOW,16,AMBER)
        if state in [&"pressed",&"hover_pressed"]:box=panel(Color("fda55634"),16,HOT)
        style.set_stylebox(state,&"Button",box)
    return style


static func full(node:Control) -> void:
    node.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


static func gap(parent:Control,height:float=0.,width:float=0.) -> Control:
    var pad:=Control.new()
    pad.mouse_filter=Control.MOUSE_FILTER_IGNORE
    pad.custom_minimum_size=Vector2(width,height)
    parent.add_child(pad)
    return pad


static func rule(parent:Control,tint:Color=LINE,width:float=0.,height:float=1.) -> ColorRect:
    var rect:=ColorRect.new()
    rect.color=tint
    rect.mouse_filter=Control.MOUSE_FILTER_IGNORE
    rect.custom_minimum_size=Vector2(width,height)
    if width>0.:rect.size_flags_horizontal=Control.SIZE_SHRINK_BEGIN
    parent.add_child(rect)
    return rect


static func box(parent:Control,height:int=0,width:int=0,spacing:int=0,row:=false) -> BoxContainer:
    var lane:BoxContainer=HBoxContainer.new() if row else VBoxContainer.new()
    lane.custom_minimum_size=Vector2(width,height)
    lane.add_theme_constant_override("separation",spacing)
    parent.add_child(lane)
    return lane


static func row(parent:Control,gutter:int=16) -> BoxContainer:
    return box(parent,0,0,gutter,true)


static func column(parent:Control,width:int,left:float=.085) -> BoxContainer:
    var v:=box(parent,0,width)
    v.set_anchors_and_offsets_preset(Control.PRESET_LEFT_WIDE)
    v.anchor_left=left
    v.anchor_right=left
    v.offset_right=width
    v.alignment=BoxContainer.ALIGNMENT_CENTER
    return v


static func label(parent:Control,text:String,px:int=23,color:Color=IVORY,font:Font=null) -> Label:
    var title:=Label.new()
    title.text=text
    title.add_theme_font_size_override(&"font_size",px)
    title.add_theme_color_override(&"font_color",color)
    if font:title.add_theme_font_override(&"font",font)
    title.vertical_alignment=VERTICAL_ALIGNMENT_CENTER
    title.mouse_filter=Control.MOUSE_FILTER_IGNORE
    parent.add_child(title)
    return title


static func hotkey(parent:Control,key:String,title:String="") -> Label:
    var control:=row(parent,11)
    control.size_flags_vertical=Control.SIZE_SHRINK_CENTER
    var token:=label(control,key,18,IVORY,MONO)
    var border:=panel(Color("100f0ce6"),9)
    border.set_border_width_all(1)
    border.border_color=Color("dfd9cf89")
    border.content_margin_top=2
    border.content_margin_bottom=2
    token.add_theme_stylebox_override(&"normal",border)
    if title:label(control,title,19,MUTED)
    return token


static func hover(control:Control) -> void:
    # Newly revealed controls under a parked pointer must not steal focus.
    control.gui_input.connect(func(event:InputEvent):
        if event is InputEventMouseMotion and event.relative.length_squared()>0.:
            if control is BaseButton and control.disabled:return
            if not control.has_focus():control.grab_focus()
    )


static func button(parent:Control,id:String,title:String,action:Callable,height:int=50) -> Button:
    var item:=Button.new()
    item.name=id
    item.text=title
    item.alignment=HORIZONTAL_ALIGNMENT_LEFT
    item.custom_minimum_size.y=height
    item.focus_mode=Control.FOCUS_ALL
    item.mouse_default_cursor_shape=Control.CURSOR_POINTING_HAND
    if action.is_valid():item.pressed.connect(action)
    hover(item)
    parent.add_child(item)
    return item


static func choice(parent:Control,id:String,title:String,action:Callable) -> Button:
    var item:=button(parent,id,title,action,66)
    item.add_theme_font_size_override(&"font_size",30)
    item.add_theme_font_override(&"font",face(530))
    for state in [&"normal",&"focus",&"hover",&"pressed",&"hover_pressed"]:
        item.add_theme_stylebox_override(state,panel(Color.TRANSPARENT,32))
    item.draw.connect(func():
        if not item.has_focus():return
        var mid:=item.size.y*.5
        item.draw_colored_polygon(PackedVector2Array([
            Vector2(0,mid-9),Vector2(13,mid),Vector2(0,mid+9)]),AMBER)
    )
    return item


static func vertical(nodes:Array) -> void:
    var valid:=nodes.filter(func(c:Control):return not (c is BaseButton and c.disabled))
    for i in valid.size():
        var node:Control=valid[i]
        node.focus_neighbor_top=valid[i-1].get_path()
        node.focus_neighbor_bottom=valid[(i+1)%valid.size()].get_path()
        node.focus_previous=node.focus_neighbor_top
        node.focus_next=node.focus_neighbor_bottom
