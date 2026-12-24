extends Node
## Mobile surfaces remain lit by all sources. Omit only the depth draws
## into stationary lamps whose light volume cannot see their bounds.
var reach:=LampReach.new()
var trauma:Node
var debris:Node
var gate:Node
var parts:Node
var mobile_layer:int
var watched:Dictionary[MeshInstance3D,bool]={}


func setup(stage:Node,blocks:Node,moving:int) -> bool:
    if not reach.setup(blocks.get_meta(&"coverage"),moving):return false
    trauma=stage.get_node("Trauma")
    debris=stage.get_node("Debris")
    gate=stage.get_node("Breach")
    trauma.reach=reach
    stage.ready.connect(activate.bind(stage,moving))
    return true


func activate(stage:Node,moving:int) -> void:
    name="CasterVisibility"
    stage.add_child(self)
    process_priority=130
    parts=trauma.pieces
    mobile_layer=moving
    # The static reflection capture already contains the backdrop bit on
    # every piece of scenery, including the shadow-only batches.
    for light:Light3D in stage.find_children("*","Light3D",true,false):
        if light.light_cull_mask&1:light.light_cull_mask|=moving
    # Each shadow pass tests camera, instance and caster bits together.
    # Only the probe, never the main camera, uses the shared backdrop bit.
    var backdrop:int=stage.get_node("Reflections").BACKDROP
    var camera:Camera3D=stage.get_node("Player/Eyes")
    camera.cull_mask&=~backdrop
    var fixed:int=stage.get_node("Corridor/StaticCasters").get_meta(&"fixed")
    for light:Light3D in stage.get_node("Corridor/Luminaires").get_children():
        light.layers|=backdrop
        light.shadow_caster_mask|=backdrop
        # A moving surface invalidates every paired shadow atlas, even if the
        # caster mask rejects it. Pair stationary lamps by their own channels.
        var assigned:=light.shadow_caster_mask&fixed
        if light.shadow_enabled and assigned:
            light.light_cull_mask=(light.light_cull_mask&~(fixed|moving))|assigned
    for group in [debris,gate,parts]:
        for child in group.find_children("*","MeshInstance3D",true,false):
            track(child)
    get_tree().node_added.connect(track)
    get_tree().node_removed.connect(untrack)


func track(node:Node) -> void:
    if not node is MeshInstance3D:return
    var item:=node as MeshInstance3D
    if item.cast_shadow==GeometryInstance3D.SHADOW_CASTING_SETTING_OFF:return
    # Splitting a pallet reparents each slat. It re-enters the tree carrying
    # its previous mobile mask and must keep following the lamps as it moves.
    if item.layers!=1 and (item.layers&mobile_layer)==0:return
    if debris.is_ancestor_of(item) or gate.is_ancestor_of(item) or parts.is_ancestor_of(item):
        watched[item]=true
        reach.watch(item)


func untrack(node:Node) -> void:
    if node is MeshInstance3D and watched.erase(node):reach.forget(node)


func _process(_dt:float) -> void:
    if not trauma.hero_visible:
        var masks:=reach.pose(trauma.actor.pose.frames)
        for i in masks.size():
            var piece:MeshInstance3D=trauma.cuts[i]
            if piece.layers!=masks[i]:piece.layers=masks[i]
    reach.update_moving()
