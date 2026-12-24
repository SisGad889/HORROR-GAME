extends SceneTree
## Render the startup mark at its native resolution, using the menu fonts.

class Mark extends Control:
    const MONO=preload("res://ui/fonts/JetBrainsMono-Medium.ttf")
    const AMBER=Color("dfaa72")
    const BONE=Color("ede6d8")

    func _draw() -> void:
        var type:=FontVariation.new()
        type.base_font=preload("res://ui/fonts/Rubik.ttf")
        type.variation_opentype={0x77676874:570.}
        # A cellar opening with four treads.
        draw_polyline(PackedVector2Array([Vector2(224,74),Vector2(224,14),Vector2(282,14),Vector2(282,74)]),AMBER,3.,true)
        for i in 4:
            draw_line(Vector2(224+i*12,74-i*9),Vector2(274,74-i*9),AMBER,3.,true)
        draw_string(type,Vector2(0,141),"П О Д В А Л",HORIZONTAL_ALIGNMENT_CENTER,512,37,BONE)
        draw_string(MONO,Vector2(0,185),"Загрузка…",HORIZONTAL_ALIGNMENT_CENTER,512,17,AMBER)
        draw_string(MONO,Vector2(0,234),"NVIDIA RTX™   /   NVIDIA DLSS Super Resolution",HORIZONTAL_ALIGNMENT_CENTER,512,13,Color("a49c93"))


func _initialize() -> void:
    await process_frame
    var vp:=SubViewport.new()
    vp.size=Vector2i(512,258)
    vp.transparent_bg=true
    vp.render_target_update_mode=SubViewport.UPDATE_ALWAYS
    root.add_child(vp)
    vp.add_child(Mark.new())
    await process_frame
    await RenderingServer.frame_post_draw
    var err:=vp.get_texture().get_image().save_png("res://ui/startup.png")
    vp.free()
    quit(err)

