extends Control
## Painted in logical canvas coordinates so lowering 3D resolution does
## not blur the tiny hip reference or the remaining rounds.
const SANS:=preload("res://ui/fonts/Rubik.ttf")
const MONO:=preload("res://ui/fonts/JetBrainsMono-Medium.ttf")
const IVORY:=Color("eae4d7")
const AMBER:=Color("ecb477")
const SHADOW:=Color(0.,.0,.0,.78)

var age:=.0
var alpha:=.0
var point:=.0
var loaded:=0
var maximum:=0
var caption:=""
var charged:=false
var show_ammo:=true
var crosshair:=true
var intercept:=Vector2(.5,.5)


func _ready() -> void:
    mouse_filter=Control.MOUSE_FILTER_IGNORE
    set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


func show_status() -> void:
    age=.0


func tick(dt:float,count:int,capacity:int,paired:bool,loading:bool,alignment:float,away:float,can_fire:bool) -> void:
    age+=dt
    loaded=count
    maximum=capacity
    charged=can_fire
    if loading:
        age=.0
        caption="Перезарядка"
    elif count==0:
        caption="R   Перезарядить"
    else:
        caption="Двумя руками" if paired else "Одной рукой"
    alpha=move_toward(alpha,1. if age<1.88 and maximum>0 else .0,dt*(10. if age<1.88 else 1.84))
    point=.0 if maximum==0 or loading else (1.-alignment)*(1.-away)
    queue_redraw()


func _draw() -> void:
    if crosshair and point>.01:
        var center:=size*intercept
        draw_circle(center,2.95,Color(SHADOW,.39*point),true,-1.,true)
        draw_circle(center,1.77,Color(IVORY,(.76 if charged else .36)*point),true,-1.,true)
    if not show_ammo or alpha<=.0 or maximum==0:return
    var edge:=size-Vector2(53.,52.)
    var shade:=Color(SHADOW,.71*alpha)
    var color:=Color(IVORY if loaded>2 else AMBER,.91*alpha)
    var digits:="%02d"%loaded
    var amount_at:=edge-Vector2(49.,13.)
    var label_at:=edge-Vector2(226.,17.)
    draw_string_outline(MONO,amount_at,digits,HORIZONTAL_ALIGNMENT_RIGHT,49.,35,4,shade)
    draw_string(MONO,amount_at,digits,HORIZONTAL_ALIGNMENT_RIGHT,49.,35,color)
    draw_string_outline(SANS,label_at,caption,HORIZONTAL_ALIGNMENT_RIGHT,165.,18,4,shade)
    draw_string(SANS,label_at,caption,HORIZONTAL_ALIGNMENT_RIGHT,165.,18,Color(IVORY,.83*alpha))
    var spacing:=144./maximum
    for i in maximum:
        var mark:=Rect2(edge-Vector2((i+1)*spacing-3.,3.),Vector2(spacing-3.,3.))
        draw_rect(mark.grow(1.),shade)
        draw_rect(mark,color if i<loaded else Color(IVORY,.237*alpha))
