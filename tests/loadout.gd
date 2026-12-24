extends SceneTree
## bash .work/head.sh tests/loadout.gd --combat
## Use the same Gallery scene as the weapon tests. Install only the campaign
## inventory before the rig enters the tree.
const LAB=preload("res://combat/Gallery.tscn")
const Gear=preload("res://level/loadout.gd")
const Pickup=preload("res://level/pickup_model.gd")
const Rig=preload("res://combat/rig.gd")
const Avatar=preload("res://combat/view/avatar.gd")

var lab:Node3D
var bag:Gear
var rig:Rig
var passed:=0
var failed:=0
var updates:=0
var shots:=PackedInt32Array([0,0,0])


func check(ok:bool,what:String) -> void:
    if ok:passed+=1
    else:
        failed+=1
        print("FAIL ",what)


func ticks(count:int) -> void:
    for i in count:await physics_frame


func _changed() -> void:
    updates+=1


func _shot(id:int,_origin:Vector3,_direction:Vector3,_pose:Transform3D,_energy:float) -> void:
    shots[id]+=1


func _limits() -> void:
    var g:=Gear.new()
    g.changed.connect(_changed)
    check(g.collect(&"knife")==0 and g.collect(&"pistol",-1)==0 and not g.equip(-1),"Invalid acquisitions")
    check(g.collect(&"medkit",9)==3 and g.collect(&"medkit")==0,"Three medical kits")
    check(not g.consume(&"medkit",-1) and not g.consume(&"medkit",4) and g.consume(&"medkit",2),"Whole-item consumption")
    check(g.collect(&"keycard")==1 and g.collect(&"keycard")==0 and g.has_item(&"keycard"),"Unique access card")
    check(g.collect(&"fuse",100)==3 and not g.consume(&"fuse",0),"Fuse limit")
    check(g.collect(&"pistol_ammo",45)==45 and g.collect(&"pistol_ammo",9223372036854775807)==3,"Remainders survive overflow")
    check(g.collect(&"revolver_ammo",100)==24 and g.slot==-1,"Rounds alone do not grant weapons")
    check(g.collect(&"pistol",999)==1 and g.collect(&"revolver",0)==1,"Empty and overfilled acquisitions")
    check(g.snapshot().pistol_loaded==12 and g.snapshot().revolver_loaded==0 and g.slot==0,"First weapon selected")
    var before:=updates
    check(g.collect(&"revolver",6)==0 and not g.consume(&"pistol") and not g.equip(1) and before==updates,"No duplicate or invalid updates")
    check(g.equip(2) and g.begin_reload(2)==6 and g.begin_reload(2)==0,"One reservation")
    g.seat(0)
    check(g.count_item(&"revolver_ammo")==24 and not g.consume(&"revolver_ammo",19),"A pending transfer cannot be spent twice")
    g.seat(2)
    g.seat(2)
    check(g.snapshot().revolver_ammo==18 and g.snapshot().revolver_loaded==6,"One transfer per insertion")
    g.free()


func _pickups() -> void:
    for kind in [&"pistol",&"revolver",&"pistol_ammo",&"revolver_ammo",&"medkit",&"keycard",&"fuse"]:
        var item:=Pickup.create(kind)
        var low:=Vector3.INF
        var high:=-Vector3.INF
        var contact:=PackedVector3Array()
        var valid:=true
        for part:MeshInstance3D in item.find_children("*","MeshInstance3D",true,false):
            var pose:=part.transform
            if part.get_parent()!=item:pose=part.get_parent().transform*pose
            valid=valid and part.visible and part.get_active_material(0)!=null
            valid=valid and pose.basis.get_scale().is_equal_approx(Vector3.ONE)
            for i in part.mesh.get_surface_count():
                var vertices:PackedVector3Array=part.mesh.surface_get_arrays(i)[Mesh.ARRAY_VERTEX]
                for v:Vector3 in pose*vertices:
                    low=low.min(v)
                    high=high.max(v)
                    if v.y<=.00001:contact.append(v)
        var center:=(low+high)*.5
        var size:=high-low
        check(valid and item.find_children("*","CollisionObject3D",true,false).is_empty(),"Pickup render only "+kind)
        check(center.slide(Vector3.UP).length()<.00002 and absf(low.y)<.00001 and contact.size()>=3,
            "Centred on real bottom vertices "+kind)
        check(size.x>.08 and size.x<.3 and size.y>.001 and size.y<.07 and size.z>.03 and size.z<.19,
            "World scale "+kind)
        item.free()


func _start() -> void:
    lab=LAB.instantiate()
    bag=Gear.new()
    bag.name="Loadout"
    lab.add_child(bag)
    rig=lab.get_node("Weapons")
    lab.move_child(bag,rig.get_index())
    bag.changed.connect(_changed)
    root.add_child(lab)
    rig.reseed(1477)
    rig.fired.connect(_shot)
    lab.get_node("Hunter").set_physics_process(false)
    var p=lab.get_node("Player")
    p.enabled=false
    p.position.y=12.
    await ticks(18)


func _finish() -> void:
    var audio=lab.get_node("Acoustics")
    if audio.active_audio:await audio.stop_and_drain()
    lab.free()


func _key(code:Key) -> void:
    var e:=InputEventKey.new()
    e.physical_keycode=code
    e.pressed=true
    rig._unhandled_input(e)
    e.pressed=false
    rig._unhandled_input(e)


func _empty() -> void:
    check(bag.snapshot()=={"pistol":false,"revolver":false,"pistol_ammo":0,"revolver_ammo":0,
        "pistol_loaded":0,"revolver_loaded":0,"slot":-1,"medkit":0,"fuse":0,"keycard":0},"Empty Shift")
    check(rig.slot==-1 and rig.knife==null and not rig.ready_to_fire,"No blade or sidearm")
    var avatar:=rig.arms.avatar
    var sleeve:=avatar.mesh.mesh.surface_get_arrays(0)
    var source:Array=Avatar.LIB.parts.Skin.surface_get_arrays(0)
    var faces:PackedInt32Array=sleeve[Mesh.ARRAY_INDEX]
    var weights:PackedFloat32Array=sleeve[Mesh.ARRAY_WEIGHTS]
    var bones:PackedInt32Array=sleeve[Mesh.ARRAY_BONES]
    var left_only:bool=faces.size()*2==source[Mesh.ARRAY_INDEX].size()
    for vertex in faces:
        for i in range(4*vertex,4*vertex+4):
            if weights[i]<=.0:continue
            var id:=Avatar.LIB.nodes[Avatar.LIB.skin.get_bind_bone(bones[i])]
            if not ((id>=11 and id<=17) or (id>=28 and id<=52)):left_only=false
    check(avatar.mesh.visible and left_only,"Original left sleeve and glove only")
    for item in rig.arms.models:check(not item.visible,"Hidden before pickup "+item.name)
    var torch:=rig.arms.torch
    check(torch.southpaw and not torch.glove.visible and torch.stow==.0,"Starting lantern")
    var error:=.0
    var cam:=rig.arms.camera
    var initial:=cam.rotation
    for i in 30:
        cam.rotation=Vector3(sin(i*.26)*.82,cos(i*.18)*.94,.0)
        await ticks(1)
        var at:Transform3D=torch.transform*rig.arms.lamp[28]
        error=maxf(error,at.origin.distance_to(avatar.current[28].origin))
    check(error<.0003,"Lantern follows left wrist through turns")
    cam.rotation=initial
    rig.select(2)
    rig.squeeze(true)
    rig.sight(true)
    rig.reload()
    rig.brace(true)
    rig.inspect(true)
    await ticks(20)
    check(rig.slot==-1 and not rig.paired and rig.aim==.0 and rig._inspect==.0 and not rig.action.loading,"Unarmed controls do nothing")


func _fire() -> void:
    rig.squeeze(true)
    await ticks(2)
    rig.squeeze(false)
    await ticks(24 if rig.slot==2 else 11)


func _wait_reload() -> void:
    for i in 400:
        if not rig.action.loading:break
        await ticks(1)
    check(not rig.action.loading,"Bounded reload")
    await ticks(31)


func _weapons() -> void:
    var p=lab.get_node("Player")
    check(bag.collect(&"pistol",2)==1 and bag.slot==0,"Auto draw first firearm")
    await ticks(30)
    check(rig.slot==0 and rig.ready_to_fire and rig.arms.active==0 and rig.arms.models[0].visible,"Pistol drawn")
    check(rig.arms.avatar.mesh.mesh==Avatar.LIB.parts.Skin,"Full original glove mesh restored")
    rig.select(1)
    rig.select(2)
    await ticks(26)
    check(rig.slot==0 and bag.slot==0,"Unowned slots blocked")
    await _fire()
    rig.reload()
    check(shots[0]==1 and bag.snapshot().pistol_loaded==1 and not rig.action.loading,"No free top-up")
    check(bag.collect(&"pistol_ammo",2)==2 and bag.collect(&"revolver",2)==1 and bag.collect(&"medkit")==1,"Separate inventory")
    await ticks(3)
    check(bag.slot==0 and rig.slot==0,"Second pickup leaves selection intact")
    rig.reload()
    await ticks(18)
    var age:=rig.action.load_elapsed
    check(rig.action.loading and not bag.consume(&"pistol_ammo"),"Reload reserves its own rounds")
    paused=true
    rig.select(2)
    rig.reload()
    rig.squeeze(true)
    check(not bag.spend_round(0) and bag.collect(&"pistol_ammo",8)==0 and bag.slot==0,"Gameplay disabled during pause")
    check(bag.equip(2) and bag.consume(&"medkit"),"Explicit inventory commands work in pause")
    await process_frame
    await process_frame
    check(rig.slot==0 and rig.action.load_elapsed==age and bag.snapshot().pistol_ammo==2,"Pause freezes pending draw and reload")
    paused=false
    await _wait_reload()
    check(bag.snapshot().pistol_loaded==3 and bag.snapshot().pistol_ammo==0,"Partial magazine preserves existing ammunition")
    check(rig.slot==2 and bag.snapshot().revolver_loaded==2 and bag.snapshot().revolver_ammo==0,"Switch after reload")
    await _fire()
    check(shots[2]==1 and bag.snapshot().revolver_loaded==1,"One cartridge used")
    check(bag.collect(&"revolver_ammo")==1 and bag.collect(&"pistol_ammo",3)==3,"Small reserve")
    rig.reload()
    rig.reload()
    await ticks(63)
    rig.reload()
    await _wait_reload()
    var shown:=0
    for port in rig.action.cartridges:
        if port.visible:shown+=1
    check(shown==2 and bag.snapshot().revolver_loaded==2 and bag.snapshot().revolver_ammo==0,"Loader only supplies missing rounds")
    await _fire()
    await _fire()
    await _fire()
    check(shots[2]==3 and bag.snapshot().revolver_loaded==0,"Empty cylinder cannot fire")
    rig.reload()
    check(not rig.action.loading and bag.snapshot().pistol_ammo==3,"No cross-calibre reload")
    p.mouse_control=true
    _key(KEY_1)
    await ticks(28)
    check(rig.slot==0 and rig.rounds[0]==3,"Key 1 draws pistol")
    for i in 3:await _fire()
    check(shots[0]==4 and rig.action.locked,"Empty pistol locks open")
    _key(KEY_R)
    await _wait_reload()
    check(not rig.action.locked and rig.rounds[0]==3 and bag.snapshot().pistol_ammo==0,"Full animation with limited supply")
    for code:Key in [KEY_2,KEY_1,KEY_3]:
        _key(code)
        await ticks(32)
        check(rig.slot==(0 if code==KEY_1 else 2),"Campaign slot key %d"%code)
    p.mouse_control=false
    check(not bag.equip(1) and rig.knife==null,"No campaign knife")


func _initialize() -> void:
    await process_frame
    if not OS.get_cmdline_user_args().has("--combat"):
        push_error("Use -- --test --combat")
        quit(1)
        return
    _limits()
    _pickups()
    await _start()
    await _empty()
    await _weapons()
    await _finish()
    await _start()
    await _empty()
    await _finish()
    print("LOADOUT %d passed, %d failed"%[passed,failed])
    quit(1 if failed>0 else 0)
