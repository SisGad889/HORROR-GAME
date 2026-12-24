extends MeshInstance3D
## Six recessed case heads and a knurled push button. The origin is at the
## rear face of the cylinder, so the same transform can carry all six rounds.
const FACE:=Vector3(.0,.00857,-.034659)
const DARK:=Color(.062,.066,.074)
const BLUED:=Color(.116,.135,.147)
const EDGE:=Color(.266,.248,.199)
const BRASS:=Color(.397,.242,.091)
const COGS:=36


func _init(cartridges:Array[MeshInstance3D],finish:Material) -> void:
    name="SpeedLoader"
    layers=2
    hide()
    var tool:=SurfaceTool.new()
    tool.begin(Mesh.PRIMITIVE_TRIANGLES)
    # The boss is counterbored to clear the end of the extractor.
    _turn(tool,[Vector2(3.35,4.52),Vector2(3.35,1.14),Vector2(3.72,.87),
        Vector2(19.62,.87),Vector2(20.18,1.52),Vector2(20.18,3.98),
        Vector2(19.75,4.31),Vector2(19.75,4.94),Vector2(20.18,5.25),
        Vector2(20.18,8.52),Vector2(19.41,9.3),Vector2(8.2,9.3)],BLUED)
    _turn(tool,[Vector2(8.2,9.3),Vector2(8.2,13.69),Vector2(7.81,14.1),
        Vector2(7.81,15.7)],EDGE)
    _turn(tool,[Vector2(7.81,15.7),Vector2(10.27,15.7),Vector2(11.04,16.51),
        Vector2(11.04,24.84),Vector2(10.35,25.64),Vector2(6.6,25.64),
        Vector2(6.13,25.2),Vector2(2.53,25.2)],DARK,Vector3.ZERO,COGS*2,.26)
    _turn(tool,[Vector2(2.53,25.2),Vector2(2.53,25.64),Vector2(2.29,25.9),
        Vector2(.0,25.9)],BRASS,Vector3.ZERO,24)
    _turn(tool,[Vector2(.0,4.52),Vector2(3.35,4.52)],DARK,Vector3.ZERO,24)
    for round_mesh in cartridges:
        var bounds:=round_mesh.get_aabb()
        var center:=bounds.get_center()-FACE
        var seat:=(bounds.end.z-FACE.z)*1000.+.03
        center.z=.0
        _turn(tool,[Vector2(.0,seat),Vector2(5.44,seat),Vector2(5.78,.85),
            Vector2(6.07,.85),Vector2(6.24,.87)],DARK,center,28)
        _turn(tool,[Vector2(2.34,9.3),Vector2(2.34,9.57),Vector2(2.06,9.81),
            Vector2(.0,9.81)],EDGE,center,20)
    tool.index()
    mesh=tool.commit()
    material_override=finish


# Radius and depth are in millimetres. Each profile segment has its own edge
# normals. The flutes on the button are geometry and cast their own shadows.
static func _turn(tool:SurfaceTool,profile:Array,color:Color,origin:=Vector3.ZERO,
        segments:=60,flute:=.0) -> void:
    for row in range(1,profile.size()):
        var a:Vector2=profile[row-1]
        var b:Vector2=profile[row]
        var edge:=b-a
        var teeth:=flute if a.x>10. or b.x>10. else .0
        for i in segments:
            var points:=[0,1,2,2,1,3]
            if a.x==.0:points=[2,1,3]
            if b.x==.0:points=[0,1,2]
            for corner:int in points:
                var spoke:=i+(corner & 1)
                var angle:=TAU*spoke/segments
                var p:=b if corner>=2 else a
                var axis:=Vector3(sin(angle),cos(angle),.0)
                var tangent:=Vector3(cos(angle),-sin(angle),.0)
                var tooth:=teeth*(1. if spoke%2==0 else -1.) if p.x>10.5 else .0
                var side:=.0 if teeth==.0 else (.234 if i%2==0 else -.234)
                var normal:=(axis*edge.y-Vector3.BACK*edge.x).normalized()
                normal=(normal+tangent*side).normalized()
                var vertex:=origin+(axis*(p.x+tooth)+Vector3.BACK*p.y)*.001
                var uv:=Vector2(angle*p.x,p.y+p.x*.15)*.027
                if absf(normal.z)>.75:
                    # Keep machining marks continuous across flat faces.
                    uv=Vector2(vertex.x,vertex.y)*27.
                    tangent=Vector3.RIGHT
                tool.set_normal(normal)
                tool.set_tangent(Plane(tangent.slide(normal).normalized(),1.))
                tool.set_color(color)
                tool.set_uv(uv)
                tool.set_uv2(Vector2(1./16.,.13 if absf(normal.z)<.1 else .66))
                tool.add_vertex(vertex)


func drop(fragments:Node) -> void:
    var center:=Vector3.BACK*.011
    var shell:=ConvexPolygonShape3D.new()
    var points:=PackedVector3Array()
    for ring:Vector2 in [Vector2(.0202,.0009),Vector2(.0202,.0093),Vector2(.0113,.0259)]:
        for i in 12:
            var a:=TAU*i/12.
            points.append(Vector3(ring.x*sin(a),ring.x*cos(a),ring.y)-center)
    shell.points=points
    shell.margin=.00036
    # The hand sheds the loader down and left in the frame of the gun.
    # Only the mesh orientation depends on the active chamber.
    var speed:=get_parent_node_3d().global_basis.orthonormalized()*Vector3(-.26,-.20,.80)
    var body:RigidBody3D=fragments._launch("Magazine",to_global(center),speed,.047,
        mesh,material_override,shell)
    body.global_basis=global_basis.orthonormalized()
    var visual:=body.get_child(1) as MeshInstance3D
    visual.layers=layers
    visual.position=-center
    body.reset_physics_interpolation()
    hide()
