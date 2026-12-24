extends SceneTree
## godot --headless --fixed-fps 60 --script tests/avatar.gd -- --test --combat
## Check the live Skeleton3D, including transitions that cross two source clips.
const LAB=preload("res://combat/Gallery.tscn")
const Rig=preload("res://combat/rig.gd")
const Arm=preload("res://combat/view/limb.gd")
const Hand=preload("res://combat/view/avatar.gd")
var rig:Rig
var samples:=0
var passed:=0
var failed:=0
var length_error:=.0
var drift:=.0
var glove_error:=.0
var tracking:=.0
var near_eye:=Vector2(INF,.0)
var lean:=Vector2.ZERO
var step:=Vector2.ZERO
var wrist:=Vector3.ZERO
var grip_frames:=0
var lamp_frames:=0
var reloads:Dictionary={}
var views:=0


func check(ok:bool,what:String) -> void:
    if ok:
        passed+=1
        return
    failed+=1
    print("FAIL ",what)


func sample(b:Hand,limb:Arm,base:int,first:int) -> void:
    var skin:=b.skeleton
    var joint:=b.by_node[first]
    var hand:=skin.get_bone_global_pose(joint)
    var elbow:=skin.get_bone_global_pose(b.by_node[base+2]).origin
    var shoulder:=skin.get_bone_global_pose(b.by_node[base+1]).origin
    length_error=maxf(length_error,absf(shoulder.distance_to(elbow)-Hand.UPPER))
    length_error=maxf(length_error,absf(elbow.distance_to(hand.origin)-Hand.LENGTH))
    length_error=maxf(length_error,hand.origin.distance_to(limb.wrist))
    for k in range(first+1,first+25):
        var id:=b.by_node[k]
        var local:=skin.get_bone_pose(id)
        var rest:=skin.get_bone_rest(id)
        drift=maxf(drift,local.origin.distance_to(rest.origin))
        drift=maxf(drift,local.basis.get_scale().distance_to(Vector3.ONE))
        drift=maxf(drift,absf(local.basis.determinant()-1.))
        var actual:=skin.get_bone_global_pose(id)
        glove_error=maxf(glove_error,actual.origin.distance_to(b.current[k].origin))
    var closest:=minf(Geometry3D.get_closest_point_to_segment(Vector3.ZERO,shoulder,elbow).length(),
        Geometry3D.get_closest_point_to_segment(Vector3.ZERO,elbow,hand.origin).length())
    var travel:=shoulder.distance_to(Vector3(limb.side*.19,-.2,.06))
    if closest<near_eye.x:near_eye=Vector2(closest,samples)
    if travel>lean.x:lean=Vector2(travel,samples)
    if OS.get_cmdline_user_args().has("--trace"):
        print("ARM ",samples," ",limb.side," ",snappedf(closest,.001)," ",snappedf(travel,.001),
            " ",snappedf(limb.flexion,.001)," ",hand.origin," ",elbow," ",shoulder)


func inspect() -> void:
    var arms:=rig.arms
    if arms.active<0:return
    var b:=arms.avatar
    samples+=1
    sample(b,arms.primary,18,56)
    sample(b,arms.assisting,11,28)
    var model:=arms.models[rig.slot]
    var diff:=arms.assisting.wrist.distance_to(wrist)
    if samples>1 and rig._lowered<.95 and diff>step.x:step=Vector2(diff,samples)
    wrist=arms.assisting.wrist
    var target:=model.transform*arms.hold[56]
    tracking=maxf(tracking,arms.primary.wrist.distance_to(target.origin))
    if arms.handshake>.999 or rig.action.handling>.999:
        var anchor:=model.transform*arms.hold[28]
        tracking=maxf(tracking,wrist.distance_to(anchor.origin))
        grip_frames+=1
    elif arms.torch.stow<.00001:
        var light:Transform3D=arms.torch.transform*arms.lamp[28]
        tracking=maxf(tracking,wrist.distance_to(light.origin))
        lamp_frames+=1
    if rig.action.loading:
        var key:="Wheel" if rig.slot==2 else rig.action.reload_key
        reloads[key]=int(reloads.get(key,0))+1
    if rig._drawn():views|=1<<rig.slot
    drift=maxf(drift,model.transform.basis.get_scale().distance_to(Vector3.ONE))


func tick(count:int) -> void:
    for i in count:
        await physics_frame
        inspect()


func complete_reload() -> void:
    for frame in 360:
        if not rig.action.loading:
            await tick(8)
            return
        await tick(1)
    check(false,"Reload did not finish in six seconds")


func fire() -> void:
    rig.squeeze(true)
    await tick(2)
    rig.squeeze(false)
    await tick(8)


func _initialize() -> void:
    await process_frame
    var lab:=LAB.instantiate()
    root.add_child(lab)
    rig=lab.get_node("Weapons")
    var player=lab.get_node("Player")
    player.enabled=false
    player.position.y=15.
    lab.get_node("Hunter").set_physics_process(false)
    rig.reseed(2708)
    if not rig._test or not rig.is_physics_processing():
        push_error("Use -- --test --combat")
        lab.free()
        quit(1)
        return
    var data:=Hand.LIB
    check(data.parts.size()==5 and data.parts.has("Skin"),"One skinned mesh and one four-part pistol")
    check(data.muzzle.distance_to(Rig.TIPS[0])<.00001 and absf(data.sight-Rig.SIGHTS[0])<.00001,
        "Real sight and bore landmarks")
    check(data.tracks.has_all(["Solo_Idle","Solo_Fire","Solo_Hide","Solo_Unhide",
        "Fire","Walk","Idle","Reload_easy","Reload_full"]),"Both source motion sets")
    await tick(28)
    await fire()
    rig.reload()
    await complete_reload()
    rig.brace(true)
    await tick(28)
    rig.sight(true)
    await tick(22)
    for k in 12:await fire()
    rig.sight(false)
    rig.reload()
    await complete_reload()
    check(rig.rounds[0]==12 and not rig.action.locked,"Empty and partial magazine cycle")
    rig.select(2)
    await tick(36)
    await fire()
    await tick(16)
    rig.reload()
    await complete_reload()
    rig.brace(false)
    await tick(28)
    await fire()
    await tick(16)
    rig.reload()
    await complete_reload()
    rig.select(1)
    await tick(38)
    rig.inspect(true)
    await tick(30)
    rig.inspect(false)
    await tick(20)
    rig.select(0)
    await tick(38)
    rig.inspect(true)
    await tick(30)
    rig.inspect(false)
    await tick(30)
    print("Frames ",samples," grip ",grip_frames," light ",lamp_frames," reloads ",reloads)
    print("Bone drift ",drift," arm error ",length_error," glove error ",glove_error," contact ",tracking)
    print("Minimum lens distance ",near_eye," shoulder displacement ",lean," greatest wrist step ",step)
    check(views==7 and grip_frames>270 and lamp_frames>150,"All props and stances exercised")
    check(reloads.has_all(["Reload_easy","Reload_full","Wheel"]),"Each reload evaluated")
    check(drift<.000005,"Rigid finger translations and unit scales")
    check(length_error<.00001 and glove_error<.00001,"Rig and geometry agree within 10 microns")
    check(tracking<.001,"Grip within a millimetre of the item")
    check(near_eye.x>.095,"Keep both sleeves clear of the lens")
    check(lean.x<.212,"Shoulder and collar stay within reach")
    check(step.x<.10,"No single-frame jumps while exchanging an item")
    lab.free()
    print("Avatar ",passed," passed, ",failed," failed")
    quit(1 if failed else 0)

