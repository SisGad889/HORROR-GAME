extends RefCounted
## Reach-constrained elbow. The wrist is the final authority on the held
## object. The three original twist bones turn with the forearm as a unit.
const Avatar=preload("res://combat/view/avatar.gd")
const Recoil=preload("res://combat/recoil.gd")
const FOREARM:=Avatar.LENGTH
const UPPER:=Avatar.UPPER
var elbow:=Vector3.ZERO
var wrist:=Vector3.ZERO
var shoulder:=Vector3.ZERO
var side:=1.
var initialized:=false
var shoulder_shift:=Vector3.ZERO
var bend:=Vector3.ZERO
var swing:=Recoil.Spring.new()
var clavicle:=Recoil.Spring.new()
var palm:=Recoil.Spring.new()
var flexion:=.0


func _init(which:float=1.) -> void:
    side=which


func resist(dt:float,wanted:Transform3D,force:Vector3,rotation:Vector3) -> Transform3D:
    # Compliant wrist pads apply force without any scale on the skin.
    palm.step(dt,-force.limit_length(51.)*.000009,113.,.71)
    var tilt:=Basis.from_euler((-rotation*.019).limit_length(.004))
    return Transform3D(wanted.basis*tilt,wanted.origin+wanted.basis*palm.offset)


func solve(dt:float,avatar:Avatar,poses:Array[Transform3D],goal:Transform3D,brace:float,lead:Vector3) -> void:
    var start:=11 if side<.0 else 18
    var joint:=28 if side<.0 else 56
    var anchor:=goal*poses[joint].affine_inverse()
    wrist=goal.origin
    clavicle.step(dt,shoulder_shift,18.3,.771)
    var socket:=Vector3(side*(.197-.014*brace),-.19,.06)+clavicle.offset
    var axis:=wrist-socket
    var d:=clampf(axis.length(),absf(UPPER-FOREARM)+.015,UPPER+FOREARM-.004)
    var line:=axis.normalized()
    if line.length_squared()<.2:line=Vector3.FORWARD
    socket=wrist-line*d
    var natural:=(anchor*poses[start+2].origin-wrist).normalized()
    var target:=Vector3(side*(.515-.084*brace),-.96,.107)+bend
    target+=lead
    target=target.slide(line)
    if target.length_squared()<.003:target=Vector3.BACK.slide(line)
    if not initialized:
        swing.offset=target.normalized()
        swing.velocity=Vector3.ZERO
        initialized=true
    swing.step(dt,target.normalized(),18.6+4.4*brace,.748)
    var pole:=swing.offset.slide(line)
    if pole.length_squared()<.01:pole=target
    var along:=(d*d+UPPER*UPPER-FOREARM*FOREARM)/(2.*d)
    var elbow_at:=socket+line*along+pole.normalized()*sqrt(maxf(.0,UPPER*UPPER-along*along))
    var wanted:=(elbow_at-wrist).normalized()
    # The source rig places the wrist control partway along the cuff.
    # Limit its bend smoothly and let the shoulder take up the difference.
    var angle:=natural.angle_to(wanted)
    var normal:=natural.cross(wanted).normalized()
    if normal.length_squared()<.1:normal=Vector3.RIGHT
    flexion=angle if angle<.54 else .54+.48*tanh((angle-.54)/.48)
    var align:=Basis(normal,flexion)
    elbow=wrist+align*natural*FOREARM
    shoulder=elbow+(socket-elbow).normalized()*UPPER
    var old_elbow:=anchor*poses[start+2].origin
    var old_shoulder:=anchor*poses[start+1].origin
    var upper:=Basis(Quaternion((old_shoulder-old_elbow).normalized(),(shoulder-elbow).normalized()))
    var shift:=Transform3D(upper,shoulder-upper*old_shoulder)*anchor
    var fore:=Transform3D(align,wrist-align*wrist)*anchor
    var prev:=Transform3D.IDENTITY
    for i in range(start,start+7):
        # The source contains sub-millimetre IK errors and straight
        # crossfades shorten the forearm. Keep the four twist spans rigid.
        var next:Transform3D=(shift if i<start+2 else fore)*poses[i]
        if i>=start+2:next.origin=elbow.lerp(wrist,maxi(0,i-start-3)/3.)
        avatar.skeleton.set_bone_pose(avatar.by_node[i],prev.affine_inverse()*next)
        avatar.current[i]=next
        prev=next
    avatar.apply_chain(joint,anchor,poses)

