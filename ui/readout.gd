extends Control
## Canvas coordinates stay independent of the scene render scale.
const P:=preload("res://ui/print.gd")
const SHADE:=Color(.0,.0,.0,.71)
var hp:=100
var maximum:=100
var medkits:=0
var slot:=-1
var loaded:=0
var reserve:=0
var reload_key:=""
var heal_key:=""


func _ready() -> void:
    P.full(self)
    mouse_filter=MOUSE_FILTER_IGNORE


func set_counts(data:Dictionary,health:int,limit:int,options:Node) -> void:
    hp=health
    maximum=limit
    medkits=data.get("medkit",0)
    slot=data.get("slot",-1)
    var item:="pistol" if slot==0 else "revolver"
    loaded=data.get(item+"_loaded",0)
    reserve=data.get(item+"_ammo",0)
    reload_key=options.key_name("reload")
    heal_key=options.key_name("medkit")
    queue_redraw()


func _text(at:Vector2,text:String,font:Font,px:int,color:Color,right:=false) -> void:
    if right:at.x-=font.get_string_size(text,HORIZONTAL_ALIGNMENT_LEFT,-1,px).x
    draw_string_outline(font,at,text,HORIZONTAL_ALIGNMENT_LEFT,-1,px,4,SHADE)
    draw_string(font,at,text,HORIZONTAL_ALIGNMENT_LEFT,-1,px,color)


func _draw() -> void:
    var margin:=roundf(maxf(52.,size.x*.034))
    var baseline:=size.y-roundf(maxf(55.,size.y*.055))
    var low:=hp<=maximum*.4
    var tint:=Color("ff8257") if low else Color(P.IVORY,.9)
    var plus:=Vector2(margin,baseline-14)
    draw_rect(Rect2(plus+Vector2(-1,5),Vector2(22,9)),SHADE)
    draw_rect(Rect2(plus+Vector2(5,-1),Vector2(9,22)),SHADE)
    draw_rect(Rect2(plus+Vector2(0,7),Vector2(20,5)),tint)
    draw_rect(Rect2(plus+Vector2(7,0),Vector2(5,20)),tint)
    var track:=Rect2(Vector2(margin+32,baseline-6),Vector2(117,5))
    draw_rect(track.grow(2),SHADE)
    draw_rect(track,Color(P.IVORY,.2))
    track.size.x=roundf(track.size.x*hp/maxf(1,maximum))
    draw_rect(track,tint)
    _text(Vector2(margin+162,baseline+4),str(hp),P.MONO,22,tint)
    if low and medkits>0:
        _text(Vector2(margin,baseline-28),"[%s]  Аптечка  × %d"%[heal_key,medkits],P.MONO,18,P.AMBER)
    if slot not in [0,2]:return
    var edge:=Vector2(size.x-margin,baseline)
    var ammo:=P.AMBER if loaded<=2 else Color(P.IVORY,.93)
    _text(edge-Vector2(76,-4),"%02d"%loaded,P.MONO,36,ammo,true)
    _text(edge+Vector2(0,2),"/ %02d"%reserve,P.MONO,23,Color(P.IVORY,.78),true)
    if loaded==0 and reserve>0:
        _text(edge-Vector2(0,40),"[%s]  Перезарядить"%reload_key,P.MONO,18,P.AMBER,true)
