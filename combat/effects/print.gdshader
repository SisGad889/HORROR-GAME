shader_type spatial;
render_mode depth_draw_never, cull_back, diffuse_burley, specular_schlick_ggx;
#include "res://shaders/blood_color.gdshaderinc"
#include "res://combat/effects/splatter.gdshaderinc"
uniform sampler2D atlas : filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D micro : filter_linear_mipmap,repeat_enable;
uniform sampler2D distance_buffer : hint_depth_texture,filter_nearest,repeat_disable;
uniform float time;
varying flat vec4 stamp;
varying flat vec4 pattern;
varying vec3 world;

void vertex() {
    stamp=INSTANCE_CUSTOM;
    pattern=COLOR;
    world=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
}

void fragment() {
    float raw=textureLod(distance_buffer,SCREEN_UV,0.).x;
    vec4 projected=INV_PROJECTION_MATRIX*vec4(SCREEN_UV*2.-1.,raw,1.);
    float gap=(-projected.z/max(.000001,projected.w)+VERTEX.z)*abs(dot(NORMAL,VIEW));
    if (gap<-.00043 || gap>.014) discard;
    vec2 p=UV;
    if (pattern.z>.5) p.x=1.-p.x;
    float age=max(.0,time-stamp.z);
    float quadrant=stamp.x;
    vec2 flow=vec2(.5);
    float spread=smoothstep(.0,.089,age);
    if (quadrant==1.) flow.x=.128;
    if (quadrant==2.) flow.y=.286;
    vec3 grain=texture(micro,vec2(world.x+world.z*.859,world.y+world.z*.678)*3.12).rgb;
    p=(p-flow)/(vec2(.69)+.31*spread)+flow;
    p+=.021*(grain.rg-.5)+.011*vec2(sin(p.y*23.+pattern.x*8.),cos(p.x*19.+pattern.y*7.));
    float advance=1.;
    if (quadrant==2.) {
        float run=.367+.756*smoothstep(.0,.796+pattern.y,age);
        advance=1.-smoothstep(run-.04,run+.028,p.y);
    }
    vec2 ink=wet_print(atlas,p,quadrant,dFdx(p),dFdy(p));
    if (ink.x<.012) discard;
    float freshness=1.-smoothstep(4.,38.+pattern.x*19.,age);
    float wet=ink.y*advance;
    vec3 c=blood_pigment(wet*(.79+.2*grain.b));
    ALBEDO=mix(vec3(.016,.00059,.00104),c,freshness)*(.677+.76*grain.r);
    ALPHA=advance*clamp(ink.x*(1.094+pattern.y*.234),.0,1.)*stamp.y;
    vec2 slope=vec2(dFdx(wet),dFdy(wet));
    NORMAL=normalize(NORMAL-vec3(slope,0.)*.29+TANGENT*.158*(grain.g-.51)+BINORMAL*.14*(grain.r-.5));
    ROUGHNESS=mix(.51,.201,clamp(freshness*1.04,.0,1.))+.137*grain.g;
    CLEARCOAT=.28*freshness*wet;
    CLEARCOAT_ROUGHNESS=.238;
    SPECULAR=.358;
}
