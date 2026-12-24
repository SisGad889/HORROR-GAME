shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;
#include "res://shaders/blood_color.gdshaderinc"
uniform sampler2D worn : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D hide_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float edge_wet = 0.0;
#include "res://combat/return_light.gdshaderinc"
uniform float age = 0.0;
uniform float cut_length = .13;

varying vec3 rest;

void vertex() {
    rest=VERTEX;
}

void fragment() {
    int m=int(floor(UV2.x*16.+.5));
    float wear=UV2.y;
    vec3 base=COLOR.rgb;
    vec3 marks=texture(worn,UV*.79).rgb;
    vec3 grit=texture(hide_normal,UV*1.78).rgb;
    float scratch=smoothstep(.22,.71,marks.b);
    float bright=smoothstep(.46,.93,.62*marks.g+.68*wear+.04*scratch);
    float exposed=clamp(bright*.64+scratch*.393,.0,.92);
    vec3 c=base*(.653+.659*marks.r);
    float rough=.414+.29*(marks.g-.45);
    float metal=.79;
    float depth=.139;
    vec2 bump=vec2(0.);
    if (m==0 || m==13 || m==14) {
        vec3 rust=vec3(.113,.039,.014);
        float oxide=smoothstep(.521,.84,marks.r)*.237;
        c=mix(c,rust,oxide);
        vec3 edge=vec3(.342,.312,.264);
        c=mix(c,edge,exposed*(m==14?.52:.94));
        rough+=.04+.115*oxide-.11*exposed;
        metal=m==14?.655:.84;
        vec2 st=vec2(UV.x*.281,UV.y*5.42);
        vec3 brushing=texture(worn,st).rgb;
        c*=.81+brushing.g*.36;
        bump.y=(brushing.r-.51)*.141;
    } else if (m==1 || m==2 || m==9 || m==10 || m==12) {
        vec2 st=vec2(UV.x*.043,UV.y*4.616);
        vec3 steel=texture(worn,st+vec2(.127,.278)).rgb;
        c*=.65+.74*steel.r;
        c+=vec3(.181,.153,.127)*(exposed+.24*steel.b);
        metal=.872;
        rough=.364+.162*(marks.g-.41)+.082*steel.b-.033*wear;
        bump.y=(steel.g-.5)*.117;
        depth=.138;
        if (m==10) {
            rough=.148+.11*marks.r;
            c*=1.24;
        }
    } else if (m==3 || m==8) {
        c*=.7+.61*marks.g;
        rough=.69;
        metal=m==8?.57:.125;
        depth=.418;
    } else if (m==4 || m==11) {
        vec3 plank=texture(worn,UV*vec2(.28,3.8)).rgb;
        float fibre=sin((UV.y+.17*marks.g)*241.)*.027;
        c*=.651+.49*plank.r+fibre;
        c+=vec3(.042,.022,.009)*exposed;
        rough=.53+.112*marks.g;
        metal=.01;
        if (m==11) {
            vec2 cut=vec2(UV.x+.48*UV.y,UV.x-.48*UV.y)*186.;
            vec2 grain=cos(cut);
            float pattern=.36*(grain.x+grain.y)+.65;
            c*=.47+pattern*.65;
            bump+=sin(cut)*.38;
            rough+=.09;
        }
        depth=.47;
    } else if (m==5 || m==6) {
        EMISSION=c*(m==5?.096:.41);
        rough=.41;
        metal=.085;
    } else {
        c*=.44+.43*marks.b;
        rough=.52;
        metal=.48;
    }
    if (edge_wet>.0 && (m==9 || m==10 || m==1)) {
        float reach=cut_length-clamp(rest.z+.219,-.03,.34);
        float vein=.41*marks.b+.64*marks.r+.27*marks.g;
        float region=reach+.076*(vein-.59)+.013*sin(371.*rest.y+7.*marks.g);
        float stain=smoothstep(-.012,.003,region)*edge_wet;
        stain=max(stain,edge_wet*smoothstep(.7,.91,marks.g)*smoothstep(-.116,-.036,region));
        vec3 fluid=blood_pigment(.063+.46*stain+.359*marks.r+.068*sin(rest.z*115.));
        c=mix(c,fluid,stain);
        metal*=1.-stain;
        depth*=1.-stain*.83;
        rough=mix(rough,.116+.157*min(1.,age*.039),stain);
        CLEARCOAT=.68*stain;
        CLEARCOAT_ROUGHNESS=.436;
    }
    vec3 perturb=normalize(NORMAL + (TANGENT*(grit.x-.5+bump.x)+BINORMAL*(grit.y-.5+bump.y))*depth);
    EMISSION+=bounce(VERTEX,perturb,VIEW,c,rough,metal,bright);
    NORMAL_MAP=vec3(grit.xy+bump,grit.z);
    NORMAL_MAP_DEPTH=depth;
    ALBEDO=c;
    METALLIC=metal;
    ROUGHNESS=clamp(rough+.046,.227,.946);
    SPECULAR=.494;
}
