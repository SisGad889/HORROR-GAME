extends SceneTree
## Changing slots or backing away releases both sides exactly once. Pausing
## freezes an existing stab in place and clears the held button.
const LAB=preload("res://combat/Gallery.tscn")
var ok:=true
var tests:=0
var p
var rig
var body
var motion
var wounds
var lab:Node

func verify(value:bool,what:String) -> void:
    tests+=1
    print("PASS " if value else "FAIL ",what)
    ok=ok and value


func strike(offset:Vector3) -> void:
    var mat:Transform3D=body.pose.frames[body.pose.ids[&"Skull"]]
    var center:=mat*(Vector3(.269,1.457,1.307)+offset)
    var eye:Camera3D=p.camera
    eye.global_position=center+mat.basis*Vector3(.271,.09,.777)
    eye.look_at(center)
    for i in 12:await physics_frame
    rig.squeeze(true)
    for i in 30:
        await physics_frame
        if motion.anchor>=0 and motion.inserted>.052:break
    verify(motion.anchor>=0,"Channel is occupied")
    rig.squeeze(false)


func _initialize() -> void:
    await process_frame
    lab=LAB.instantiate()
    root.add_child(lab)
    p=lab.get_node("Player")
    body=lab.get_node("Hunter")
    rig=lab.get_node("Weapons")
    motion=rig.knife
    wounds=lab.get_node("Trauma")
    p.set_physics_process(false)
    rig.select(1)
    for i in 29:await physics_frame
    body.set_physics_process(false)
    await strike(Vector3.ZERO)
    var pin:int=motion.anchor
    var m:float=wounds.blood_ml
    var depth:float=motion.inserted
    paused=true
    for i in 6:await process_frame
    verify(motion.anchor==pin and motion.inserted==depth and wounds.blood_ml==m and motion.draws==0,"Pause keeps the blade seated")
    paused=false
    rig.select(0)
    for i in 29:await physics_frame
    verify(motion.anchor<0 and motion.draws==1 and rig.slot==0,"Switch releases one pin")
    verify(wounds.blood_ml>m+28.,"Flow resumes")
    rig.select(1)
    for i in 27:await physics_frame
    await strike(Vector3(-.14,.017,.007))
    p.camera.global_position+=p.camera.global_basis.z*.781
    for i in 2:await physics_frame
    verify(motion.anchor<0 and motion.draws==2,"Pull free immediately outside reach")
    rig.select(2)
    for i in 28:await physics_frame
    verify(motion.draws==2 and lab.get_node("Events").amounts.get("out",0)==2,"No second pull or duplicate sound on switching")
    for trail in wounds.trails:verify(not trail.plugged,"No invisible blade at a live opening")
    p.camera.global_position+=p.camera.global_basis.z*.849
    rig.select(1)
    for i in 27:await physics_frame
    var previous:int=motion.cuts
    rig.squeeze(true)
    rig.squeeze(false)
    for i in 43:await physics_frame
    verify(motion.misses>0 and motion.cuts==previous and motion.draws==2,"Swing in empty space does not wound")
    print("Knife release ",tests," passed ",ok)
    await lab.get_node("Acoustics").stop_and_drain()
    for i in 12:await physics_frame
    lab.free()
    quit(0 if ok else 1)
