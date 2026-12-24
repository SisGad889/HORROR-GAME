shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

uniform sampler2D grain : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D strata : filter_linear_mipmap_anisotropic, repeat_enable;
varying float height;

void vertex() {
    height=VERTEX.y;
}

void fragment() {
    vec3 n=texture(grain,UV*3.47).rgb;
    vec3 v=texture(strata,UV*1.14).rgb;
    float base=1.-smoothstep(.0008,.0174,height+.004*(n.r-.5));
    float stone=clamp(.721+.52*n.g+.37*(v.r-.55)+.247*(n.b-.45),.464,1.526);
    ALBEDO=pow(COLOR.rgb,vec3(2.2))*stone*(1.-.395*base);
    ROUGHNESS=.862-.098*n.r-.304*base;
    SPECULAR=.224+.248*base;
    AO=.985-.412*base;
    AO_LIGHT_AFFECT=.674;
}
