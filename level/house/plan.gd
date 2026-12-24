extends RefCounted
## Plan coordinates are metres. Positive z points to the south. Passage
## widths describe clear space between finished walls, not centre lines.
const SPAWN:=Vector3(-50.,.617,38.)
const NEST:=Vector3(17.,.005,-5.)
const TAP:=Vector3(-12.86,1.173,36.25)
const VENT:=Vector3(-17.,.0,-5.56)
const END:=Vector3(-17.,1.4,-12.5)
const RISER:=VENT+Vector3(.801,1.35,.762)
const LEAK:=RISER+Vector3.LEFT*.097
const RUN_WIDTH:=3.72
const METER:=Vector3(41.+RUN_WIDTH*.5-.167,1.3,22.64)
const STEAM:=METER+Vector3(-.193,.342,.0)
const ROOF:=2.77
const PHASE:=["Прачечная","Подъезд № 3","Затопленный коллектор","Жилой коридор","Тепловой узел","Обратная магистраль","Сушильная","Выход во двор"]
const LAUNDRY:=0
const STAIRS:=1
const WET:=2
const FLATS:=3
const PLANT:=4
const BENT:=5
const SHORT:=6
const EXIT:=7
# Node position followed by width, length and phase. A spoke meets the
# centre of one side. No oblique junctions hidden in the geometry.
const KNOTS:={
    "bed":[-50.,38.,4.18,4.62,0], "porch":[-50.,32.,2.52,2.4,0],
    "laundry":[-43.,32.,2.34,2.36,0], "boiler":[-43.,26.,5.46,4.28,0],
    "linen":[-37.,32.,2.47,2.46,0], "heat":[-37.,19.,4.16,4.14,0],
    "booth":[-27.,19.,4.24,4.26,0], "watch":[-27.,13.3,4.28,3.8,0],
    "trunk":[-27.,27.,4.24,4.26,0], "rack":[-16.,27.,4.18,4.24,0],
    "stairs":[-16.,15.,4.18,4.22,0], "lift":[-21.,15.,4.12,4.16,0],
    "letter":[-21.,6.,4.24,4.28,1], "bike":[-15.,6.,4.15,4.28,1],
    "three":[-8.,6.,4.44,4.44,1], "out":[-8.,-1.,4.26,4.22,7],
    "draft":[-17.,-1.,4.12,4.16,7], "shaft":[-17.,-8.,2.4,2.34,7],
    "light":[-17.,-13.,2.56,2.63,7], "meter":[-2.25,-1.,3.5,3.62,1],
    "sill":[2.,6.,4.26,4.24,2], "bend":[12.,6.,4.38,4.36,2],
    "board":[2.,-5.,4.2,4.16,2], "basin":[12.,-5.,4.28,4.3,2],
    "nest":[17.,-5.,4.12,4.24,2], "elbow":[23.,-5.,4.38,4.32,2],
    "drop":[23.,6.,4.22,4.28,2], "sump":[12.,-11.2,3.39,3.52,2],
    "receivers":[23.,-16.,4.32,4.28,3], "landing":[30.7,-16.,4.18,4.24,3],
    "storage":[30.7,-21.6,3.6,3.65,3], "bell":[38.,-16.,4.28,4.22,3],
    "flat26":[38.,-21.87,4.86,4.02,3], "cross":[52.,-16.,4.32,4.28,3],
    "kitchen":[38.,-5.,4.26,4.32,3], "flat27":[31.23,-5.,4.49,4.75,3],
    "shoe":[52.,-5.,4.28,4.2,3], "flat30":[58.,-5.,4.65,3.76,3],
    "chair":[52.,6.,4.36,4.38,3], "seam":[38.,6.,4.22,4.26,3],
    "switch":[30.,6.,4.18,4.26,4], "iron":[52.,18.,4.32,4.36,4],
    "gauge":[41.,18.,4.36,4.42,4], "leg":[30.,18.,4.34,4.24,4],
    "wire":[30.,25.,4.28,4.2,4], "shed":[24.5,25.,3.25,4.48,4],
    "grate":[30.,32.,4.4,4.28,4], "chute":[41.,32.,4.36,4.4,4],
    "contact":[52.,32.,4.32,4.34,4], "check":[52.,45.,4.26,4.26,4],
    "fitter":[58.3,45.,4.53,4.78,4], "lid":[41.,45.,4.28,4.32,4],
    "wheel":[29.,45.,4.12,4.22,4], "riser":[23.5,45.,4.16,4.18,5],
    "warp":[17.45,45.,4.42,4.36,5], "curve":[17.45,36.,4.42,4.36,5],
    "flap":[12.,36.,4.26,4.28,5], "tilt":[2.,36.,4.22,4.42,5],
    "wrong":[2.,42.,4.13,3.53,5], "heel":[-11.,36.,4.44,4.32,5],
    "fall":[-11.,50.4,4.38,4.36,5], "blind":[-17.8,50.4,2.98,3.65,5],
    "coil":[2.,50.4,4.18,4.26,5], "knee":[17.45,50.4,4.36,4.32,5],
    "faucet":[-11.,28.,2.48,2.48,6], "loft":[2.,28.,4.22,4.34,6],
    "cloth":[12.,28.,4.26,4.2,6], "dryer":[-8.,18.,4.28,4.24,6],
    "under":[2.,18.,4.24,4.38,6], "dry":[12.,18.,4.28,4.26,6]
}
# name of end points, inner width, local sector. A door is installed
# after the first junction, oriented in the direction of the edge.
const ROADS:=[
    ["porch","bed",1.56,0], ["porch","laundry",1.95,0], ["laundry","boiler",1.67,0],
    ["laundry","linen",1.95,0], ["linen","heat",1.87,0], ["heat","booth",RUN_WIDTH,0],
    ["booth","watch",1.51,0], ["booth","trunk",RUN_WIDTH,0], ["trunk","rack",RUN_WIDTH,0],
    ["rack","stairs",RUN_WIDTH,0], ["stairs","lift",RUN_WIDTH,0], ["lift","letter",1.61,0],
    ["letter","bike",RUN_WIDTH,1], ["bike","three",RUN_WIDTH,1], ["three","out",RUN_WIDTH,1],
    ["out","meter",1.47,1], ["out","draft",RUN_WIDTH,7], ["draft","shaft",1.78,7],
    ["shaft","light",1.76,7], ["three","sill",RUN_WIDTH,1],
    ["sill","board",1.57,2], ["board","basin",RUN_WIDTH,2],
    ["sill","bend",RUN_WIDTH,2], ["bend","basin",RUN_WIDTH,2], ["basin","sump",1.43,2],
    ["basin","nest",RUN_WIDTH,2], ["nest","elbow",RUN_WIDTH,2], ["elbow","drop",RUN_WIDTH,2],
    ["bend","drop",RUN_WIDTH,2], ["elbow","receivers",RUN_WIDTH,2],
    ["receivers","landing",RUN_WIDTH,3], ["landing","storage",1.48,3],
    ["landing","bell",RUN_WIDTH,3], ["bell","flat26",1.61,3],
    ["bell","cross",RUN_WIDTH,3], ["cross","shoe",RUN_WIDTH,3], ["shoe","flat30",1.42,3],
    ["bell","kitchen",RUN_WIDTH,3], ["kitchen","flat27",1.6,3],
    ["elbow","flat27",1.46,3], ["kitchen","shoe",RUN_WIDTH,3],
    ["kitchen","seam",RUN_WIDTH,3], ["shoe","chair",RUN_WIDTH,3], ["seam","chair",RUN_WIDTH,3],
    ["drop","switch",1.52,4], ["switch","seam",RUN_WIDTH,3],
    ["switch","leg",RUN_WIDTH,4], ["chair","iron",RUN_WIDTH,4],
    ["iron","gauge",RUN_WIDTH,4], ["gauge","leg",RUN_WIDTH,4], ["leg","wire",RUN_WIDTH,4],
    ["wire","shed",1.59,4], ["wire","grate",RUN_WIDTH,4], ["grate","chute",RUN_WIDTH,4],
    ["gauge","chute",RUN_WIDTH,4], ["chute","contact",RUN_WIDTH,4],
    ["contact","check",RUN_WIDTH,4], ["check","fitter",1.62,4],
    ["check","lid",RUN_WIDTH,4], ["chute","lid",RUN_WIDTH,4], ["lid","wheel",RUN_WIDTH,4],
    ["wheel","riser",RUN_WIDTH,5], ["riser","warp",RUN_WIDTH,5], ["warp","curve",RUN_WIDTH,5],
    ["curve","flap",RUN_WIDTH,5], ["flap","tilt",RUN_WIDTH,5], ["tilt","wrong",1.63,5],
    ["tilt","heel",RUN_WIDTH,5], ["heel","fall",RUN_WIDTH,5], ["fall","blind",1.51,5],
    ["fall","coil",RUN_WIDTH,5], ["coil","knee",RUN_WIDTH,5], ["knee","warp",RUN_WIDTH,5],
    ["faucet","heel",1.48,6], ["faucet","loft",1.58,6],
    ["loft","cloth",RUN_WIDTH,6], ["cloth","flap",RUN_WIDTH,6],
    ["under","loft",RUN_WIDTH,6], ["dry","cloth",RUN_WIDTH,6],
    ["three","dryer",RUN_WIDTH,6], ["dryer","under",RUN_WIDTH,6], ["under","dry",RUN_WIDTH,6],
    ["sill","under",1.43,6], ["bend","dry",RUN_WIDTH,6]]
# Width, height, reverse latch, hinge sign, opening fraction, label.
const DOORS:={
    "porch-bed":[1.01,2.03,false,-1,.27,"Бельевая"],
    "laundry-boiler":[1.12,2.06,false,1,.71,"Прачечная"],
    "booth-watch":[.98,2.01,false,1,.08,"Дежурный"],
    "out-meter":[1.02,2.06,false,1,.47,"Щитовая"],
    "basin-sump":[1.05,1.94,false,-1,.07,"Слив"],
    "landing-storage":[1.07,2.03,false,-1,.15,"Кладовая"],
    "bell-flat26":[.97,2.,false,1,0.,"26"],
    "kitchen-flat27":[1.06,2.07,false,1,.78,"27"],
    "shoe-flat30":[.94,1.96,false,-1,.11,"30"],
    "elbow-flat27":[.93,1.89,true,-1,.0,"Чёрный ход"],
    "wire-shed":[1.08,1.97,false,1,.26,"Инструменты"],
    "check-fitter":[1.04,2.01,false,-1,.12,"Слесарная"],
    "tilt-wrong":[1.,1.94,false,1,.08,"27"],
    "drop-switch":[1.17,2.03,true,-1,0.,"В квартиру"],
    "faucet-heel":[1.12,1.95,true,-1,0.,"К сушилке"],
    "sill-under":[1.16,1.91,true,1,0.,"К воде"]
}
# Two full-height sliding shutters, operated from the far side. Once
# retracted, the entire corridor width is open to the creature.
const BARS:={"three-dryer":"Сушилка", "cloth-flap":"Прачечная"}
const LOW:={"sill-board":1.34, "faucet-loft":1.30, "wire-grate":1.94, "switch-leg":2.04, "gauge-chute":1.92,"chute-lid":2.01}
const LIFTED:={"bed":.60,"porch":.60,"blind":.78,"light":1.35}
const SUPPLIES:=[
    [&"medkit",1,Vector3(-28.36,.81,12.58),-14.],
    [&"medkit",1,Vector3(29.6,.81,-21.34),78.],
    [&"pistol_ammo",3,Vector3(58.87,.81,-6.12),16.],
    [&"pistol",5,Vector3(59.45,.81,44.043),-24.],
    [&"pistol_ammo",4,Vector3(59.57,.81,44.54),6.],
    [&"medkit",1,Vector3(23.61,.81,26.32),-28.],
    [&"revolver",3,Vector3(-18.02,1.59,51.26),-7.],
    [&"revolver_ammo",2,Vector3(2.82,.81,42.89),4.],
]


var nodes:Dictionary={}
var links:Dictionary={}
var tiles:Array[Dictionary]=[]
var node_ids:Dictionary={}
var centers:Dictionary={}
var junctions:Dictionary={}
var roads:Dictionary={}
var walker:=AStar3D.new()
var destination:Dictionary={}
var locks:Dictionary={}
var shortcut_count:=0
var bells:Dictionary
var clangs:Dictionary
var mailboxes:Vector3
var _path_cost:Dictionary={}


func _init() -> void:
    for label:String in KNOTS:
        var row:Array=KNOTS[label]
        var p:=Vector3(row[0],float(LIFTED.get(label,.0)),row[1])
        var size:=Vector2(row[2],row[3])
        var index:=node_ids.size()
        centers[label]=p
        junctions[label]={}
        node_ids[label]=index
        walker.add_point(index,p)
        var tile:={"id":label,"zone":row[4],"p":p,"size":size,"room":true,
            "a":label,"b":label,"rect":Rect2(Vector2(p.x,p.z)-size*.5,size)}
        nodes[label]=tile
        tiles.append(tile)
    for row:Array in ROADS:
        var a:String=row[0]
        var b:String=row[1]
        var key:=a+"-"+b
        var width:float=row[2]
        var start:Vector3=centers[a]
        var end:Vector3=centers[b]
        var axis:=(end-start).slide(Vector3.UP).normalized()
        var along:=Vector2(absf(axis.x),absf(axis.z))
        var lat:=Vector2(along.y,along.x)
        var s:=start+axis*along.dot(nodes[a].size)*.5
        var e:=end-axis*along.dot(nodes[b].size)*.5
        var midpoint:=(s+e)*.5
        var extent:=axis.dot(e-s)
        var size:=along*extent+lat*width
        var edge:={"id":key,"zone":row[3],"p":midpoint,"size":size,"room":false,
            "a":a,"b":b,"width":width,"s":s,"e":e,"length":extent,"axis":axis,
            "right":axis.cross(Vector3.UP),"threshold":s+axis*.31,
            "rect":Rect2(Vector2(midpoint.x,midpoint.z)-size*.5,size)}
        assert(extent>.0 and along.x+along.y==1.,key)
        assert(not junctions[a].has(axis) and not junctions[b].has(-axis),key)
        junctions[a][axis]=key
        junctions[b][-axis]=key
        roads[a+"|"+b]=key
        roads[b+"|"+a]=key
        links[key]=edge
        tiles.append(edge)
        walker.connect_points(node_ids[a],node_ids[b])
        if BARS.has(key) or (DOORS.has(key) and DOORS[key][2]):
            lock(key,true)
    shortcut_count=locks.size()
    _wall_fittings()


# The same face locates each visible fixture, its collision and interaction.
# x/z offsets along the surface are measured from the middle of its tile.
func wall_at(id:String,inward:Vector3,height:float,along:=.0,depth:=.0) -> Vector3:
    var t:Dictionary=nodes[id] if nodes.has(id) else links[id]
    var half:float=(t.size.x if absf(inward.x)>.5 else t.size.y)*.5
    return t.p-inward*(half-depth)+Vector3.UP*height+Vector3.UP.cross(inward)*along


func _button(id:String,offset:Vector3,depth:float) -> Vector3:
    var e:Dictionary=links[id]
    return e.threshold-e.axis*(.0735+depth)+offset


func _wall_fittings() -> void:
    mailboxes=wall_at("letter-bike",Vector3.BACK,1.485)
    bells={
        "letter":[wall_at("letter",Vector3.BACK,1.25,-.39,.109),Vector3(-27.26,2.079,11.419)],
        "landing":[_button("landing-storage",Vector3(.672,1.16,.0),.062),Vector3(39.303,2.136,-19.888)],
        "kitchen":[_button("kitchen-flat27",Vector3(.0,1.21,.668),.04),Vector3(33.452,1.957,-6.11)],
        "shoe":[_button("shoe-flat30",Vector3(.0,1.18,-.606),.068),Vector3(55.697,2.116,-4.132)],
        "tilt":[_button("tilt-wrong",Vector3(.663,1.205,.0),.076),Vector3(30.953,1.958,-2.649)]
    }
    clangs={
        "sill":[Vector3(3.588,.96,7.805),wall_at("board",Vector3.LEFT,1.59,.8,.08)],
        "leg":[wall_at("leg",Vector3.RIGHT,1.31,-.75,.211),wall_at("gauge",Vector3.FORWARD,1.795,-1.15,.058)],
        "coil":[wall_at("coil",Vector3.FORWARD,1.15,.29,.2),wall_at("warp",Vector3.RIGHT,1.83,.0,.08)]
    }


func lock(key:String,closed:bool) -> void:
    var e:Dictionary=links[key]
    var a:int=node_ids[e.a]
    var b:int=node_ids[e.b]
    if closed:
        locks[key]=true
        if walker.are_points_connected(a,b):walker.disconnect_points(a,b)
    else:
        locks.erase(key)
        if not walker.are_points_connected(a,b):walker.connect_points(a,b)
    _path_cost.clear()


func locate(at:Vector3) -> Dictionary:
    var p:=Vector2(at.x,at.z)
    for tile in tiles:
        if tile.rect.has_point(p):return tile
    var best:=INF
    var nearest:Dictionary=nodes["three"]
    for tile in tiles:
        var r:Rect2=tile.rect
        var flat:=p.clamp(r.position,r.end)
        var d:=flat.distance_squared_to(p)
        if d<best:
            best=d
            nearest=tile
    return nearest


func distance_cost(a:int,b:int) -> float:
    var key:=mini(a,b)*node_ids.size()+maxi(a,b)
    if _path_cost.has(key):return _path_cost[key]
    var path:=walker.get_point_path(a,b)
    var cost:=.0 if path.size() else INF
    for i in range(1,path.size()):
        cost+=path[i].distance_to(path[i-1])
    _path_cost[key]=cost
    return cost


func direction_hint(at:Vector3,place:String) -> Vector3:
    var tile:=locate(at)
    var end:int=node_ids[place]
    var best:=-1
    var distance:=INF
    for label in [tile.a,tile.b]:
        var accepted:=true
        if locks.has(tile.id):
            var inside:bool=(at-tile.threshold).dot(tile.axis)>.0
            accepted=inside==(label==tile.b)
        if not accepted:continue
        var idx:int=node_ids[label]
        var jump:=at.distance_to(centers[label])+distance_cost(idx,end)
        if jump<distance:
            distance=jump
            best=idx
    if best<0:return Vector3.ZERO
    var path:=walker.get_point_path(best,end)
    if path.is_empty():return Vector3.ZERO
    var to:=path[0]
    if path.size()>1 and (to-at).slide(Vector3.UP).length_squared()<2.24:to=path[1]
    return (to-at).slide(Vector3.UP).normalized()


# Only wide passages reachable from the nest are connected. Removing a
# bolt opens the graph for both directions. The original force controller
# and Jolt still resolve the actual motion, contacts and turns.
func route_for(route:Node) -> void:
    var net:AStar3D=route.graph
    net.clear()
    var ids:Dictionary={}
    for e:Dictionary in links.values():
        if e.width<2. or DOORS.has(e.id) or locks.has(e.id):continue
        for key in [e.a,e.b]:
            if not ids.has(key):
                var nid:=net.get_point_count()
                net.add_point(nid,centers[key])
                ids[key]=nid
        var a:Vector3=centers[e.a]
        var b:Vector3=centers[e.b]
        var pieces:=ceili(a.distance_to(b)/.415)
        var last:int=ids[e.a]
        for j in range(1,pieces):
            var id:=net.get_point_count()
            var cost:=1.26 if LOW.has(e.id) else 1.
            net.add_point(id,a.lerp(b,float(j)/pieces),cost)
            net.connect_points(last,id)
            last=id
        net.connect_points(last,ids[e.b])
    route.ray.collision_mask=1|2
    route.ray.hit_from_inside=true
    route.component_origin=NEST
    route._connected_to(NEST)
    route.ready_to_use=true
    route.look_ahead=1.02
    route.refresh_interval=.124
    route.timer=.0
    route.path=PackedVector3Array()
    route.remaining=INF
    destination.clear()
    for key in ids:
        if net.has_point(ids[key]):destination[key]=ids[key]


# Lower centre, occupied extents in world axes and the direction of the
# finished front. These footprints are shared by the blockout and props.
const FURNITURE:={
    "Cot":[-51.39,.60,38.52, .87,.59,1.98, 1,0],
    "Cupboard":[-48.39,.60,38.87, .62,1.98,1.48,-1,0],
    "Washtub":[-44.30,0.,24.90, 1.62,.59,.78, 0,1],
    "Washing":[-41.05,0.,26.06, .87,1.44,.95,-1,0],
    "LaundryRack":[-44.92,0.,27.04, .62,1.93,1.56, 1,0],
    "PostTable":[-28.361,0.,12.58, .81,.81,1.6, 1,0],
    "Lockers":[-25.52,0.,13.02, .67,1.91,1.68,-1,0],
    "Bicycle":[-14.68,0.,4.116,1.77,1.02,.405,0,1],
    "Store":[-1.11,0.,-.64, .54,1.94,1.93,-1,0],
    "Fuses":[-2.37,0.,-2.53, 1.86,1.74,.35,0,1],
    "Sediment":[11.45,0.,-11.98,1.4,1.47,.84,0,1],
    "PantryShelf":[31.944,0.,-21.54,.6,1.98,2.38,-1,0],
    "PantryTable":[29.6,0.,-21.34,.73,.81,1.52,1,0],
    "Radiogram":[36.3,0.,-22.3,.695,1.28,1.34,1,0],
    "Couch":[39.33,0.,-22.04,1.06,1.12,2.29,-1,0],
    "Stove":[30.22,0.,-6.72,.79,.91,.72,0,1],
    "KitchenTable":[32.01,0.,-6.45,1.32,.81,.94,0,1],
    "Stool":[31.73,0.,-5.62,.387,.45,.387,0,1],
    "Cabinet":[29.56,0.,-3.68,.74,2.04,1.53,1,0],
    "Desk":[58.87,0.,-6.12,1.73,.81,.77,0,1],
    "TV":[59.60,0.,-3.90,.819,1.13,.77,-1,0],
    "Partition":[57.08,0.,-3.89,.59,1.93,1.13,1,0],
    "ToolBins":[23.55,0.,23.86,.68,1.88,1.51,1,0],
    "ToolTable":[23.61,0.,26.32,.725,.81,1.36,1,0],
    "Armory":[59.47,0.,44.319,.838,.81,1.86,-1,0],
    "Compressor":[57.22,0.,43.69,1.43,1.37,.96,0,1],
    "Locker":[58.25,0.,46.46,2.07,1.865,.586,0,-1],
    "Sideboard":[2.82,0.,42.89,1.69,.81,.77,0,-1],
    "Wardrobe":[.548,0.,41.81,.664,2.05,1.717,1,0],
    "Steps":[-18.02,.78,51.26,1.72,.81,.74,0,-1]
}

