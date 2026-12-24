extends RefCounted
## Find a convex seam from two finite physical wall faces. The asymmetric
## webs have different oppositions. Offsets below are contact spans of the
## measured fingertip hulls in the edge frame, in metres at the current size.
## Positive distance follows the return, negative stays on the first face.
const Arm=preload("res://creature/limb.gd")
const UP:=Vector3.UP
const LEFT:=[Vector2(.122,.494),Vector2(.1705,.3768),Vector2(-.349,.115),Vector2(-.291,-.147),Vector2(.034,-.26)]
const RIGHT:=[Vector2(.24,.3755),Vector2(.279,.134),Vector2(-.322,.034),Vector2(-.323,-.171),Vector2(-.034,-.067)]


static func detect(feet,a:Arm,y:float) -> Arm.Hold:
    var out:Vector3=feet.lateral*a.side
    var from:Vector3=feet.root.origin-feet.forward*.44
    from.y=y
    var first:Dictionary=feet._cast(from,from+out*2.613,1)
    if not first or absf(first.normal.y)>.024 or first.normal.dot(-out)<.729:return null
    var n:Vector3=first.normal
    var along:=(-n*a.side).cross(UP).normalized()
    if along.dot(feet.forward)<.663:return null
    # Look back from beyond the front of the projecting wall. A continuous
    # flat wall, an inside corner and the end of a thin wall all fail.
    var beyond:Vector3=first.position+along*1.72-n*.331
    var second:Dictionary=feet._cast(beyond,beyond-along*2.11,1)
    if not second or second.normal.dot(along)<.996:return null
    var back:Vector3=second.normal
    var edge:Vector3=first.position+along*((second.position-first.position).dot(back)/along.dot(back))
    var off:Vector3=edge-feet.root.origin
    var lead:float=off.dot(feet.forward)
    if lead<.197 or lead>1.17 or off.dot(out)<.96:return null
    var h:=Arm.Hold.new()
    h.normal=n
    h.turn_normal=back
    h.rid=first.rid
    h.turn_rid=second.rid
    h.corner=true
    h.material=first.collider.name
    h.edge=edge
    h.friction=1.09
    var right:=a.side>.0
    var ratio:=a.size/1.06
    var wall:=Basis(-n*a.side,UP,along)
    var wrist:=Vector2(.272,.029) if right else Vector2(.290,.099)
    var yaw:=.624 if right else -1.162
    var pitch:=.526 if right else .386
    var twist:=.104 if right else -.294
    h.wrist=edge+(n*wrist.x+along*wrist.y)*ratio
    h.basis=wall*Basis(UP,yaw)*Basis(Vector3.RIGHT,pitch)*Basis(Vector3.BACK,twist)
    var spans:=RIGHT if right else LEFT
    for k in a.fingers.size():
        var delta:Vector2=spans[k]*ratio
        var exterior:=delta.x>.0
        var normal:=back if exterior else n
        var pad:=edge+UP*delta.y+(-n if exterior else -along)*absf(delta.x)
        var face:Dictionary=feet._cast(pad+normal*.144,pad-normal*.053,3)
        # A plaster return normally overlaps its neighbour by a few mm.
        # The end cap can be the physically closest part of that surface.
        if not face or face.normal.dot(normal)<.99 or face.position.distance_to(pad)>.012:return null
        h.pad_bodies.append(face.rid)
        var finger:=a.fingers[k]
        var base:=h.wrist+h.basis*a.finger_base(finger)
        if base.distance_to(face.position+normal*finger.clearance)>finger.length+.005:return null
        h.pads.append(face.position)
        h.planes.append(normal)
    # The palm takes load through the inner pads, while the two outside
    # digits pull toward the next wall. Both are rechecked during stance.
    h.point=h.pads[2].lerp(h.pads[3],.38)
    return h


static func valid(feet,h:Arm.Hold) -> bool:
    for k in h.pads.size():
        var point:=h.pads[k]
        var n:=h.planes[k]
        var expected:=h.pad_bodies[k]
        var check:Dictionary=feet._cast(point+n*.043,point-n*.036,3)
        if not check or check.rid!=expected or check.normal.dot(n)<.985 or point.distance_squared_to(check.position)>.000121:return false
    return true
