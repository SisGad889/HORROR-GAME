shader_type spatial;
#include "res://shaders/highlights.gdshaderinc"
render_mode diffuse_burley, specular_schlick_ggx;
uniform sampler2D finish : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D relief : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D arm : filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec3 tint : source_color = vec3(1.,1.,1.);
uniform bool cylindrical = false;
uniform float frequency = 1.;
varying vec2 mapped;
void vertex() {
    vec3 dims = vec3(length(MODEL_MATRIX[0].xyz),length(MODEL_MATRIX[1].xyz),length(MODEL_MATRIX[2].xyz));
    vec2 scale = vec2(length(TANGENT*dims),length(BINORMAL*dims));
    if (cylindrical) {
        scale = vec2(3.14159*dims.x, dims.y * 2.);
    }
    mapped = UV * scale * frequency + MODEL_MATRIX[3].xz*.71;
}
void fragment() {
    vec3 mask = texture(arm,mapped).rgb;
    ALBEDO = texture(finish,mapped).rgb * tint * (cylindrical ? 1.362 : 1.);
    vec3 flake=texture(relief,mapped).rgb;
    float finish_rough=clamp(mask.g-(cylindrical?.045:.025),.308,.9);
    ROUGHNESS=filtered_roughness(finish_rough,NORMAL,(flake.xy-.5)*1.6);
    SPECULAR=.424;
    METALLIC = mask.b*(cylindrical ? .901 : 1.);
    AO = mask.r;
    NORMAL_MAP = flake;
    NORMAL_MAP_DEPTH = .8;
}
