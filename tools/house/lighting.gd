extends "res://tools/house/shell.gd"
## Local pools of light. Each live lamp owns its filament, so power
## failures actually take the reflected pool and wall shadows with them.
const HEAT=Color("ff9851")
const MILK=Color("dce6e6")
const GOLD=Color("ffb564")
const OIL=Color("ffc67e")
const FAULT=Color("fa4923")
const REPAIR=Color("cbe4d9")
const LAMP_POWER:=1.32
const PLACEMENT:=[
    # x, y, z, chromaticity, direct energy, reach, instability 0..1
    [-50.94,2.95,36.73,GOLD,.856,4.86,.134],
    [-47.89,2.59,32.43,MILK,.517,4.03,.026],
    [-43.74,2.41,25.86,REPAIR,.709,5.1,.19],
    [-40.16,2.36,31.42,HEAT,.724,4.4,.08],
    [-37.49,2.37,22.94,HEAT,.646,5.13,.77],
    [-31.3,2.42,19.71,MILK,.781,5.76,.04],
    [-27.81,2.36,12.76,GOLD,.67,4.1,.0],
    [-26.24,2.44,23.89,HEAT,.813,5.22,.16],
    [-20.72,2.48,26.35,REPAIR,.526,5.55,.13],
    [-16.63,2.422,19.175,GOLD,.814,5.19,.041],
    [-20.32,2.432,14.61,MILK,.528,4.85,.54],
    # Landing, third entrance, hot stairwell and flooded bend.
    [-18.14,2.34,5.377,HEAT,1.076,5.34,.073],
    [-8.642,2.46,7.018,MILK,.572,5.59,.138],
    [-2.32,2.36,-1.37,HEAT,.902,4.04,.02],
    [-10.73,2.41,-1.712,OIL,.691,4.33,.06],
    [-16.426,2.47,-3.487,FAULT,.488,4.69,.294],
    [-16.61,3.737,-12.734,MILK,1.841,5.81,.0],
    [5.146,2.318,5.257,HEAT,1.006,5.32,.061],
    [2.611,2.29,-3.246,GOLD,.574,4.07,.23],
    [11.94,2.42,-11.11,MILK,.343,3.34,.03],
    [11.184,2.48,-3.247,MILK,.684,6.163,.041],
    [18.103,2.41,-5.653,HEAT,.793,4.65,.083],
    [23.664,2.373,1.64,HEAT,.798,4.466,.387],
    [16.944,2.373,6.74,MILK,.568,5.58,.036],
    # No ceiling lights directly at the apartment entrances. Light from
    # the rooms leaks across the mat as a door changes angle.
    [22.38,2.382,-13.521,GOLD,.779,5.16,.119],
    [29.67,2.384,-15.268,HEAT,.719,5.41,.03],
    [30.26,2.4,-22.12,HEAT,.442,3.77,.093],
    [37.246,2.379,-16.43,GOLD,.692,5.46,.06],
    [47.444,2.386,-15.353,MILK,.55,5.65,.314],
    [52.641,2.391,-9.736,GOLD,.641,4.24,.097],
    [38.779,2.388,-3.607,HEAT,.836,5.058,.061],
    [47.671,2.462,-5.662,OIL,.521,4.844,.139],
    [38.62,2.392,3.204,MILK,.478,4.64,.129],
    [31.546,2.404,6.739,HEAT,.624,4.21,.171],
    [47.473,2.416,5.328,HEAT,.678,5.381,.034],
    # Heat exchanger and service runs.
    [51.261,2.404,11.115,MILK,.84,5.489,.12],
    [49.18,2.4,18.644,HEAT,.815,5.47,.04],
    [40.202,2.394,18.74,GOLD,.847,5.284,.078],
    [32.583,2.38,17.316,MILK,.576,4.809,.127],
    [30.612,2.4,9.471,HEAT,.799,4.968,.17],
    [29.317,2.4,23.023,HEAT,.785,5.211,.06],
    [23.93,2.37,25.46,GOLD,.498,3.59,.021],
    [34.151,2.37,31.291,HEAT,.781,5.53,.39],
    [41.722,2.373,28.446,HEAT,.77,5.97,.047],
    [45.611,2.439,32.622,REPAIR,.691,5.421,.81],
    [51.411,2.406,36.683,HEAT,.701,5.484,.117],
    [51.164,2.401,44.126,GOLD,.699,5.044,.05],
    [58.45,2.43,44.34,MILK,.626,4.46,.064],
    [45.735,2.342,44.353,MILK,.61,6.553,.049],
    [40.434,2.393,40.933,HEAT,.719,4.892,.194],
    [35.447,2.4,45.746,HEAT,.764,5.542,.061],
    # Tilted vault, blind stair and laundry return.
    [27.711,2.399,44.344,MILK,.51,5.631,.62],
    [19.136,2.368,45.617,HEAT,.738,5.89,.103],
    [15.066,2.322,35.347,GOLD,.711,5.315,.17],
    [1.046,2.335,35.282,HEAT,.973,5.469,.019],
    [-10.473,2.392,36.687,GOLD,.958,5.371,.24],
    [-11.628,2.384,45.091,MILK,.596,5.19,.094],
    [-18.58,3.10,50.27,HEAT,.413,3.37,.054],
    [-2.964,2.33,51.119,HEAT,.876,5.187,.04],
    [11.457,2.35,49.709,HEAT,.714,5.638,.076],
    [-9.761,2.412,28.44,FAULT,.427,4.402,.081],
    [1.43,2.414,25.63,GOLD,.813,5.026,.092],
    [9.671,2.389,28.683,MILK,.614,5.184,.058],
    [12.596,2.375,16.819,HEAT,.747,5.79,.188],
    [3.58,2.386,17.279,GOLD,.736,5.47,.049],
    [-7.323,2.408,16.227,HEAT,.875,5.172,.092]
]


func _lights() -> void:
    for row:Array in PLACEMENT:
        var p:=Vector3(row[0],row[1],row[2])
        var tint:Color=row[3]
        var lamp:=_point(p,tint,row[4]*LAMP_POWER,row[5],row[6],.056 if tint!=FAULT else .036)
        var tile:Dictionary=plan.locate(p)
        if tint!=FAULT and (minf(tile.size.x,tile.size.y)>=Plan.RUN_WIDTH or (not tile.room and tile.width>=Plan.RUN_WIDTH)):
            var warm:=tint.b<.59
            var intensity:=clampf(row[4],.78*.798,1.37*.798) if warm else clampf(row[4],1.18*.463,1.614*.463)
            var reach:=clampf(row[5],4.86,5.55) if warm else clampf(row[5],5.561,5.83)
            _gallery_light(lamp,warm,intensity*LAMP_POWER,reach,true)
        _shade(lamp,tint==MILK or tint==REPAIR)
    # The table lamps illuminate the food and the open threshold. An
    # offset inside the skirt keeps the filament visible under the shade.
    _point(Vector3(31.46,1.917,-6.21),Color("ffbb72"),1.12*LAMP_POWER,4.129,.017,.031)
    _point(Vector3(2.12,1.893,42.39),Color("d9b685"),.59*LAMP_POWER,3.64,.319,.033)
    _point(Vector3(36.27,1.526,-22.72),Color("f8d08c"),.57*LAMP_POWER,2.74,.081,.028)
    _point(Vector3(59.025,.814,-3.989),Color("bacbd5"),.162,2.68,.721,.006,false)
    _point(Vector3(-17.,3.38,-13.861),Color("d6e4ed"),1.93,4.48,.0,.005,false)
    var daylight:=materials.cold.duplicate() as StandardMaterial3D
    daylight.emission=Color("dce8f1")
    daylight.emission_energy_multiplier=3.6
    materials.outer=daylight
    _box("outer",Vector3(-17.,2.542,-14.296),Vector3(1.76,2.38,.014))
    for i in [-1,1]:
        _box("bracket",Vector3(-17.+i*.896,2.542,-14.279),Vector3(.06,2.38,.136))
    _box("bracket",Vector3(-17.,3.745,-14.279),Vector3(1.85,.086,.14))


func _point(at:Vector3,color:Color,energy:float,reach:float,instability:float,radius:float,show_shell:=true) -> OmniLight3D:
    var node:=OmniLight3D.new()
    node.name="Hearth" if color.b<.59 else "Porcelain"
    node.position=at
    node.light_color=color
    node.light_energy=energy
    node.light_cull_mask=3
    node.light_size=.062
    node.light_indirect_energy=1.971
    node.light_specular=.734
    node.omni_range=reach
    node.omni_attenuation=1.734
    node.light_volumetric_fog_energy=1.43 if color.b<.59 else 1.013
    node.shadow_enabled=true
    node.shadow_bias=.027
    node.shadow_normal_bias=.391
    node.distance_fade_enabled=true
    node.distance_fade_begin=18.
    node.distance_fade_shadow=13.
    node.distance_fade_length=5.
    node.set_meta("flutter",instability)
    lights.add_child(node,true)
    node.owner=scene
    var shell:=MeshInstance3D.new()
    shell.name="Bulb"
    var glass:=SphereMesh.new()
    glass.radial_segments=24
    glass.rings=12
    glass.radius=radius
    glass.height=radius*2.83
    shell.mesh=glass
    shell.visible=show_shell
    shell.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    var mat:=materials.amber.duplicate() as StandardMaterial3D
    mat.emission=color.lerp(Color.WHITE,.162)
    mat.emission_energy_multiplier=3.019
    mat.albedo_color=color.lerp(Color.WHITE,.42)
    shell.material_override=mat
    node.add_child(shell)
    shell.owner=scene
    return node


func _shade(lamp:OmniLight3D,white:bool) -> void:
    var p:=lamp.position
    var ceiling:float=plan.locate(p).p.y+H
    var top:=Vector3(p.x,maxf(p.y+.141,ceiling),p.z)
    var right:=Vector3.RIGHT
    var forward:=Vector3.BACK
    var cap:=p+UP*.104
    _rod("wire",cap,top,.013)
    _rod("bracket",top-UP*.047,top,.087)
    _rod("steel",cap-UP*.031,cap+UP*.046,.073)
    _rod("bracket",cap-UP*.028,cap,.112)
    if white:
        _rod("iron",cap,cap+UP*.023,.138)
        _rod("steel",cap-UP*.032,cap-UP*.027,.145)
    var guard:=_collider("Cage",p.lerp(top,.5)-UP*.058,Basis.IDENTITY,Vector3(.188,top.y-p.y+.113,.188),true)
    guard.collision_layer=1
    for i in 8:
        var a:=i*TAU/8.
        var b:=(i+1)*TAU/8.
        var d:=right*cos(a)+forward*sin(a)
        var e:=right*cos(b)+forward*sin(b)
        _rod("bracket",p+d*.092+UP*.081,p+d*.086-UP*.071,.0039,"hex")
        _rod("steel",p+d*.086-UP*.071,p+d*.041-UP*.124,.0045,"hex")
        _rod("bracket",p+d*.042-UP*.124,p+e*.042-UP*.124,.0045,"hex")
        for y:float in [-.056,.016,.067]:
            _rod("steel",p+d*.089+UP*y,p+e*.089+UP*y,.0044,"hex")

