shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
#include "res://shaders/coating.gdshaderinc"

void vertex() {
    local_point=VERTEX;
    local_normal=NORMAL;
    VERTEX+=NORMAL*.0021;
}
void fragment() {
    vec2 paint=film_at(local_point,normalize(local_normal));
    if (paint.x<.117) discard;
    ALBEDO=coating_tint(paint,.52);
    SPECULAR=.476;
    ROUGHNESS=mix(.453,.185,paint.y);
    CLEARCOAT=.418*paint.y;
    CLEARCOAT_ROUGHNESS=.243;
}
