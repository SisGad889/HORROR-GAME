extends Control
## Painted stencil. Each cut bridges the island inside the letter to the sheet.
const CUTS:=[
    [0,0, 62,0, 62,100, 43,100, 43,17, 19,17, 19,100, 0,100],
    [104,0, 104,17, 96,17, 92,21, 92,79, 96,83, 104,83, 104,100, 86,100, 73,87, 73,13, 86,0],
    [108,0, 126,0, 139,13, 139,87, 126,100, 108,100, 108,83, 116,83, 120,79, 120,21, 116,17, 108,17],
    [148,83, 155,83, 166,0, 189,0, 189,17, 182,17, 173,83, 189,83, 189,100, 165,100, 165,112, 148,112],
    [193,0, 217,0, 217,83, 224,83, 224,112, 207,112, 207,100, 193,100, 193,83, 198,83, 198,17, 193,17],
    [234,0, 253,0, 253,100, 234,100],
    [257,0, 285,0, 297,12, 297,40, 288,49, 298,59, 298,88, 286,100, 257,100, 257,83, 275,83, 279,79,
        279,61, 275,57, 257,57, 257,41, 274,41, 278,37, 278,21, 274,17, 257,17],
    [306,100, 327,0, 354,0, 375,100, 355,100, 340,21, 325,100],
    [333,63, 345,63, 348,79, 330,79],
    [379,100, 397,0, 447,0, 447,100, 428,100, 428,17, 412,17, 399,100]
]


func _ready() -> void:
    mouse_filter=Control.MOUSE_FILTER_IGNORE
    custom_minimum_size=Vector2(554.,140.)
    size_flags_horizontal=Control.SIZE_SHRINK_BEGIN
    var ink:=ShaderMaterial.new()
    ink.shader=preload("res://ui/patina.gdshader")
    ink.set_shader_parameter("abrasion",preload("res://assets/player/Abrasion.jpg"))
    material=ink


func _draw() -> void:
    draw_set_transform(Vector2.ZERO,0.,Vector2.ONE*size.x/447.)
    for contour in CUTS:
        var polygon:=PackedVector2Array()
        for i in range(0,contour.size(),2):
            polygon.append(Vector2(contour[i],contour[i+1]))
        draw_colored_polygon(polygon,Color("f6f1e4"))
