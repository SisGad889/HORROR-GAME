extends RefCounted
## Authoring time stays the common clock for the wrists, props and contacts.
## Add time where the hands have work to do, keeping the spring return and
## release of the loose loader at their original speed.
var source_end:=.0
var duration:=.0
var mag_sound:=.0
var _phases:Array[Vector3]=[]
var _wheel:=false
var _reach:=Vector3.ZERO
var _align:=Vector3.ZERO
var _turn:=Vector3.ZERO


func start(length:float,wheel:bool,full:bool,effort:float,rng:RandomNumberGenerator) -> void:
    source_end=length
    _wheel=wheel
    _phases.clear()
    # One draw per gesture. Extra time at the pouch and the correction
    # on approach vary independently of the general speed of the hands.
    var hands:=rng.randf_range(.89,1.08)+effort*.26
    var search:=rng.randf_range(.62,1.23)+effort*.72
    var aim:=rng.randf_range(.61,1.24)+effort*.71
    var check:=rng.randf_range(.72,1.17)+effort*.33
    if wheel:
        _phases.assign([
            Vector3(.0,.285,.136*hands),       # Thumb to the latch
            Vector3(.226,.341,.056*aim),
            Vector3(.288,.534,.142*hands),     # Swing the crane out
            Vector3(.493,.638,.086*hands),
            Vector3(.617,.732,.035*hands),     # Press the extractor
            Vector3(.763,.942,.158*hands),
            Vector3(.875,1.031,.317*search),   # Reach for the loader
            Vector3(.982,1.204,.164*hands),
            Vector3(1.141,1.274,.183*aim),     # Align all six chambers
            Vector3(1.232,1.419,.085*hands),
            Vector3(1.546,1.744,.113*hands),   # Close, check and regrip
            Vector3(1.718,1.854,.131*check),
            Vector3(1.819,2.048,.116*hands)
        ])
    else:
        _phases.assign([
            Vector3(.0,16./60.,.137*hands),    # Release the support hand
            Vector3(12./60.,23./60.,.085*hands),
            Vector3(25./60.,44./60.,.265*hands),
            Vector3(30./60.,38./60.,.257*search),
            Vector3(36./60.,54./60.,.158*hands),
            Vector3(47./60.,57./60.,.142*aim), # Find the magazine well
            Vector3(55./60.,65./60.,.061*hands),
            Vector3(64./60.,70./60.,.083*check)
        ])
        if full:
            _phases.append(Vector3(68./60.,79./60.,.208*hands))
            _phases.append(Vector3(82./60.,99./60.,.112*hands))
        else:
            _phases.append(Vector3(68./60.,79./60.,.086*hands))
    duration=elapsed(source_end)
    # The strong latch transient follows the rub at the start of magin.
    if not wheel:mag_sound=sample(elapsed(66./60.)-.081)
    _reach=Vector3(rng.randf_range(-.023,.008),-.019,rng.randf_range(-.016,.005))*search
    _align=Vector3(rng.randf_range(-.008,.005),-.006,rng.randf_range(-.003,.004))*aim
    _turn=Vector3(rng.randf_range(-.044,.033),rng.randf_range(-.054,.051),rng.randf_range(-.046,.048))


func elapsed(t:float) -> float:
    var seconds:=t
    for phase in _phases:
        if t<=phase.x:break
        seconds+=phase.z*smoothstep(phase.x,phase.y,t)
    return seconds


func sample(seconds:float) -> float:
    if seconds<=.0:return .0
    if seconds>=duration:return source_end
    # The cumulative map is strictly increasing with slope >= 1. Invert it
    # from absolute game time to avoid integration drift at lower tick rates.
    var lo:=.0
    var hi:=minf(source_end,seconds)
    for i in 23:
        var mid:=(lo+hi)*.5
        if elapsed(mid)<seconds:lo=mid
        else:hi=mid
    return (lo+hi)*.5


func correction(t:float,center:Vector3) -> Transform3D:
    if _phases.is_empty():return Transform3D.IDENTITY
    var reach:float
    var align:float
    var present:=.0
    if _wheel:
        reach=smoothstep(.787,.96,t)*(1.-smoothstep(.96,1.098,t))
        align=smoothstep(1.076,1.157,t)*(1.-smoothstep(1.157,1.209,t))
    else:
        var frame:=t*60.
        reach=smoothstep(29.,35.,frame)*(1.-smoothstep(35.,45.,frame))
        align=smoothstep(43.,50.,frame)*(1.-smoothstep(50.,54.,frame))
        present=smoothstep(36.,47.,frame)*(1.-smoothstep(49.,54.,frame))
    if reach+align==.0:return Transform3D.IDENTITY
    # The wrist, the item and its payload travel as one rigid assembly.
    # Correct the tilt while the leading edge is still clear of the gun.
    var twist:=Basis.from_euler(_turn*(reach-.84*align))
    var shift:=_reach*reach+_align*align
    if present>.0:
        # Roll the magazine out of the pouch with its side exposed below
        # the thumb, then turn the feed lips back into line with the well.
        twist=Basis(Vector3(-.337,-.898,.284).normalized(),(.555+_turn.y)*present)*twist
        shift+=Vector3(-.009,-.017,-.015)*present
    return Transform3D(twist,center-twist*center+shift)
