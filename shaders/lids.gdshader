shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;
uniform sampler2D pores : hint_normal, repeat_enable;
#include "res://shaders/ocular.gdshaderinc"
void vertex() {
    vec4 projected=socket_space(CUSTOM0.xyz,true);
    globe_direction=projected.xyz;
    socket_side=projected.w;
}

void fragment() {
    vec3 fine=texture(pores,UV*vec2(.73,.257)).rgb;
    float depth = UV.y+.0057*sin(UV.x*38.)+.0083*sin(UV.x*17.3)+.016*(fine.r-.5);
    float edge = 1.-smoothstep(.017,.175,depth);
    float margin = 1.-smoothstep(.006,.045,abs(depth-.063));
    float fold = sin(depth*44.+2.71*sin(4.29*UV.x)+fine.r*1.93);
    float bend = UV.x*91.+depth*2.83+1.21*sin(UV.x*38.+depth*18.57);
    float vessel = smoothstep(.853,1.,sin(bend))*(1.-.6*edge);
    float contact = smoothstep(.0,.076,depth);
    ALBEDO = mix(vec3(.166,.047,.042),vec3(.143,.019,.023),edge)
             *(.889+.883*(fine.g-.5)+.129*fold+.383*margin);
    ALBEDO *= (1.-vessel*vec3(.101,.371,.293))*(.294+.706*contact);
    ROUGHNESS=.385+.082*depth-.062*margin;
    SPECULAR=.354;
    // The exported normals follow the eyeball. Roll the last few
    // millimetres towards it to catch a damp line along either lid.
    NORMAL=normalize(NORMAL+BINORMAL*(.97*(1.-contact)-.271*margin));
    NORMAL_MAP=fine;
    NORMAL_MAP_DEPTH=1.;
    SSS_STRENGTH=.16;
    float coat=ocular_layer(ALBEDO,ROUGHNESS,NORMAL);
    NORMAL_MAP_DEPTH*=1.-.77*coat;
    SPECULAR=mix(SPECULAR,.5,coat);
    CLEARCOAT=mix(.127+.202*margin,.439,coat);
    CLEARCOAT_ROUGHNESS=mix(.59-.125*margin,.375,coat);
}
