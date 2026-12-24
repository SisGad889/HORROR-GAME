shader_type spatial;
render_mode cull_back,depth_draw_never,diffuse_burley,specular_schlick_ggx;
uniform sampler2D aggregates : filter_linear_mipmap,repeat_enable;
uniform sampler2D surface : hint_normal,filter_linear_mipmap,repeat_enable;
uniform sampler2D zbuffer : hint_depth_texture,filter_nearest,repeat_disable;
uniform vec3 variation;
uniform int substance=0;

float hash(vec2 p) {
    vec3 n=fract(vec3(p.xyx)*vec3(.1031,.11369,.13787));
    n+=dot(n,n.yzx+19.19);
    return fract((n.x+n.y)*n.z);
}

float scars(vec2 p,float rough,float seed) {
    float index=atan(p.y,p.x)*1.27323954+4.;
    float sector=floor(index);
    float variation_=hash(vec2(sector,seed));
    float path=.49+.46*sin(variation_*93.)+.19*(rough-.56)
        +.038*sin(length(p)*21.+sector*.9)+.018*sin(length(p)*51.);
    float w=abs(fract(index)-path)*length(p);
    float aa=max(.002,fwidth(w)*.44);
    float bias=.002+.012*(1.-length(p))+.004*hash(p);
    return (1.-smoothstep(bias-aa,bias+aa,w))*smoothstep(.085,.29,variation_)
        *(1.-smoothstep(.31+.419*variation_,.58+.278*variation_,length(p)));
}

void fragment() {
    vec4 projected=INV_PROJECTION_MATRIX*vec4(SCREEN_UV*2.-1.,textureLod(zbuffer,SCREEN_UV,0.).x,1.);
    // Measure separation along the struck plane, also for oblique shots.
    // Do not paint the back of a gap between bars or boards.
    float gap=dot(VERTEX-projected.xyz/max(.000001,projected.w),NORMAL);
    if (gap<-.00081 || gap>(substance==0 ? .0094 : .0053)) discard;
    vec2 p=UV*2.-1.;
    p.y*=variation.z;
    vec2 coords=p*.453+variation.xy;
    vec3 t=texture(aggregates,coords).rgb;
    vec3 n=texture(surface,coords*1.41).rgb;
    float grit=hash(floor(coords*368.));
    float r=length(p);
    vec2 warp=texture(aggregates,variation.xy+p*.094).gb-.5;
    float rim=.264+.083*(t.g-.5)+.084*(n.g-.5)+.122*warp.x+.029*grit;
    float profile=length(p+.113*warp);
    if (substance==1) {
        profile=length(p+.062*warp);
        rim*=.629;
    } else if (substance==2) {
        profile=length((p+.098*warp)*vec2(.871,1.937));
    }
    float edge=profile/max(.035,rim);
    float core=smoothstep(.17,.79,edge);
    float cuts=scars(p,t.r,variation.x);
    float border=1.-smoothstep(.92,1.08,edge);
    float bevel=smoothstep(.12,.6,edge)*(1.-smoothstep(.66,1.03,edge));
    float powder=(1.-smoothstep(.06,.746,r))*(.21+.53*t.g+.31*grit);
    vec3 pigment=mix(vec3(.0062,.0042,.0027),vec3(.266,.221,.173),core);
    pigment*=.37+.53*t.b+.561*grit;
    pigment=mix(pigment,vec3(.009,.0075,.0067),cuts);
    float alpha=max(max(border,powder),cuts*.85)*(1.-smoothstep(.81,.985,r));
    METALLIC=.0;
    ROUGHNESS=.836;
    if (substance==1) {
        // A dark puncture, torn primer and a narrow, exposed lip.
        float tear=smoothstep(.57,.74,edge)*(1.-smoothstep(.76,1.01,edge));
        float gouge=tear*(.61+.28*t.g+.31*grit);
        alpha=max(border,powder*.32);
        pigment=mix(vec3(.0026,.0023,.0019),vec3(.369,.328,.255),core*.097+gouge*.87);
        METALLIC=.57+.39*tear;
        ROUGHNESS=.461-.198*tear;
    } else if (substance==2) {
        // Torn fibres run further down the length of the board.
        vec2 fibre_uv=vec2(p.x*.219,p.y*1.713)+variation.xy;
        float fibre=texture(aggregates,fibre_uv).r;
        float split=abs(p.y+.029*sin(p.x*7.+variation.x))+.035*grit;
        float seam=(1.-smoothstep(.016,.043,split))*(1.-smoothstep(.12,.79,abs(p.x)));
        float feather=length(vec2(p.x*(.58+.58*fibre),p.y*2.412));
        float chip=1.-smoothstep(.21,.347,feather+.43*(fibre-.5));
        alpha=max(seam,max(border,chip));
        pigment=mix(vec3(.013,.0051,.0013),vec3(.416,.253,.107),core*(.41+.97*fibre));
        pigment*=.713+.47*grit;
        pigment=mix(pigment,vec3(.017,.006,.003),seam);
    } else if (substance==3) {
        float nick=length(vec2(p.x*1.38,p.y*.77))+.109*(t.b-.5);
        alpha=1.-smoothstep(.21,.38,nick);
        pigment=mix(vec3(.0037,.0025,.0018),vec3(.147,.104,.067),smoothstep(.13,.25,nick)*grit);
        bevel*=.39;
    } else if (substance==4) {
        pigment=mix(vec3(.013,.012,.009),vec3(.593,.557,.473),core*(.71+.38*grit));
        pigment=mix(pigment,vec3(.019,.016,.013),cuts);
        ROUGHNESS=.485+.27*grit;
    }
    if (alpha<.036) discard;
    ALBEDO=pigment;
    ALPHA=alpha;
    vec2 radial=p/max(.0001,r)*vec2(-1.,1.);
    NORMAL_MAP=vec3(.5+radial*.349*bevel+(n.rg-.5)*(.71+.275*grit),1.);
    SPECULAR=.359;
    AO=.39+.61*core;
}

