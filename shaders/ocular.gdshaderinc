#include "res://shaders/blood_color.gdshaderinc"
uniform bool eye_wet=false;
uniform vec3 sockets[2];
uniform vec4 ocular_turn[6];
uniform sampler2D eye_film : hint_default_black, repeat_disable, filter_linear;
varying vec3 globe_direction;
varying flat float socket_side;

vec4 socket_space(vec3 rest, bool lid) {
    int side=int(rest.x>0.);
    vec3 n=rest-sockets[side];
    int part=lid?(n.y>0.?1:2):0;
    vec4 q=ocular_turn[3*side+part];
    return vec4(n+2.*cross(q.xyz,cross(q.xyz,n)+q.w*n),float(side));
}

// Azimuthal equidistant projection leaves the visible cornea continuous
// while the pupil rotates or the upper and lower margins slide past it.
float ocular_layer(inout vec3 tint,inout float roughness,inout vec3 norm) {
    if (!eye_wet) return 0.;
    vec3 n=normalize(globe_direction);
    float d=max(.00001,length(n.xy));
    vec2 st=n.xy*vec2(1.,-1.)*(atan(d,n.z)/d)/3.42+.5;
    st=clamp(st,vec2(.004),vec2(.996));
    st.x=(st.x+socket_side)*.5;
    vec2 w=sin(n.xy*35.+n.yx*19.)*.0013+sin(n.yx*58.1+n.xy*74.)*.000869;
    float h=texture(eye_film,st+w).r*smoothstep(-.09,.15,n.z);
    float a=smoothstep(.119,.674,h);
    vec3 red=blood_pigment(.032+.663*h);
    tint=mix(tint*exp(-vec3(2.66,9.76,8.22)*h),red,a);
    roughness=mix(roughness,.182+.053*h,a);
    vec2 lip=vec2(dFdx(h),dFdy(h));
    norm=normalize(norm+vec3(-lip*.628,0.));
    return a;
}
