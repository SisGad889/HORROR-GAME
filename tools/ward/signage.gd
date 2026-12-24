extends RefCounted
## One atlas, one draw for the plates and stapled notices, one for stencils.
## Coordinates below refer to the finished masonry face, not the wall axis.
const Map=preload("res://level/layout.gd")
const FOLDER:="res://.work/ward/"
var build:SceneTree
var ink:ImageTexture
var atlas:Dictionary
var stone:=SurfaceTool.new()
var panels:=SurfaceTool.new()
var count:=0


func bake(host:SceneTree) -> Error:
    build=host
    var image:=Image.load_from_file(ProjectSettings.globalize_path(FOLDER+"lettering.png"))
    if not image or image.is_empty():
        push_error("Run tools/ward/markings.py before baking this map")
        return ERR_FILE_NOT_FOUND
    atlas=JSON.parse_string(FileAccess.get_file_as_string(FOLDER+"layout.json"))
    image.generate_mipmaps()
    ink=ImageTexture.create_from_image(image)
    panels.begin(Mesh.PRIMITIVE_TRIANGLES)
    stone.begin(Mesh.PRIMITIVE_TRIANGLES)
    _route()
    _commit(panels,"Enamel",false)
    _commit(stone,"Paint",true)
    print("Baked ",count," signs, maps and paper notices")
    return OK


func _commit(surface:SurfaceTool,label:String,cutout:bool) -> void:
    surface.index()
    surface.generate_normals()
    var instance:=MeshInstance3D.new()
    instance.name=label
    instance.mesh=surface.commit()
    var mat:=StandardMaterial3D.new()
    mat.albedo_texture=ink
    mat.texture_filter=BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
    mat.vertex_color_use_as_albedo=true
    mat.roughness=.92 if cutout else .643
    mat.metallic_specular=.14 if cutout else .297
    mat.cull_mode=BaseMaterial3D.CULL_DISABLED
    if cutout:
        mat.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
        mat.alpha_scissor_threshold=.573
    instance.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    instance.material_override=mat
    build.fittings.add_child(instance)
    instance.owner=build.scene


# The lower corners curl away from the wall. The two upper corners share
# the plane and the fasteners, so the sheet cannot appear to float.
func _surface(id:String,at:Vector3,yaw:float,w:float,paper:=false,paint:=false,lean:=.0) -> void:
    var rect:Array=atlas[id]
    var ratio:float=rect[3]/rect[2]
    var h:=w*ratio
    var b:=Map.facing(yaw)*Basis(Vector3.BACK,deg_to_rad(lean))
    var uv_start:=Vector2(rect[0],rect[1])
    var ext:=Vector2(rect[2],rect[3])
    var dim:=Vector2(ink.get_size())
    var target:=stone if paint else panels
    var n:=12 if paper else 1
    var thickness:=.017 if not (paint or paper) else .0067
    var white:=.58 if paint else (.786 if paper else .90)
    for y in n:
        for x in n:
            for index in [0,1,2,2,3,0]:
                var q:=Vector2(x+int(index==1 or index==2),y+int(index>1))/n
                var fold:=.0
                var tone:=white
                if paper:
                    fold=q.y*q.y*(.003+.003*sin(4.67*PI*q.x+q.y*2.+at.x))
                    fold+=.024*pow(q.y,5.)*pow(absf(q.x*2.-1.),3.)
                    tone*=.977+.035*cos(q.x*4.*PI+q.y)
                target.set_uv((uv_start+q*ext)/dim)
                target.set_color(Color(tone,tone,tone))
                target.add_vertex(at+b*Vector3((q.x-.5)*w,(.5-q.y)*h,thickness+fold))
    count+=1
    if paint:return
    var map:=id=="plan"
    if not paper:
        build._box("bracket",at+b.z*.0066,Vector3(w+.023,h+.024,.017),b)
        if map:
            for side:int in [-1,1]:
                build._box("iron",at+b.x*side*(w*.5+.013),Vector3(.026,h+.056,.043),b)
                build._box("iron",at+b.y*side*(h*.5+.013),Vector3(w,.026,.043),b)
    for side:int in [-1,1]:
        for end:int in [-1,1]:
            if paper and end<0:continue
            var point:=at+b.x*side*(w*.5-.026)+b.y*end*(h*.5-.023)
            build._rod("steel",point,point+b.z*(thickness+.006),.005 if paper else .008,"hex")


func _route() -> void:
    _surface("lockers",Vector3(-12.096,2.426,4.),180.,1.183)
    _surface("exitref",Vector3(-12.096,2.426,4.2),.0,1.203)
    _surface("shift",Vector3(-10.971,1.509,4.2),.0,.429,true,false,-2.14)
    _surface("duty",Vector3(-14.14,2.402,1.04),.0,1.268)
    _surface("stores",Vector3(-6.91,2.424,4.),180.,1.16)
    _surface("clinic",Vector3(-7.81,2.419,1.04),.0,1.133)
    _surface("plan",Vector3(-6.214,1.499,1.04),.0,1.38)
    _surface("b2",Vector3(-16.,1.661,2.824),90.,.817,false,true)
    _surface("quarantine",Vector3(-13.111,1.52,-5.24),.0,.47,true,false,3.8)
    _surface("entry",Vector3(-2.06,2.616,2.52),-90.,1.172)
    _surface("right",Vector3(-2.06,1.762,6.35),-90.,.474,false,true)
    _surface("sump",Vector3(-2.06,1.668,8.739),-90.,.892)
    _surface("collector",Vector3(1.86,2.601,-11.982),-90.,1.241)
    _surface("sump",Vector3(1.86,2.61,3.162),-90.,1.296)
    _surface("six",Vector3(1.86,1.382,.365),-90.,1.17,false,true)
    _surface("fuse",Vector3(1.86,2.139,.145),-90.,.957)
    _surface("south",Vector3(.695,1.68,9.36),180.,1.31)
    _surface("return",Vector3(2.06,2.718,3.144),90.,1.315)
    _surface("fuseR",Vector3(6.132,2.391,-9.36),.0,1.33)
    _surface("watch",Vector3(12.49,2.512,-9.36),.0,1.388)
    _surface("repair",Vector3(20.17,2.507,-9.36),.0,1.507)
    _surface("six",Vector3(16.52,2.748,-9.36),.0,1.713,false,true)
    _surface("stock",Vector3(18.868,1.672,-14.4),.0,1.119)
    _surface("alert",Vector3(22.,1.679,-12.688),-90.,1.098)
    _surface("power",Vector3(21.551,2.258,-1.77),-90.,1.318)
    _surface("schedule",Vector3(22.,1.504,-.941),-90.,.394,true,false,-1.351)
    _surface("tunnel",Vector3(22.,1.689,1.64),-90.,1.357)
    _surface("car",Vector3(19.49,2.793,5.44),180.,1.835)
    _surface("south",Vector3(18.47,1.698,9.36),180.,1.286)
    _surface("up",Vector3(25.573,1.954,7.53),-90.,1.08)
    _surface("schedule",Vector3(22.,1.556,8.969),-90.,.421,true,false,-2.11)
    _surface("right",Vector3(21.996,1.723,4.553),-90.,.58,false,true)
