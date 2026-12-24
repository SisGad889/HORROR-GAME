extends RefCounted
const Reflex=preload("res://creature/reflex.gd")
const HandIntent=preload("res://creature/hand_intent.gd")

enum Phase { SEARCH, TRANSFER, SUPPORT, SNATCH, AIR }
enum Kind { HAUL, PAD, HOOK }

class Hold:
    var point := Vector3.ZERO
    var normal := Vector3.UP
    var wrist := Vector3.ZERO
    var basis := Basis.IDENTITY
    var rid := RID()
    var friction := 1.
    var pipe := false
    var brace_floor := false
    var brace_wall := false
    # A convex edge has two separate load-bearing faces. For a live hold,
    # these store positions on the plaster, before adding fingertip pads.
    var corner:=false
    var edge:=Vector3.ZERO
    var turn_normal:=Vector3.ZERO
    var turn_rid:=RID()
    var pads:=PackedVector3Array()
    var planes:=PackedVector3Array()
    var pad_bodies:Array[RID]=[]
    var deck:CollisionShape3D
    var support_pose:=Transform3D.IDENTITY
    var transport:=Transform3D.IDENTITY
    var carried:=.0
    var pipe_axis := Vector3.ZERO
    var pipe_center := Vector3.ZERO
    var pipe_radius := .0
    var score := -INF
    var material := ""


class Finger:
    var missing:=false
    var joints := PackedInt32Array()
    var neutral := PackedVector3Array()
    var lengths := PackedFloat32Array()
    var length := .0
    var tip := Vector3.ZERO
    var goal := Vector3.ZERO
    var normal := Vector3.UP
    var local_tip := Vector3.ZERO
    var surface := false
    var last := PackedVector3Array()
    var locked := false
    var hull := PackedVector3Array()
    var last_basis := Basis.IDENTITY
    var last_terminal := Basis.IDENTITY
    var departure := PackedVector3Array()
    var departure_terminal := Basis.IDENTITY
    var arrival := PackedVector3Array()
    var relaxed := PackedVector3Array()
    var arrival_terminal := Basis.IDENTITY
    var phase := -1
    var clearance := .0
    var pad_axis := Vector3.BACK
    var pad_face := Vector3.BACK

    func support(dir: Vector3) -> float:
        var reach:=.0
        for p in hull: reach=maxf(reach,dir.dot(p))
        return reach


var missing:=false
var remaining_links:=.0
var size:float
var id: int
var kind: int
var side: float
var joints := PackedInt32Array()
var rest := PackedVector3Array()
var lengths := PackedFloat32Array()
var radii := PackedFloat32Array()
var points := PackedVector3Array()
var fingers: Array[Finger] = []
var palm: int
var roll: int
var reach := .0
var socket := Vector3.ZERO
var pole := Vector3.ZERO
var palm_size := .0
var wrist := Vector3.ZERO
var orientation := Basis.IDENTITY
var source := Vector3.ZERO
var source_basis := Basis.IDENTITY
var last_normal := Vector3.UP
var arc := Vector3.ZERO
var hold: Hold
var phase := Phase.SEARCH
var age := .0
var duration := .0
var cooldown := .0
var load := .0
var grip := .0
var force := Vector3.ZERO
var intent: HandIntent
var reflex: Reflex
var placements := 0
var losses := 0
var pipe_grabs := 0
var stride := .0
var ik_error := .0
var anchor_error := .0
var last_lock := Vector3.ZERO
var displaced:=Vector3.ZERO
var old_root := Vector3.ZERO
var invalid_time := .0
var folded := false
var last_cuff:=Vector3.ZERO
var last_pole := Vector3.ZERO
var curl := .0
var arch := .0
var advance := .0
var lift := .0
var shelf := .0
var lower_girdle := .0
var spread := .0
var clench := .0
var pain:=.0
var pain_age:=.0


func _init(index: int, rig) -> void:
    size=rig.size
    id=index
    kind=index >> 1
    side=-1. if index%2==0 else 1.
    var spec: Dictionary = rig.SPEC.data.limbs[id]
    var label := "A%d_"%id
    for j in int(spec.joints):
        joints.append(rig.ids[label+str(j)])
    roll = rig.ids[label+"Roll"]
    palm = rig.ids[label+"Palm"]
    joints.append(palm)
    for j in joints:
        rest.append(rig.rest[j])
    points=rest.duplicate()
    for j in rest.size()-1:
        var length := rest[j].distance_to(rest[j+1])
        lengths.append(length)
        reach+=length
    remaining_links=lengths.size()
    palm_size = [.211,.103,.101][kind]
    if kind == Kind.HAUL:
        radii = PackedFloat32Array([.229,.177])
    elif kind == Kind.PAD:
        radii = PackedFloat32Array([.129,.128,.081]) if index==2 else PackedFloat32Array([.115,.102,.076])
    else:
        radii = PackedFloat32Array([.105,.084])
    palm_size*=size
    for i in radii.size():radii[i]*=size
    for d in spec.digits.size():
        var finger := Finger.new()
        for k in int(spec.digits[d]):
            var bone: int = rig.ids[label+"D%d_%d"%[d,k]]
            finger.joints.append(bone)
            finger.neutral.append(rig.rest[bone])
            if k>0:
                finger.lengths.append(finger.neutral[k].distance_to(finger.neutral[k-1]))
                finger.length += finger.lengths[-1]
        finger.last=finger.neutral.duplicate()
        finger.local_tip=finger.neutral[-1]-rest[-1]
        if kind == Kind.PAD:
            # Disc normals in bind space. On the right web the digits
            # curl back towards the camera, including the little thumb.
            finger.pad_face = Vector3(.26,.06,.96).normalized() if side<0. else Vector3(-.313,-.168,.936).normalized()
        var cloud: Array = rig.SPEC.data.tips[id][d]
        for k in range(0,cloud.size(),3):
            finger.hull.append(Vector3(cloud[k],cloud[k+1],cloud[k+2]))
        if kind==Kind.PAD:
            finger.clearance=maxf(.03,finger.support(finger.pad_face)+.002)
        fingers.append(finger)


func reset(root: Transform3D) -> void:
    phase=Phase.SEARCH
    age=0.
    grip=0.
    load=0.
    cooldown=0.
    hold=null
    wrist=root*rest[-1]
    orientation=root.basis
    last_pole=Vector3.ZERO
    displaced=Vector3.ZERO
    for i in rest.size():
        points[i]=root*rest[i]
    for f in fingers:
        f.locked=false
        f.tip=root*f.neutral[-1]
        for j in f.joints.size():
            f.last[j]=root*f.neutral[j]


func grounded() -> bool:
    return kind==Kind.HAUL and planted() and not hold.brace_wall


func planted() -> bool:
    return not missing and phase==Phase.SUPPORT and hold!=null

func finger_base(d: Finger) -> Vector3:
    var offset:=d.neutral[0]-rest[-1]
    if kind==Kind.HAUL and arch>.0:
        var close:=arch*smoothstep(.102,.244,absf(offset.x))
        var squeeze:=offset.x*close
        offset.x-=.257*squeeze
        offset.z+=.296*absf(squeeze)
        offset.y+=.083*absf(squeeze)
    return offset
