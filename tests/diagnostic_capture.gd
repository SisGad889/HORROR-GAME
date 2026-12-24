extends SceneTree
## A disposable overlay for the engineering video only. Press F3 and F4 in
## the normal scene to see the same 3D geometry without the video captions.
const SCENE=preload("res://Main.tscn")
const SECOND=438
const STEPS=1176
var caption: Label
var legend: Label
var readings: Array[Label]=[]
var markers: Array[ColorRect]=[]
var legend_colors: Array[Color]=[Color("ff6870"),Color("ffb342"),Color("58ef99")]
var frame:=0
var fonts: Array[SystemFont]=[]


func box(parent: Node,rect: Rect2,c: Color) -> ColorRect:
    var node:=ColorRect.new()
    node.position=rect.position
    node.size=rect.size
    node.color=c
    parent.add_child(node)
    return node


func note(parent: Node,at: Vector2,text: String,size: int,color: Color,weight:=1) -> Label:
    var node:=Label.new()
    node.position=at
    node.add_theme_font_override("font",fonts[weight])
    node.add_theme_color_override("font_color",color)
    node.add_theme_color_override("font_shadow_color",Color(0,0,0,.81))
    node.add_theme_constant_override("shadow_offset_y",2)
    node.add_theme_font_size_override("font_size",size)
    node.text=text
    parent.add_child(node)
    return node


func annotate(lab) -> void:
    for size in [400,650]:
        var font:=SystemFont.new()
        font.font_names=PackedStringArray(["Noto Sans","DejaVu Sans"])
        font.font_weight=size
        fonts.append(font)
    var layer:=CanvasLayer.new()
    layer.layer=48
    lab.add_child(layer)
    var fg:=Color("e9f2f1")
    var dim:=Color("abc0c8")
    var width:=root.get_visible_rect().size.x
    var y:=root.get_visible_rect().size.y-104.
    var offset:=(width-1600.)*.5
    var lower:=Color(.017,.039,.047,.90)
    box(layer,Rect2(0,y,width,104),lower)
    box(layer,Rect2(0,0,width,86),lower)
    caption=note(layer,Vector2(offset+32,15),"",32,fg)
    legend=note(layer,Vector2(offset+868,25),"",23,dim,0)
    var titles:=["Опорные кисти","Скорость","Тяга вперёд","Ширина тканей","Объём тканей","Контакты со стеной"]
    var columns:=[31,312,548,800,1060,1302]
    for i in titles.size():
        note(layer,Vector2(offset+columns[i],y+9),titles[i],20,dim,0)
        var readout:=note(layer,Vector2(offset+columns[i],y+38),"",31,fg)
        readings.append(readout)
    for i in 6:
        markers.append(box(layer,Rect2(offset+118+26*i,y+52,18,18),legend_colors[0]))


func update_metrics(h,debug) -> void:
    if frame<135:
        caption.text="01   Опоры на полу, стенах и трубе"
    elif frame<264:
        caption.text="02   Все захваты отключены"
    elif frame<SECOND:
        caption.text="03   Восстановление опор"
    elif h.position.x<7.51:
        caption.text="04   Вход в сужение"
    elif h.position.x<11.63:
        caption.text="05   Проход между стенами"
    else:
        caption.text="06   Восстановление формы"
    if debug.supports:
        legend.text="F3     Зелёный — опора     ·     Розовый — центр масс"
    elif debug.volumes:
        legend.text="F4     Коллайдеры и объёмная сетка XPBD"
    else:
        legend.text="JOLT     /     60 Гц     ·     3 подшага мягких тканей"
    var numbers:=["%d / 6"%h.contacts.valid_count,"%.2f м/с"%h.motor.velocity.length(),"%d Н"%roundi(h.motor.motor_force.dot(h.global_basis.z)),"%.2f м"%h.tissue.width,"%.2f %%"%(100.*h.tissue.volume_ratio),"%d"%h.tissue.side_count]
    for i in 6:
        markers[i].color=legend_colors[h.contacts.arms[i].phase]
        readings[i].text=numbers[i].replace(".",",")


func _initialize() -> void:
    await process_frame
    var args:=OS.get_cmdline_user_args()
    var lab:=SCENE.instantiate()
    root.add_child(lab)
    var p=lab.get_node("Player")
    var h=lab.get_node("Hunter")
    var debug=h.get_node("Diagnostics")
    var sound=lab.get_node("Acoustics")
    if p.mouse_control:
        push_error("Use -- --test for observer mode")
        quit(1)
        return
    var visible:=DisplayServer.get_name()!="headless"
    if visible: annotate(lab)
    p.enabled=false
    p.camera.get_node("Grip").visible=false
    p.camera.rotation.x=-.048
    p.camera.fov=61.1
    h.goal_override=Vector3(19,0,7.5)
    var checkpoints:=[11,71,146,224,315,434,488,574,633,719,797,907,959,1052,1138]
    var folder:="res://.work/diagnostic/"
    if visible: DirAccess.make_dir_recursive_absolute(folder)
    var control:=0
    var before:=Vector3.ZERO
    for i in STEPS:
        await physics_frame
        frame=i
        if i==134:
            before=h.position
            h.contacts.blocked=63
        if i==263:
            if h.contacts.valid_count==0 and h.motor.velocity.length()<.05: control|=1
            print("Coast %.3f m"%(h.position-before).length())
            h.contacts.blocked=0
        if i==SECOND:
            if h.contacts.valid_count>=2 and h.motor.velocity.length()>.83: control|=2
            h.reset_at(Transform3D(Basis(Vector3.UP,PI*.5),Vector3(5.18,0,7.5)))
            p.rotation.y=PI*.5
        if i<SECOND:
            p.position=Vector3(.0,.0,h.position.z+5.42)
        else:
            p.position=Vector3(h.position.x+5.22,.0,7.5)
        if i==0 or i==SECOND: p.reset_physics_interpolation()
        debug.supports=i<SECOND and i>=30
        debug.volumes=(i>=SECOND+28 and i<655) or (i>760 and i<991)
        if h.position.x>8. and h.position.x<10. and h.tissue.width<1.85: control|=4
        if h.position.x>13.4 and h.tissue.width>2.6: control|=8
        if i in checkpoints:
            print("  tick %4d x%.3f z%.3f arms %d speed %.2f thrust %.0f width %.3f volume %.3f wall %d"%[i,h.position.x,h.position.z,h.contacts.valid_count,h.motor.velocity.length(),h.motor.thrust,h.tissue.width,h.tissue.volume_ratio,h.tissue.side_count])
            if visible and args.has("--stills"):
                await RenderingServer.frame_post_draw
                root.get_texture().get_image().save_png(folder+"test_%04d.png"%i)
        if visible: update_metrics(h,debug)
    var passed:=0
    for bit in 4:
        if control & (1<<bit): passed+=1
    print("DIAGNOSTICS checks=%d/4"%passed)
    if args.has("--audio-test"):
        sound.silence()
        h.set_physics_process(false)
        for i in 12: await physics_frame
    lab.free()
    quit(0 if control==15 else 1)
