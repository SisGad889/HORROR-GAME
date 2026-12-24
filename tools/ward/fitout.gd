extends "res://tools/ward/services.gd"
## Props share a baked surface per model. The fixed equipment has simple
## collision proxies, movable debris is populated separately at run time.

const Fixtures=preload("res://level/fixtures/catalog.gd")
var missing:Dictionary={}
var draft:=false
var furniture:=Node3D.new()

func _fixture(kind:StringName,p:Vector3,degrees:=.0,collision:=true) -> void:
    var s:Vector3=Fixtures.SIZES[kind]
    var b:=Map.facing(degrees)
    var center:=p+UP*s.y*.5
    var target:=&""
    if ResourceLoader.exists("res://level/fixtures/%s.res"%kind):
        var mesh:=Fixtures.create(kind)
        mesh.transform=Transform3D(b,p)
        furniture.add_child(mesh,true)
        mesh.owner=scene
        target=mesh.name
    else:
        missing[kind]=true
        if draft:_box("iron",center,s,b)
    if not collision:return
    var lab:=String(kind).capitalize()
    # Several movement shapes can share one mesh for precise projectile hits.
    var proxy:=func(at:Vector3,size:Vector3,cylinder:=false) -> StaticBody3D:
        var body:=_collider(lab,at,b,size,cylinder)
        if target!=&"":body.set_meta(&"fixture",target)
        return body
    if kind==&"desk":
        proxy.call(p+UP*.778,Vector3(s.x,.064,s.z))
        proxy.call(p+UP*.432+b.x*.461,Vector3(.456,.635,.613))
        for side:int in [-1,1]:
            for end:int in [-1,1]:
                proxy.call(p+UP*.392+b.x*side*.663+b.z*end*.298,Vector3(.057,.779,.057))
        return
    if kind==&"chair":
        proxy.call(p+UP*.234,Vector3(s.x,.467,s.z))
        proxy.call(p+UP*.65-b.z*.218,Vector3(s.x,.417,.047))
        return
    if kind==&"cart":
        proxy.call(p+UP*.49,Vector3(.847,.84,.491))
        return
    if kind==&"gurney":
        proxy.call(p+UP*.471,Vector3(.755,.861,2.038))
        for sign_:int in [-1,1]:
            proxy.call(p+UP*.945+b.z*sign_*.989,Vector3(.755,.25,.043))
        return
    if kind==&"lockers":
        proxy.call(center-b.z*.053,Vector3(s.x,s.y,s.z-.106))
        return
    proxy.call(center,s,kind==&"tank").collision_layer=1


func _occupy() -> void:
    furniture.name="Equipment"
    scene.add_child(furniture)
    furniture.owner=scene
    # Change room. A partially open bank frames the door from the bed.
    for z:float in [5.682,6.852,8.019]:
        _fixture(&"lockers",Vector3(-15.658,0,z),90.)
    _fixture(&"lockers",Vector3(-14.721,0,9.066),180.)
    _fixture(&"lockers",Vector3(-13.537,0,9.066),180.)
    _fixture(&"bench",Vector3(-14.261,0,6.427),91.67)
    _fixture(&"bench",Vector3(-11.432,0,8.977),179.)
    _fixture(&"desk",Vector3(-11.057,0,6.388),-90.)
    _fixture(&"files",Vector3(-11.078,.81,6.752),-87.)
    _fixture(&"sink",Vector3(-13.817,0,4.48))
    # Duty room. A clear path to the pistol and card from either door.
    _fixture(&"desk",Vector3(-12.692,0,-2.262))
    _fixture(&"radio",Vector3(-13.164,.81,-2.399),18.)
    _fixture(&"chair",Vector3(-12.46,0,-3.117),18.)
    _fixture(&"cart",Vector3(-15.579,0,-.669),94.)
    _fixture(&"desk",Vector3(-9.992,0,-1.272),-90.)
    _fixture(&"files",Vector3(-10.073,.81,-.921),-97.)
    _fixture(&"shelf",Vector3(-10.683,0,-4.943))
    _fixture(&"rack",Vector3(-12.188,0,-4.943))
    _fixture(&"crates",Vector3(-14.441,0,-4.855),-5.)
    _fixture(&"console",Vector3(-15.478,0,-3.278),90.)
    _fixture(&"chair",Vector3(-11.125,0,.259),-143.)
    # Infirmary. Beds are staggered so the door in the security partition
    # can be used to circle the station when the main aisle is unsafe.
    _fixture(&"gurney",Vector3(-7.878,0,-2.002),-13.)
    _fixture(&"gurney",Vector3(-3.263,0,-.705),94.)
    _fixture(&"screen",Vector3(-6.665,0,-1.522),83.)
    _fixture(&"iv",Vector3(-8.983,0,-2.433),41.,false)
    _fixture(&"iv",Vector3(-2.828,0,-1.522),207.,false)
    _fixture(&"sink",Vector3(-8.471,0,-4.959))
    _fixture(&"desk",Vector3(-3.601,0,-4.832))
    _fixture(&"cart",Vector3(-5.664,0,-2.71),19.)
    _fixture(&"shelf",Vector3(-5.402,0,-4.944))
    _fixture(&"rack",Vector3(-6.878,0,-4.944))
    _fixture(&"chair",Vector3(-4.922,0,.289),-218.)
    # Store, west of the elbow. The bottom of the service hatch is clear.
    for p:Vector3 in [Vector3(-10.124,0,5.25),Vector3(-10.124,0,6.763),Vector3(-10.124,0,8.302)]:
        _fixture(&"shelf",p,90.)
    for x:float in [-4.086,-5.58]:
        _fixture(&"shelf",Vector3(x,0.,6.367))
    _fixture(&"crates",Vector3(-7.277,0,6.638),8.)
    _fixture(&"crates",Vector3(-2.828,0,8.716),168.)
    _fixture(&"desk",Vector3(-8.434,0,8.915),180.)
    _fixture(&"cart",Vector3(-3.927,0,4.553),8.)
    _fixture(&"bench",Vector3(-4.933,0,9.055),180.)
    _fixture(&"crates",Vector3(-15.602,0,1.732),84.)
    # Papers get caught under the feet and furniture on the dry margins.
    for location in [[-13.63,7.53,7.],[-13.996,7.23,39.],[-12.497,4.52,197.],
            [-14.742,.184,-12.],[-10.89,-1.546,35.],[-12.341,-1.718,87.],
            [-7.422,-.558,61.],[-3.757,-4.321,79.],[-8.462,8.199,67.],
            [11.214,-12.891,29.],[12.15,-13.316,4.],[16.594,-13.557,18.]]:
        _fixture(&"forms",Vector3(location[0],.001,location[1]),location[2],false)
    # Collector and the control station.
    _fixture(&"desk",Vector3(7.655,0,-13.968))
    _fixture(&"cart",Vector3(4.102,0,-14.016),-7.)
    _fixture(&"crates",Vector3(8.621,0,-10.155),171.)
    _fixture(&"desk",Vector3(11.589,0,-13.998))
    _fixture(&"files",Vector3(11.191,.81,-14.074),-7.)
    _fixture(&"radio",Vector3(12.05,.81,-14.218),-4.)
    _fixture(&"console",Vector3(13.594,0,-13.967))
    _fixture(&"console",Vector3(9.957,0,-12.068),90.)
    _fixture(&"chair",Vector3(10.764,0,-11.501),-61.)
    _fixture(&"cart",Vector3(14.634,0,-10.968),-92.)
    _fixture(&"desk",Vector3(18.931,0,-13.899))
    _fixture(&"shelf",Vector3(16.262,0,-14.111))
    _fixture(&"rack",Vector3(17.737,0,-14.111))
    _fixture(&"crates",Vector3(20.333,0,-13.835),18.)
    _fixture(&"desk",Vector3(21.545,0,-11.322),-90.)
    _fixture(&"cart",Vector3(16.404,0,-9.984),178.)
    # Crossing, loading dock and the tall room's fixed machinery.
    _fixture(&"cart",Vector3(2.493,0,.396),76.)
    _fixture(&"cart",Vector3(21.63,0,3.669),-85.)
    _fixture(&"shelf",Vector3(21.715,0,-5.606),-90.)
    _fixture(&"cart",Vector3(16.477,0,8.973),176.)
    _fixture(&"crates",Vector3(20.617,0,8.919),176.)
    _fixture(&"crates",Vector3(15.196,0,-8.776),7.)
    for a:Vector3 in Map.PUMPS:
        _solid("plaster",a+UP*.089,Vector3(2.927,.178,1.612),Basis.IDENTITY,"Plinth")
        _box("bracket",a+UP*.18,Vector3(2.772,.034,1.483))
        _fixture(&"motor",a+UP*.197,.0 if a.x<11. else 180.)
    for a:Vector3 in Map.TANKS:
        _solid("plaster",a+UP*.078,Vector3(1.746,.156,1.746),Basis.IDENTITY,"Plinth")
        _fixture(&"tank",a+UP*.156)

