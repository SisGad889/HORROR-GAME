shader_type spatial;
render_mode diffuse_burley,specular_schlick_ggx,cull_disabled;
#include "res://combat/return_light.gdshaderinc"
#include "res://shaders/blood_color.gdshaderinc"

// The source uses KHR_materials_pbrSpecularGlossiness. RGB is sRGB,
// glossiness is stored in the linear alpha channel.
uniform sampler2D diffuse_map : source_color,filter_linear_mipmap_anisotropic,repeat_disable;
uniform sampler2D normal_map : hint_normal,filter_linear_mipmap_anisotropic,repeat_disable;
uniform sampler2D reflectance_map : source_color,filter_linear_mipmap_anisotropic,repeat_disable;
uniform sampler2D cavity_map : hint_default_white,filter_linear_mipmap_anisotropic,repeat_disable;
uniform sampler2D spatters : hint_default_white,filter_linear_mipmap_anisotropic,repeat_disable;
uniform bool fabric=false;
uniform float smear=0.;

void fragment() {
    vec3 base=texture(diffuse_map,UV).rgb;
    vec3 bump=texture(normal_map,UV).rgb;
    vec4 reflectance=texture(reflectance_map,UV);
    vec3 f0=reflectance.rgb*(fabric?.13257183:1.);
    float gloss=reflectance.a;
    float spec=max(f0.r,max(f0.g,f0.b));
    float metal=fabric?0.:smoothstep(.05,.20,spec);
    float cavity=fabric?texture(cavity_map,UV).r:1.;
    float rough=clamp(1.-gloss,.215,.91);
    vec3 surface=mix(base,f0,metal);
    if(fabric) {
        surface*=vec3(1.21,1.235,1.24)*mix(.74,1.,cavity);
        rough=max(rough,.385);
    }
    float wet=0.;
    if (smear>.0001) {
        vec2 st=fract(UV*1.727+vec2(.326,.031))*.497+.002;
        vec4 blood=texture(spatters,st);
        wet=smoothstep(.86-smear*.416,1.155-smear*.377,blood.a+.14*bump.r);
        wet*=min(1.,smear*2.1);
        surface=mix(surface,blood_pigment(.163+.69*blood.a+.099*bump.g),wet);
        rough=mix(rough,.187,wet);
    }
    vec3 n=FRONT_FACING?NORMAL:-NORMAL;
    vec3 micro=normalize(n+.65*(TANGENT*(bump.r-.5)+BINORMAL*(bump.g-.5)));
    NORMAL=n;
    NORMAL_MAP=bump;
    NORMAL_MAP_DEPTH=(fabric?.835:.921)*(1.-wet*.65);
    ALBEDO=surface;
    AO=cavity;
    AO_LIGHT_AFFECT=.29;
    METALLIC=metal;
    SPECULAR=clamp(spec/.095,.21,.537);
    ROUGHNESS=clamp(rough+.044,.25,.965);
    CLEARCOAT=wet*.443;
    CLEARCOAT_ROUGHNESS=.413;
    EMISSION=bounce(VERTEX,micro,VIEW,surface,rough,metal,gloss);
}

