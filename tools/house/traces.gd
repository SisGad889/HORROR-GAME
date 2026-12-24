extends "res://tools/house/crooked.gd"
## The dust that falls while the hunter passes is simulated. These pieces
## of old mortar, scuffs and letters were already here when the level began.
const FLOODED_NAMES:=["sill","bend","basin","nest","elbow","drop"]
const TORN:=[
    ["linen-heat",-1,.782,.741,.332,-.613],
    ["booth-trunk",-1,.814,1.643,.52,.927],
    ["rack-stairs",-1,.422,2.139,.62,.433],
    ["lift-letter",-1,.84,1.907,.594,.865],
    ["bike-three",-1,.67,.517,.451,.67],
    ["out-draft",-1,.182,.826,.468,-.434],
    ["sill-bend",1,.71,1.271,.713,.994],
    ["basin-nest",1,.55,1.11,.542,.883],
    ["elbow-drop",-1,.882,.83,.576,.711],
    ["elbow-receivers",1,.623,1.65,.747,.264],
    ["bell-kitchen",1,.29,1.431,.563,-.81],
    ["kitchen-shoe",1,.43,.747,.653,.41],
    ["seam-chair",-1,.33,1.569,.522,-.64],
    ["gauge-chute",-1,.74,1.153,.516,.867],
    ["leg-wire",1,.211,1.613,.488,-.81],
    ["grate-chute",-1,.142,.862,.422,.422],
    ["contact-check",-1,.367,1.72,.667,-.812],
    ["lid-wheel",1,.215,1.18,.633,.776],
    ["dryer-under",1,.21,1.08,.56,-.612]]
const HANDS:=[
    ["booth-trunk",-1,.674,1.651,.263,.194],
    ["rack-stairs",-1,.471,1.928,.376,-.344],
    ["rack-stairs",-1,.513,1.443,.196,-.41],
    ["out-draft",-1,.276,.655,.276,-.632],
    ["sill-bend",1,.576,.709,.361,.265],
    ["sill-bend",1,.686,1.061,.274,-.542],
    ["bend-basin",1,.782,1.965,.552,.417],
    ["elbow-receivers",1,.713,1.276,.456,.463],
    ["elbow-receivers",1,.757,1.806,.237,-.427],
    ["elbow-receivers",1,.799,.832,.283,-.355],
    ["bell-kitchen",1,.37,1.581,.392,-.327],
    ["kitchen-shoe",1,.471,.604,.219,.696],
    ["gauge-chute",1,.565,1.414,.442,.982],
    ["gauge-chute",-1,.663,.471,.319,-.492],
    ["chute-lid",1,.147,1.081,.541,-.041],
    ["lid-wheel",1,.279,1.294,.346,.465],
    ["dryer-under",1,.63,.684,.314,.144]]


func _traces() -> void:
    rng.seed=187203
    kit.finish("chalk",Color("a19a82"),.87,.0,"mortar",1.847)
    kit.finish("broken",Color("69635a"),.96,.0,"mortar",2.281)
    kit.finish("cerement",Color("253931"),.794,.0,"mortar",1.086)
    kit.finish("soot",Color("43352e"),.961,.0,"mortar",.941)
    kit.finish("scrap",Color("978a6b"),.89,.0,"paper")
    kit.finish("wetprint",Color("231d17"),.376,.0,"mark",.93)
    kit.finish("papertear",Color("cdb58c"),.89,.0,"paper")
    kit.finish("paperfold",Color("6d5f48"),.89,.0,"paper")
    _scars()
    _soffits()
    _postcards()
    # Debris piles are biased toward the paint-loss line, not evenly
    # distributed in the middle of corridors. Never fill a grating.
    for w:Dictionary in walls:
        var t:Dictionary=w.t
        if w.length<.586 or w.h<2.1:continue
        if not t.room and absf(t.s.y-t.e.y)>.001:continue
        if t.a in FLOODED_NAMES and t.b in FLOODED_NAMES:continue
        if t.id in ["flat27","flat26","bed","wrong","flat30"]:continue
        var mid:Vector3=w.edge
        var along:Vector3=w.n.cross(UP)
        var inward:Vector3=-w.n
        var chance:=.428 if t.zone in [Plan.PLANT,Plan.BENT,Plan.SHORT] else .241
        if t.id in ["lift-letter","letter-bike","wire-grate","gauge-chute","bike-three"]:chance=.772
        var count:=floori(w.length*chance+rng.randf())
        var max_depth:=.54
        if WIDE_DRAIN.has(t.id):max_depth=t.width*.5-WIDE_DRAIN[t.id]-.038
        for i in count:
            var x:float=(.91*(i+rng.randf_range(.076,.924))/count-.455)*w.length
            var pile:=mid+along*x
            _cluster(pile,along,inward,max_depth,1. if t.zone>=Plan.PLANT else .853)
    for id:String in WARPED:
        var t:Dictionary=plan.links[id]
        for n in range(1,ceili(t.length*1.41)):
            var f:float=n/(t.length*1.41)
            var side:Vector3=t.right*rng.randf_range(-1.,1.)
            side=side.normalized()
            var p:=_edge(t,f,side,.0)
            _cluster(p,t.axis,-side,.494,.954)
    _shoe_marks()
    kit.flush(scene,surfaces,"Sediment")


func _cluster(base:Vector3,tangent:Vector3,inward:Vector3,depth:float,mass:float) -> void:
    var count:=rng.randi_range(5,18)
    var scale:=mass*rng.randf_range(.58,1.446)
    for i in count:
        var span:=rng.randfn(.0,.214)
        var bias:=pow(rng.randf(),2.671)
        var p:=base+tangent*span+inward*(.026+bias*(depth-.036))
        var radius:float=(.009+.072*pow(rng.randf(),3.27))*scale*(1.-.461*bias)
        var key:String=["chalk","concrete","broken","crumb","cerement","soot"][rng.randi_range(0,5)]
        _chip(p,radius,key)


func _chip(p:Vector3,r:float,key:String) -> void:
    var h:=r*rng.randf_range(.171,.673)
    var rotation:=rng.randf()*TAU
    var u:=EAST.rotated(UP,rotation)
    var v:=FORWARD.rotated(UP,rotation)*rng.randf_range(.482,.986)
    var count:=rng.randi_range(4,6)
    var top:=p+UP*h+u*r*.193
    var previous:=u*r
    for i in range(1,count+1):
        var a:=TAU*i/count
        var next:=u*r if i==count else (u*cos(a)+v*sin(a))*rng.randf_range(.661,1.213)*r
        var a1:=p+previous
        var a2:=p+next
        var b1:=a1-previous*.144+UP*h*.711
        var b2:=a2-next*.144+UP*h*.711
        var face:=(previous+next).normalized()
        var cap:=(b2-b1).cross(top-b1).normalized()
        if cap.y<.0:cap=-cap
        kit.tri(key,top,b2,b1,cap)
        kit.quad("broken",a1-UP*.0011,b1,b2,a2-UP*.0011,face)
        previous=next


func _scars() -> void:
    for row:Array in TORN:
        var t:Dictionary=plan.links[row[0]]
        var n:Vector3=t.right*row[1]
        var p:Vector3=t.s.lerp(t.e,row[2])-n*(t.width*.5-.004)+UP*row[3]
        var angle:float=row[5]
        var width:float=row[4]
        kit.stamp("scar",75,p,n,width*.97,width*1.323,angle,.433)
        var along:=UP.rotated(n,angle)
        var side:=along.cross(n)
        for j in 4:
            var center:=p+side*width*(j-1.6)*.141+n*.001
            var a:=center+along*rng.randf_range(.16,.395)*width
            var z:=center-along*rng.randf_range(.221,.651)*width
            var prev:=a
            var half:=Vector3.ZERO
            var rim:=rng.randf_range(.003,.012)
            for k in range(1,8):
                var f:=k/7.
                var q:=a.lerp(z,f)+side*(.023*sin(f*PI)+.008*sin(k*1.63+j))
                var across:=side*rim*rng.randf_range(.61,1.935)*sin(f*PI)
                var lift:=rng.randf_range(.001,.008)
                kit.quad("soot",prev-half,prev+half,q+across,q-across,n)
                kit.tri("concrete",q+across,prev+half,prev+half*2.+n*lift,n)
                prev=q
                half=across
    for row:Array in HANDS:
        var t:Dictionary=plan.links[row[0]]
        var n:Vector3=t.right*row[1]
        var p:Vector3=t.s.lerp(t.e,row[2])-n*(t.width*.5-.005)+UP*row[3]
        var width:float=row[4]
        var wet:bool=row[0] in ["sill-bend","gauge-chute","out-draft","booth-trunk"]
        kit.stamp("wetprint" if wet else "injury",73,p,n,width,width*1.341,row[5],.629)
        if not wet and width>.328:_bleed(p-UP*width*.197,n,width*rng.randf_range(.752,1.61),.0032)


func _soffits() -> void:
    for key:String in ["basin-nest","nest-elbow","elbow-receivers","wire-grate","leg-wire","kitchen-seam","check-lid"]:
        var t:Dictionary=plan.links[key]
        for i in range(rng.randi_range(2,7)):
            var at:Vector3=t.s.lerp(t.e,rng.randf_range(.176,.844))
            var mid:Vector3=at+t.right*rng.randf_range(-.61,.71)+UP*(H-.006-i*.0005)
            var radius:=rng.randf_range(.142,.37)
            var angle:=rng.randf()*TAU
            var prior:Vector3=t.axis*radius
            for j in range(1,19):
                var a:=j*TAU/18.
                var ray:Vector3=t.axis*cos(a)+t.right*sin(a)*.69
                var next:=ray*rng.randf_range(.59,1.31)*radius
                if j==18:next=t.axis*radius
                kit.tri("leak",mid,mid+prior,mid+next,-UP)
                prior=next
            if i%2==0:
                kit.stamp("wetprint",73,mid-UP*.005,-UP,radius*1.464,radius*1.837,angle,.92,t.axis)


func _postcards() -> void:
    for row:Array in [[Vector3(-17.071,.0,5.298),9],[Vector3(-14.21,.0,5.308),4],
            [Vector3(-26.637,.0,13.726),4],[Vector3(31.913,.0,-5.472),3],
            [Vector3(38.511,.0,-15.937),2],[Vector3(52.317,.0,44.438),5],
            [Vector3(-.621,.0,-.533),3],[Vector3(-7.002,.0,5.486),2]]:
        for i in row[1]:
            var p:Vector3=row[0]+Vector3(rng.randfn(.0,.327),.0025+.0014*i,rng.randfn(.0,.155))
            var b:=Basis(UP,rng.randf()*TAU)
            var u:=b.x*rng.randf_range(.046,.119)
            var v:=b.z*rng.randf_range(.029,.078)
            var key:String=["scrap","papertear","paperfold"][i%3]
            var bend:=UP*rng.randf_range(.003,.011)
            kit.quad(key,p-u-v,p-v+bend,p+v+bend,p+v-u,UP)
            kit.quad(key,p+v+bend,p+u+v,p+u-v,p-v+bend,UP)
            kit.tri("paperfold",p-u-v,p-u*.736-v,p-u-v*.59+UP*.006,UP)
            if i%2==0:
                kit.stamp("graphite",77,p+u*.396+bend+UP*.001,UP,u.length()*.883,v.length()*1.747,.0,.663,-b.z)


func _shoe_marks() -> void:
    # Paired wet soles emerge from the flood, veer to the door and stop.
    for i in range(9):
        var pos:=Vector3(23.,.003,-6.571-i*.426)
        var side:=1. if i%2 else -1.
        var b:=Basis(UP,.097*side+.653*sin(i*.361))
        pos+=EAST*(.126*side+.38*sin(i*.653))
        var v:=b.z
        var u:=b.x
        var tone:="leak" if i<5 else "soot"
        for section in range(8):
            if section==2:continue
            var at:=pos+v*(.112-section*.032)
            var w:=.047 if section>3 else .033
            var d:=v*rng.randf_range(.004,.01)
            kit.quad(tone,at-u*w-d,at+u*w*.747-d,at+u*w+d,at-u*w*.673+d,UP)

