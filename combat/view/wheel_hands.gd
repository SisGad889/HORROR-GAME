extends RefCounted
## The wrist follows the part in gun space. Only the local rotations of
## articulated finger joints vary, including while reaching for the belt.
const Data=preload("res://combat/view/fps_data.gd")
const DATA:Data=preload("res://combat/models/fps/Hands.res")
const Loader=preload("res://combat/speed_loader.gd")
const LEFT:=28
const THUMB:=77
const JOINTS:=[30,31,32,35,36,37,40,41,42,45,46,47,49,50,51]


static func _between(hold:Array[Transform3D],a:String,b:String,u:float,offset:Vector3) -> void:
    var wrist:=DATA.frame(a,.0,LEFT).interpolate_with(DATA.frame(b,.0,LEFT),u)
    wrist.origin+=offset
    hold[LEFT]=wrist
    for i:int in JOINTS:
        var first:=DATA.frame(a,.0,i)
        var last:=DATA.frame(b,.0,i)
        hold[i].basis=first.basis.slerp(last.basis,u)


static func _arc(u:float) -> float:
    return 4.*u*(1.-u)


static func apply_reload(at:float,hold:Array[Transform3D],face:Vector3,travel:Vector3,ejection:float) -> void:
    # Raise the firing thumb clear of the spent cases and incoming loader.
    var lift:=smoothstep(.087,.225,at)*(1.-smoothstep(1.775,1.914,at))
    var raised:=DATA.frame("WheelLatch",.0,THUMB)
    hold[THUMB].basis=hold[THUMB].basis.slerp(raised.basis,lift)
    var offset:=face-Loader.FACE
    # As the rounds seat, pull off the button before sweeping around the
    # falling loader to close the cylinder.
    offset.z+=.054*smoothstep(1.423,1.450,at)*(1.-smoothstep(1.464,1.521,at))
    if at<=.252 or at>=1.743:
        # Clear the underside of the trigger guard before drawing the latch.
        var u:=smoothstep(.021,.241,at)*(1.-smoothstep(1.759,2.025,at))
        var away:=Vector3(-.061,-.064*(1.-u),-.039*(1.-u))*_arc(u)
        _between(hold,"Wheel","WheelLatch",u,away)
    elif at<.524 or at>1.542:
        var swing:=smoothstep(.288,.524,at)*(1.-smoothstep(1.542,1.743,at))
        # The pad rolls over the beveled rim. On closing, the latch is at rest.
        var rim:=.00446-.00177*smoothstep(.31,.58,swing)
        if at<.524:
            rim=.00148+.00123*smoothstep(.15,.43,swing)
            offset.z+=.00319*smoothstep(.252,.291,at)*(1.-swing)
        offset+=Vector3(-rim,-.0016,.0)*_arc(swing)
        _between(hold,"WheelLatch","WheelRim",swing,offset)
    elif at<=.746:
        var reach:=smoothstep(.524,.617,at)
        offset+=Vector3(-.039,-.018,-.023)*_arc(reach)
        offset.z+=.0071*ejection
        _between(hold,"WheelRim","WheelEject",reach,offset)
    elif at<=1.434:
        # Keep the loader button between thumb and index through insertion.
        var grip:=smoothstep(.746,.962,at)
        offset+=Vector3(-.074,.0,-.071)*_arc(grip)
        offset+=(Vector3.BACK*.0071).lerp(travel,grip)
        _between(hold,"WheelEject","WheelLoader",grip,offset)
    else:
        var release:=smoothstep(1.434,1.542,at)
        offset+=travel*(1.-release)+Vector3(-.083,.008,-.018)*_arc(release)
        _between(hold,"WheelLoader","WheelRim",release,offset)
