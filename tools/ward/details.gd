extends "res://tools/ward/fitout.gd"
## Small work surfaces, service cab and the exposed supply behind the fuse box.

func _desk_lamp(at:Vector3,side:float) -> void:
    var base:=at+UP*.043
    var joint:=base+Vector3(-.037*side,.226,-.093)
    var head:=joint+Vector3(.279*side,.249,.109)
    _rod("rubber",at,at+UP*.011,.086)
    _rod("bracket",at+UP*.008,base,.081)
    for bar:int in [-1,1]:
        var lift:=FORWARD*bar*.013
        _rod("steel",base+lift,joint+lift,.008)
        _rod("bracket",joint+lift,head+lift,.009)
    for point in [base,joint,head]:
        _rod("bracket",point-FORWARD*.023,point+FORWARD*.023,.022)
        _rod("steel",point-FORWARD*.03,point+FORWARD*.03,.011,"hex")
    var direction:=Vector3(.33*side,-1.,-.08).normalized()
    _rod("bracket",head-direction*.034,head+direction*.069,.037)
    _rod("steel",head+direction*.039,head+direction*.069,.042)
    var cap:=head+direction*.062
    var radius:=.116
    for j in 28:
        var radial:=FORWARD.slide(direction).normalized().rotated(direction,TAU*j/28.)
        var center:=cap+direction*.046+radial*.078
        var across:=direction.cross(radial).normalized()
        var along:=(direction*.092+radial*.076).normalized()
        _box("bracket",center,Vector3(.028,.127,.005),Basis(across,along,across.cross(along)))
    _rod("pale",cap+direction*.084,cap+direction*.089,radius-.003)
    _rod("iron",cap+direction*.088,cap+direction*.094,radius)
    var light:=OmniLight3D.new()
    light.name="TaskLamp"
    light.position=cap+direction*.147
    light.light_color=Color(1.,.706,.42)
    light.light_energy=.318
    light.light_bake_mode=Light3D.BAKE_DYNAMIC
    light.light_cull_mask=3
    light.light_size=.057
    light.light_specular=.739
    light.light_indirect_energy=1.054
    light.light_volumetric_fog_energy=.662
    light.omni_range=2.13
    light.omni_attenuation=1.46
    light.shadow_enabled=true
    light.shadow_bias=.015
    light.shadow_normal_bias=.186
    light.distance_fade_enabled=true
    light.distance_fade_begin=9.
    light.distance_fade_shadow=6.
    light.distance_fade_length=3.
    lights.add_child(light,true)
    light.owner=scene
    var bulb:=MeshInstance3D.new()
    bulb.name="Bulb"
    var glass:=SphereMesh.new()
    glass.radius=.039
    glass.height=.078
    glass.radial_segments=12
    glass.rings=5
    bulb.mesh=glass
    bulb.material_override=materials.amber
    bulb.position=-direction*.048
    bulb.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    light.add_child(bulb)
    bulb.owner=scene


func _tiles(origin:Vector3,yaw:float,count:int,seed_value:int) -> void:
    var dice:=RandomNumberGenerator.new()
    dice.seed=seed_value
    var b:=Map.facing(yaw)
    var pitch:=.156
    var span:=pitch*count
    _box("mortar",origin+b.z*.009+UP*.794,Vector3(span,1.58,.018),b)
    _box("bracket",origin+b.z*.011+UP*1.584,Vector3(span,.013,.043),b)
    for i in count:
        for j in 10:
            if dice.randf()<.047:continue
            var point:=origin+b.x*pitch*(i+.5-.5*count)+UP*pitch*(j+.5)
            var key:="chip" if j==8 or dice.randf()<.057 else "pale"
            var lean:=dice.randf_range(-.008,.01)
            _box(key,point+b.z*(.023+lean*.09),Vector3(.152,.152,.013),b.rotated(b.z,lean))


func _cab_wall(p:Vector3,side:Vector3,span:float,starter:=false) -> void:
    var back:=side.cross(UP)
    var b:=Basis(side,UP,back)
    var width:=span/6.
    _box("bracket",p+back*.016+UP*1.337,Vector3(span,2.664,.032),b)
    for i in 6:
        var col:=p+side*((i-2.5)*width)+back*.04
        _box("cabin",col+UP*1.319,Vector3(width-.012,2.611,.013),b)
        for y in [.233,2.29]:
            for end in [-1,1]:
                var bolt:Vector3=col+UP*y+side*(width*.5-.031)*end
                _rod("bracket",bolt,bolt+back*.011,.013,"hex")
        for j in 7:
            _box("charcoal",col+UP*(2.351+.027*j)+back*.009,Vector3(.376,.011,.007),b)
    for y in [.093,2.143]:
        _box("iron",p+back*.052+UP*y,Vector3(span,.121,.023),b)
    if starter:
        # The call box is mounted through the face of the steel panel.
        _box("bracket",p+UP*1.37+back*.043,Vector3(.294,.507,.035),b)
        return
    var at:=p+UP*.984
    for offset in [-1.47,-.74,.0,.74,1.47]:
        _rod("bracket",at+side*offset,at+side*offset+back*.139,.023)
    _rod("steel",at+back*.139-side*1.487,at+back*.139+side*1.487,.032)
    _collider("Rail",at+back*.139,_along(side),Vector3(.067,2.985,.067),true)


func _lift_cab() -> void:
    var panel:ShaderMaterial=materials.iron.duplicate()
    panel.set_shader_parameter("tint",Color(.689,.767,.774))
    materials.cabin=panel
    _cab_wall(Vector3(23.92,0.,5.64),EAST,3.407)
    _cab_wall(Vector3(23.92,0.,9.36),WEST,3.407)
    _cab_wall(Vector3(25.64,0.,7.5),FORWARD,3.718,true)
    for sign_:int in [-1,1]:
        _box("iron",Vector3(24.,2.674,7.5+sign_*.743),Vector3(3.606,.117,.086))
        _box("bracket",Vector3(22.235,1.207,7.5+sign_*1.046),Vector3(.069,2.411,.084))
    _box("charcoal",Vector3(22.205,.009,7.5),Vector3(.416,.017,1.91))
    for j in 5:
        _box("steel",Vector3(22.04+.08*j,.019,7.5),Vector3(.028,.009,1.91))
    for j in 6:
        _box("cabin",Vector3(22.697+j*.526,.0016,7.5),Vector3(.515,.006,3.626))
    for j in 7:
        for end:int in [-1,1]:
            _box("bracket",Vector3(22.467+j*.52,.007,7.5+end*1.577),Vector3(.489,.012,.122))
    _strip(24.149,2.572,7.494,.0,.787,3.8,Color(.814,.936,.976))


func _finish() -> void:
    _desk_lamp(Vector3(-13.299,.811,-2.059),1.)
    _desk_lamp(Vector3(19.422,.811,-13.913),-1.)
    _desk_lamp(Vector3(11.774,.811,-14.207),-1.)
    _tiles(Vector3(-13.79,0.,4.2),.0,12,168)
    _tiles(Vector3(-7.321,0.,-5.24),.0,25,386)
    _tiles(Vector3(-2.06,0.,-.647),-90.,16,129)
    # A shield above the live panel holds the plate clear of the conduit.
    _box("bracket",Vector3(21.782,2.112,-1.77),Vector3(.444,.034,1.337))
    for side:int in [-1,1]:
        var at:=Vector3(21.556,2.245,-1.77+.489*side)
        _rod("steel",at,at+EAST*.45,.017)
    _collider("Switch",Map.BREAKER+UP*1.371+WEST*.113,
        Basis.IDENTITY,Vector3(.226,1.237,.949)).set_meta(&"steel",true)
    _lift_cab()
