shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
#include "res://shaders/highlights.gdshaderinc"

// The static prop mesh carries its finish in COLOR (sRGB + metal fraction)
// and UV2 (finish index + roughness, frequency). Moving panels use their
// hinge-local chart, so every chip and thread stays attached during a swing.
uniform sampler2D corrosion : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D oxide : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D grain : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D pore : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D chips : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D loam : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D patterns : filter_linear_mipmap_anisotropic, repeat_enable;
uniform bool local_space = false;
varying vec3 pos;
varying vec3 axis;
varying flat vec2 props;
varying flat vec4 tint;

void vertex() {
    pos=local_space?VERTEX:(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
    axis=local_space?NORMAL:MODEL_NORMAL_MATRIX*NORMAL;
    props=UV2;
    tint=COLOR;
}

void fragment() {
    vec3 n=normalize(axis);
    vec3 w=abs(n);
    vec2 proj=w.y>max(w.x,w.z)?pos.xz:(w.x>w.z?vec2(pos.z,-pos.y):vec2(pos.x,-pos.y));
    float rate=props.y;
    vec2 p=proj*rate;
    vec3 base=pow(max(tint.rgb,vec3(.001)),vec3(2.2));
    int style=int(floor(props.x));
    float rough=fract(props.x)/.85;
    float metal=tint.a;
    vec2 uv=p*vec2(.829,1.022);
    vec3 coat=texture(chips,uv*1.383).rgb;
    vec3 macro=texture(pore,uv*.47+.153).rgb;
    vec2 slope=texture(grain,uv*2.113).rg-.5;
    float scuff=dot(coat,vec3(.374,.417,.209));
    float dust=clamp((macro.b-.47)*.44+(coat.r-.44)*.376,-.23,.31);
    float dirt=smoothstep(.57,.831,coat.b*.49+macro.g*.51+scuff*.085);
    float smoothness=.135;
    float reflectivity=.395;
    float stain=.37;
    float occlusion=1.;
    if (style==1 || style==6) {
        vec3 rust=texture(corrosion,uv).rgb;
        vec3 arm=texture(oxide,uv).rgb;
        float age=smoothstep(.347,.691,(1.-arm.b)*.387+(1.-macro.g)*.43+(1.-coat.b)*.66-.08);
        if (style==1) {
            float stripped=age*(.35+.618*smoothstep(.42,.64,scuff));
            base=mix(base*(.533+.894*arm.r),rust*1.25,stripped);
            rough=mix(rough,arm.g,.41);
            metal=mix(metal,arm.b,.447*age);
            smoothness=.39;
        } else {
            base=mix(base*(.41+.973*arm.r),vec3(.045,.054,.03),dirt*.38);
            smoothness=.17;
            rough+=.18*age;
        }
        occlusion=arm.r;
    } else if (style==2 || style==20) {
        vec2 st=p*vec2(4.01,.385);
        st.x+=macro.g*.2+coat.g*.019;
        vec3 timber=texture(chips,st).rgb;
        float split=abs(fract(st.x*14.+timber.g*.93)-.5);
        float fibre=1.-smoothstep(.0,.08+min(.3,fwidth(st.x*14.)),split);
        base*=.43+.75*timber.g+.26*coat.g+.23*macro.g-.112*fibre;
        if (style==20) {
            float paint=smoothstep(.52,.644,macro.g*.342+coat.b*.45+timber.r*.208);
            base=mix(base,vec3(.113,.071,.032)*(.21+timber.b),paint*.77);
        }
        slope+=vec2(timber.g-.55,.0)*.35;
        smoothness=.42;
        stain=.69;
    } else if (style==4) {
        base*=.728;
        base=mix(base,vec3(.119,.054,.021),smoothstep(.707,.8,scuff)*.31);
        smoothness=.09;
        reflectivity=.46;
    } else if (style==5 || style==12) {
        vec3 leather=texture(pore,p*5.49).rgb;
        base*=.69+.67*leather.r;
        float cut=smoothstep(.586,.814,scuff+.09*leather.b);
        base=mix(base,vec3(.202,.112,.057),cut*.32);
        smoothness=.357;
        if (style==12) {
            vec2 seam=vec2(p.x*1.92,p.y*1.23);
            float nap=texture(patterns,seam).a;
            base*=mix(.334,1.18,nap);
            rough+=.127*(1.-nap);
            occlusion*=.22+.78*smoothstep(.0,.76,nap);
        }
    } else if (style==8) {
        EMISSION=base*2.65;
    } else if (style==3 || style==9 || style==10 || style==11 || style==18) {
        vec3 yarn=texture(chips,p*13.4).rgb;
        base*=.72+.57*yarn.g;
        if (style==9 || style==10) {
            vec3 petals=texture(patterns,p*(style==10?1.67:2.273)).rgb;
            float age=style==10?.559:.843;
            base=mix(base,vec3(.073,.112,.023),petals.g*age);
            base=mix(base,vec3(.194,.018,.017),petals.r*age);
            if (style==9&&rate<1.005) base*=vec3(.57,.446,.317);
            if (style==10) {
                base*=vec3(.777,.659,.562);
                float gouge=dot(macro,vec3(.12,.37,.09))+.38*coat.b+.17*scuff;
                float crack=smoothstep(.622,.685,gouge);
                base=mix(base,texture(loam,uv).rgb*.66,crack);
                occlusion*=.36+.64*smoothstep(.0,.047,abs(gouge-.654));
            } else if (rate>1.005) {
                EMISSION=base*vec3(1.47,.833,.413);
            }
        } else if (style==11) {
            float damask=texture(patterns,p*.953).b;
            base=mix(vec3(.045,.018,.009),vec3(.364,.257,.131),damask*.67)*(.86+.31*yarn.g);
        } else if (style==18) {
            vec2 weave=fract(p*87.);
            base*=1.-.225*smoothstep(.62,.95,max(weave.x,weave.y))*(1.-smoothstep(.002,.009,fwidth(p.y)));
        }
        smoothness=.28;
        reflectivity=.224;
    } else if (style==15 || style==16) {
        base*=.55+.87*scuff;
        smoothness=.31;
    } else if (style==17) {
        base*=mix(vec3(.43),texture(loam,p).rgb*2.06,.63);
        smoothness=.82;
        stain=.68;
    }
    float damp=1.-smoothstep(.018,.317,pos.y+macro.r*.18-.064);
    float tone=clamp(1.04+dust*.71-stain*dirt*.69-(local_space?.0:.26*damp),.3,1.46);
    ALBEDO=max(vec3(.001),base*tone);
    // Apply the projected rough relief without requiring a second UV seam
    // or tangent stream on the small combined meshes.
    vec3 side=(w.y>max(w.x,w.z))?vec3(1.,.0,.0):(w.x>w.z?vec3(.0,.0,1.):vec3(1.,.0,.0));
    vec3 across=w.y>max(w.x,w.z)?vec3(.0,.0,1.):vec3(.0,-1.,.0);
    vec3 bump=(side*slope.x+across*slope.y)*smoothness;
    if(local_space)bump=MODEL_NORMAL_MATRIX*bump;
    vec3 bent=normalize(NORMAL+mat3(VIEW_MATRIX)*bump);
    ROUGHNESS=filtered_roughness(clamp(rough+dust*.28+.034*dirt,.35,.967),bent,slope*smoothness);
    NORMAL=bent;
    METALLIC=metal;
    SPECULAR=reflectivity;
    AO=clamp(occlusion*(1.-dirt*.23),.129,1.);
    AO_LIGHT_AFFECT=.56;
}

