#include "res://shaders/blood_color.gdshaderinc"
// The same material charts as Coating::stain. Six signed box faces, or
// one periodic cylindrical chart and two circular ends. RG = total and wet.
uniform sampler2D coating_map : filter_linear, repeat_disable;
uniform vec4 charts[6];
uniform vec3 half_size = vec3(.5);
uniform bool cylinder = false;
uniform bool stained = false;
varying vec3 local_point;
varying vec3 local_normal;

vec2 film_at(vec3 p, vec3 n) {
    vec3 a=abs(n);
    vec3 q=p/(2.*half_size)+vec3(.5);
    vec2 uv;
    int k;
    if (cylinder && a.y<.7071) {
        k=0;
        uv=vec2(atan(p.z,p.x)/6.28318530718+.5,q.y);
    } else if (cylinder || (a.y>=a.x && a.y>=a.z)) {
        k=n.y>=0.?2:3;
        uv=q.xz;
    } else if (a.x>=a.z) {
        k=n.x>=0.?0:1;
        uv=q.zy;
    } else {
        k=n.z>=0.?4:5;
        uv=q.xy;
    }
    vec4 r=charts[k];
    return texture(coating_map,r.xy+r.zw*clamp(uv,vec2(.0),vec2(1.))).rg;
}
vec3 coating_tint(vec2 amount, float grain) {
    vec3 dye=blood_pigment(.119+.562*amount.x+.28*amount.y);
    return mix(vec3(.012,.00062,.00086),dye,.29+.71*smoothstep(.03,.47,amount.y))*(.79+.27*grain);
}
