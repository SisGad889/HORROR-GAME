shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
#include "res://shaders/coating.gdshaderinc"
uniform sampler2D metal : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D pits : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D oxide : filter_linear_mipmap_anisotropic, repeat_enable;

void vertex() {
    local_point=VERTEX;
    local_normal=NORMAL;
}

void fragment() {
    vec3 surface=texture(oxide,UV*3.1).rgb;
    vec3 scratches=texture(metal,UV*2.7).rgb;
    vec3 grain=texture(oxide,UV*13.4).rgb;
    float rust=smoothstep(.31,.82,surface.g+.39*(grain.r-.5));
    float wear=smoothstep(.54,.82,grain.g*.426+surface.g*.57);
    vec3 paint=COLOR.rgb*(.584+.419*surface.r);
    vec3 raw=mix(vec3(.341,.317,.269),vec3(.118,.042,.009),rust);
    ALBEDO=mix(paint,raw,wear)*(.473+scratches*1.35);
    METALLIC=.624-.316*rust+.116*wear;
    ROUGHNESS=.324+.48*rust;
    if (stained) {
        vec2 wet=film_at(local_point,local_normal);
        float coverage=smoothstep(.034,.371,wet.r);
        ALBEDO=mix(ALBEDO,coating_tint(wet,grain.r),coverage);
        ROUGHNESS=mix(ROUGHNESS,.446-.35*wet.y,coverage);
        METALLIC*=1.-coverage;
    }
    NORMAL_MAP=texture(pits,UV*3.1).rgb;
    NORMAL_MAP_DEPTH=.74;
}
