shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
#include "res://shaders/coating.gdshaderinc"
#include "res://shaders/limewash.gdshaderinc"
uniform sampler2D stone : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D pores : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D dirt : filter_linear_mipmap_anisotropic, repeat_enable;
uniform float broken = 0.;

void vertex() {
    local_point=VERTEX;
    local_normal=NORMAL;
}

float stencil(vec2 p) {
    // A chipped boiler-room number, with bridges left by the stencil.
    vec2 h=(p-vec2(.65,1.84))*vec2(1.11,1.);
    vec2 q=abs(h+vec2(.203,0.));
    float oval=length(max(q-vec2(.066,.143),0.));
    float zero=abs(oval-.083)-.038;
    float bridge=.012-min(abs(h.y),q.x+.004);
    zero=max(zero,bridge);
    vec2 v=h-vec2(.226,.0);
    float bar=max(abs(v.x)-.164,abs(v.y-.224)-.039);
    float slash=max(abs(v.x-.014-.408*v.y)-.046,abs(v.y+.034)-.227);
    float seven=max(min(bar,slash),.009-abs(v.y-.058));
    return 1.-smoothstep(-.003,.003,min(zero,seven));
}

void fragment() {
    vec3 fleck=texture(dirt,UV*3.86).rgb;
    float rough=.82;
    float spec=.414;
    float ao=.92;
    vec3 base;
    vec3 bump;
    if (COLOR.r<.25) {
        vec2 chart=plaster_chart(vec3(UV,0.),local_normal);
        vec2 st=chart*1.117+.073;
        vec3 chips=texture(stone,st).rgb;
        vec2 rock=texture(pores,st).rg-.5;
        float coat;
        vec3 ray=vec3(-dot(VIEW,TANGENT),dot(VIEW,BINORMAL),dot(VIEW,NORMAL))*vec3(local_normal.z,local_normal.z,1.);
        lime_surface(chart,UV.y,ray,chips,rock,vec2(0.),base,rough,spec,bump,ao,coat);
        float stamp=stencil(UV+.006*(fleck.rg-.5));
        float paint=stamp*smoothstep(.227,.453,fleck.b)*step(0.,local_normal.z)*coat;
        base=mix(base,base*vec3(.435,.097,.046),paint);
        float loss=(1.-smoothstep(.0,.017+.061*fleck.r,COLOR.g))*broken;
        base=mix(base,vec3(.164,.141,.113)*(.42+fleck.g),loss);
    } else {
        vec2 st=UV*1.76;
        vec3 grit=texture(stone,st).rgb;
        float lime=1.-step(.7,COLOR.r);
        vec3 grain=mix(vec3(.46,.382,.312),vec3(.91,.858,.721),lime);
        float chips=smoothstep(.57,.74,fleck.g);
        base=grit*grain*(.612+fleck.b*.92+chips*.731);
        rough=.92;
        bump=texture(pores,st).rgb;
    }
    if (stained) {
        vec2 wet=film_at(local_point,local_normal);
        float w=smoothstep(.034,.371,wet.r);
        base=mix(base,coating_tint(wet,fleck.r),w);
        rough=mix(rough,.446-.35*wet.y,w);
    }
    ALBEDO=base;
    ROUGHNESS=rough;
    SPECULAR=spec;
    AO=ao;
    AO_LIGHT_AFFECT=.48;
    NORMAL_MAP=bump;
    NORMAL_MAP_DEPTH=COLOR.r<.25?1.:1.75;
}
