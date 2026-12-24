shader_type spatial;
render_mode diffuse_burley,specular_schlick_ggx;
#include "res://combat/return_light.gdshaderinc"
#include "res://shaders/blood_color.gdshaderinc"
uniform sampler2D base_map : source_color,filter_linear_mipmap_anisotropic,repeat_enable;
uniform sampler2D metalwork : hint_normal,filter_linear_mipmap_anisotropic,repeat_enable;
uniform sampler2D wear : filter_linear_mipmap,repeat_enable;
uniform bool cartridge=false;
uniform float smear=0.;

void fragment() {
    vec3 raw=texture(base_map,UV).rgb;
    vec3 normal=texture(metalwork,UV).rgb;
    vec3 ages=texture(wear,UV*2.91).rgb;
    float warm=smoothstep(.004,.069,raw.r-raw.b);
    // Nickel, inlay and stock share one diffuse sheet.
    float metal=cartridge?.83:mix(.853,.033,warm);
    float rough=cartridge?.286:mix(.318,.561,warm);
    vec3 c=raw*mix(1.31,1.,warm);
    rough=clamp(rough+(ages.r-.51)*.133,.176,.871);
    float grime=0.;
    if (smear>.0) {
        float curve=ages.g+.38*ages.b+.167*ages.r;
        grime=smoothstep(1.13-.46*smear,1.272-.49*smear,curve);
        c=mix(c,blood_pigment(.216+.476*ages.g),grime);
        metal*=1.-grime;
        rough=mix(rough,.17,grime);
    }
    vec3 perturbed=normalize(NORMAL+TANGENT*(normal.x-.5)*1.77+BINORMAL*(normal.y-.5)*1.77);
    vec3 return_=bounce(VERTEX,perturbed,VIEW,c,rough,metal,.392);
    EMISSION=return_*.937;
    NORMAL_MAP=normal;
    NORMAL_MAP_DEPTH=1.;
    ROUGHNESS=clamp(rough+.043,.223,.97);
    SPECULAR=.413;
    ALBEDO=c;
    METALLIC=metal;
    CLEARCOAT=.084+.118*warm+.287*grime;
    CLEARCOAT_ROUGHNESS=max(.405,rough*.88);
}

