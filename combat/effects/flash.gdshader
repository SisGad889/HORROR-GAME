shader_type spatial;
render_mode unshaded, cull_front, blend_add, depth_draw_never, depth_test_disabled, shadows_disabled, fog_disabled;

uniform sampler2D distance_buffer : hint_depth_texture, filter_nearest, repeat_disable;
uniform sampler2D field : filter_linear_mipmap,repeat_enable;
uniform float time = .0;
uniform float spark = .0;
uniform float pressure = 1.;
uniform float phase = .0;

varying vec3 box;
varying flat vec3 source;
varying flat mat3 to_view;

void vertex() {
    // Unit box. The nozzle is at z=+0.48. z decreases towards the target.
    box=VERTEX;
    source=inverse(MODELVIEW_MATRIX)[3].xyz;
    to_view=mat3(MODELVIEW_MATRIX);
}

float plume(vec3 p,float w) {
    float z=.48-p.z;
    float length_now=.43+.53*smoothstep(.0,.244,time)-.26*smoothstep(.39,1.,time);
    float t=z/length_now;
    // Both terms are exactly zero outside this interval. Even the darkest
    // blue texel and brightest ring can move the flame edge by only .3463.
    if (z<=-.007 || t>=1.347) return 0.;
    float shape=smoothstep(.0,.182,t)*(1.-smoothstep(.261,.971,t));
    // Bound the lobes before fetching noise or evaluating angular harmonics.
    // max(lobe)<.501, max(speed)=1.233, lateral offset <= .037*abs(z).
    float bound=1.234*(.022+.501*shape*(.64+.57*time));
    if (t<.784) bound=max(bound,.083+.068*t);
    bound+=.037*abs(z)+.0001;
    if (dot(p.xy,p.xy)>bound*bound) return 0.;
    vec2 xy=p.xy+vec2(.027*sin(z*9.1+phase),.025*cos(z*12.7-phase))*z;
    float radial=length(xy);
    float a=atan(xy.y,xy.x+.00001)+phase;
    // The small inner cone opens into a broader asymmetric front.
    vec3 n=textureLod(field,vec2(p.x*1.14+z*.71,p.y*1.43-z*.57+time*.33)+spark,.0).rgb;
    float ring=textureLod(field,p.xy*2.7+vec2(phase,z-time*1.68),.3).g;
    float tip=pow(max(.0,.48+.49*cos(a*5.+sin(a*7.+phase)+z*3.1)),4.);
    float fan=.285*tip+.044*max(.0,sin(a*11.37+3.1*n.g));
    float lobe=.147+.056*sin(2.*a)+fan;
    float width=.022+lobe*shape*(.64+.57*time);
    float speed=.123+n.r*.84+ring*.27;
    float fire=1.-smoothstep(.48,1.,radial/max(.003,width*speed));
    float edge=t+.183*(n.b-.5)+.52*(.51-ring)+.51*radial;
    float jet=1.-smoothstep(.015,.083+.068*t,radial);
    float bright=fire*(.18+.82*smoothstep(.19,.62,n.g))*(1.-smoothstep(.362,1.,edge));
    float blast=jet*(1.-smoothstep(.1,.784,t+.37*n.b));
    return max(.0,bright+blast*1.31)*smoothstep(-.007,.036,z)*(1.-smoothstep(.53,1.05,w));
}

void fragment() {
    vec3 ray=normalize(box-source);
    vec3 inv=sign(ray)/max(abs(ray),vec3(.000001));
    vec3 a=(-vec3(.5)-source)*inv,b=(vec3(.5)-source)*inv;
    vec3 lo=min(a,b),hi=max(a,b);
    float near_t=max(.0,max(max(lo.x,lo.y),lo.z));
    float far_t=min(min(hi.x,hi.y),hi.z);
    float raw=textureLod(distance_buffer,SCREEN_UV,.0).r;
    vec4 depth=INV_PROJECTION_MATRIX*vec4(SCREEN_UV*2.-1.,raw,1.);
    float scene=-depth.z/max(.000001,depth.w);
    far_t=min(far_t,scene/max(.00001,-(to_view*ray).z));
    if (near_t>=far_t) discard;
    float delta=(far_t-near_t)/19.;
    float jitter=fract(52.982*.01+dot(FRAGCOORD.xy,vec2(.2387,.37461)));
    vec3 p=source+ray*(near_t+jitter*delta);
    float density=0.;
    for (int i=0;i<19;++i) {
        density+=plume(p,time);
        p+=ray*delta;
    }
    density*=delta*pressure;
    float hot=smoothstep(.056,.332,density);
    vec3 gas=mix(vec3(1.,.112,.004),vec3(1.,.593,.102),smoothstep(.001,.096,density));
    gas=mix(gas,vec3(1.,.918,.511),hot);
    ALBEDO=gas*(density*17.+.18*smoothstep(.0,.021,density));
    ALPHA=1.;
}
