shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

#include "sediment.gdshaderinc"
#include "limewash.gdshaderinc"

uniform bool loose_edges = false;
varying vec3 pos;
varying vec3 face;
varying vec2 chart;

void vertex() {
    pos = (MODEL_MATRIX * vec4(VERTEX,1.)).xyz;
    face = MODEL_NORMAL_MATRIX * NORMAL;
    chart = loose_edges ? UV : plaster_chart(pos,face);
}

void fragment() {
    vec2 st = chart*1.117 + .073;
    vec3 chips = texture(aggregate,st).rgb;
    vec2 stone_normal = texture(grain,st).rg-.5;
    vec2 flake = loose_edges ? vec2(COLOR.r,1.) : vec2(0.);
    float coat;
    vec3 ray=vec3(-dot(VIEW,TANGENT),dot(VIEW,BINORMAL),dot(VIEW,NORMAL));
    lime_surface(chart,pos.y,ray,chips,stone_normal,flake,ALBEDO,ROUGHNESS,SPECULAR,NORMAL_MAP,AO,coat);
    NORMAL_MAP_DEPTH = 1.;
    AO_LIGHT_AFFECT = .48;
    if (loose_edges) {
        ALBEDO *= COLOR.g;
    }
    if (pos.y < .84) {
        vec2 uv_floor = pos.xz - normalize(face.xz+vec2(.0001))*pos.y;
        damp_edge(uv_floor,max(.0,pos.y),1.,ALBEDO,ROUGHNESS,SPECULAR,NORMAL_MAP,NORMAL_MAP_DEPTH);
    }
}
