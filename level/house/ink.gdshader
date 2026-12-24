shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
uniform sampler2D lettering : filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D chips : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D pores : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
varying vec3 xyz;
void vertex(){
    xyz=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
}
void fragment(){
    vec2 uv=vec2(xyz.x+xyz.z*.926,xyz.y+xyz.z*.524);
    float mark=texture(lettering,UV).r;
    vec3 salt=texture(chips,uv*1.673).rgb;
    vec3 pore=texture(pores,uv*1.035).rgb;
    float wear=UV2.y;
    float cut=.33+wear*((salt.r-.47)*.83+(salt.b-.518)*.94+abs(pore.g-.5)*.81);
    if(mark<clamp(cut,.041,.989))discard;
    vec3 tint=pow(max(COLOR.rgb,vec3(.001)),vec3(2.2));
    float metallic=COLOR.a;
    float splatter=1.-smoothstep(.0,.019,tint.g);
    ALBEDO=tint*mix(.523,1.26,salt.g)*mix(.61,1.,mark);
    ROUGHNESS=clamp(fract(UV2.x)/.85+.246*(.5-salt.g),.327,.925);
    SPECULAR=mix(.313,.468,splatter);
    NORMAL_MAP=pore;
    NORMAL_MAP_DEPTH=mix(1.13,.53,splatter);
    METALLIC=metallic;
}
