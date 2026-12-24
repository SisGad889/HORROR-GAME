extends Resource
## The original arm skin, four rigid pistol surfaces and the 60 Hz
## authoring samples. Indices in a sample are the original glTF node ids.
@export var nodes:=PackedInt32Array()
@export var names:=PackedStringArray()
@export var parents:=PackedInt32Array()
@export var parts:Dictionary={}
@export var skin:Skin
@export var tracks:Dictionary={}
@export var rate:=60.
@export var muzzle:=Vector3.ZERO
@export var sight:=.0


func duration(key:String) -> float:
    return float(tracks[key].size()/(2 if key.begins_with("Solo_") else 90)-1)/rate


func frame(key:String,time:float,node:int) -> Transform3D:
    var points:Array=tracks[key]
    var step:=2 if key.begins_with("Solo_") else 90
    var last:=points.size()/step-1
    var at:=clampf(time*rate,.0,float(last))
    var i:=int(at)
    var a:Transform3D=points[i*step+node]
    var weight:=at-float(i)
    if i>=last or weight<.00001:return a
    var b:Transform3D=points[(i+1)*step+node]
    return a.interpolate_with(b,weight)

