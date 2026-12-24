shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;
uniform sampler2D hide_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D worn : filter_linear_mipmap_anisotropic, repeat_enable;
#include "res://combat/return_light.gdshaderinc"
#include "res://shaders/blood_color.gdshaderinc"
uniform float smear=0.;
uniform float grip_pressure=0.;
uniform float lens_power : hint_range(0.,2.) = 1.;

void fragment() {
    int kind = int(floor(UV2.x*8.+.5));
    // Forward+ also evaluates transmission depth on the metal and cloth branches.
    SSS_TRANSMITTANCE_DEPTH=.0056;
    float wear = UV2.y;
    vec3 burr = texture(worn,UV).rgb;
    vec3 grain = texture(hide_normal,UV*.614).rgb;
    vec3 shade = COLOR.rgb;
    float grit = burr.r-.51;
    float scratch = smoothstep(.18,.72,burr.b);
    float edge = smoothstep(.68,.96,burr.g+wear*.207);
    if (kind==0) {
        shade *= .68 + .71*burr.r;
        shade = mix(shade,vec3(.09,.036,.012),smoothstep(.59,.82,burr.r)*.52);
        shade = mix(shade,vec3(.37,.329,.282),max(.469*edge,.32*scratch));
        METALLIC = .69+.16*edge;
        ROUGHNESS = .468+grit*.27-.109*edge;
        SPECULAR = .493;
        NORMAL_MAP = grain;
        NORMAL_MAP_DEPTH = .087+.25*edge;
    } else if (kind==2 || kind==3 || kind==6) {
        vec3 fold=texture(worn,UV*.37+.24).rgb;
        shade *= (.67+.87*burr.g+.056*scratch)*(1.+.27*fold.b);
        if (kind==2) {
            shade*=vec3(1.37,1.43,1.51);
            shade=mix(shade,vec3(.089,.069,.052),.28*smoothstep(.57,.84,fold.r+.261*scratch));
        }
        shade += vec3(.047,.031,.017)*(.58*edge+scratch*.52);
        float thread = sin(321.*UV.x)*cos(334.*UV.y);
        if (kind==3) {
            shade *= 1.+.094*thread;
            NORMAL_MAP = vec3(grain.xy+vec2(thread)*.052,grain.b);
            NORMAL_MAP_DEPTH = .74;
            ROUGHNESS = .784;
        } else {
            NORMAL_MAP=grain;
            NORMAL_MAP_DEPTH = .642;
            ROUGHNESS = .543+.31*grit-.122*wear;
            SPECULAR=.483;
            CLEARCOAT=.122*wear;
            CLEARCOAT_ROUGHNESS=.55;
        }
    } else if(kind==4 || kind==5) {
        vec3 smudge=texture(worn,UV*.41+vec2(.13,.24)).rgb;
        vec3 pore=texture(hide_normal,UV*1.78).rgb;
        float soil=smoothstep(.523,.813,.61*smudge.r+.48*burr.g+.237*scratch);
        if (kind==4) {
            float joint=1.-smoothstep(.007,.036,abs(wear-.729+.017*(smudge.r-.5)));
            joint+=.71*(1.-smoothstep(.004,.023,abs(wear-.663+.027*(burr.r-.5))));
            float pale=smoothstep(.755,.966,wear)*grip_pressure;
            float temp=.49+.46*smudge.g+.108*grit-.09*joint;
            vec3 tip=mix(vec3(.32,.147,.097),vec3(.49,.301,.219),pale);
            shade=mix(shade*vec3(1.28,1.52,1.61),tip,.36)*temp;
            shade=mix(shade,shade*vec3(.362,.326,.298),soil*.92);
            shade*=1.-joint*vec3(.168,.314,.288);
            vec2 whorl=vec2(UV.x+.056*sin(6.72*UV.y),UV.y);
            float ridge=sin(187.*length(whorl-vec2(.6,2.4)));
            float cover=1.-smoothstep(.003,.018,length(fwidth(UV)));
            NORMAL_MAP=vec3(.5+(pore.xy-.5)*.81+vec2(.043*ridge*cover,.023*joint),1.);
            NORMAL_MAP_DEPTH=.407;
            ROUGHNESS=.48+.126*grit+.107*soil;
            SPECULAR=.389;
            SSS_STRENGTH=.158;
            SSS_TRANSMITTANCE_COLOR=vec4(.42,.159,.087,1.);
        } else {
            float bed=smoothstep(.24,.79,smudge.r+.17*scratch);
            shade=mix(shade*vec3(1.27,1.56,1.63),vec3(.13,.072,.037),bed*.62+soil*.32);
            NORMAL_MAP=grain;
            NORMAL_MAP_DEPTH=.167;
            ROUGHNESS=.347+.247*soil;
            CLEARCOAT=.193;
            CLEARCOAT_ROUGHNESS=.413;
        }
    } else if(kind==7) {
        EMISSION = vec3(1.,.839,.639)*lens_power;
        ROUGHNESS = .096;
    } else {
        ROUGHNESS = .66+grit*.12;
        NORMAL_MAP = grain;
        NORMAL_MAP_DEPTH=.43;
    }
    if (smear>.0 && kind>1 && kind!=7) {
        vec3 patch=texture(worn,vec2(.53,.227)+UV*.273).rgb;
        float sat=patch.g+.46*patch.b+.213*scratch+.163*burr.r;
        float stain=smoothstep(1.137-.371*smear,1.224-.333*smear,sat);
        shade=mix(shade,blood_pigment(.161+.634*patch.r),stain);
        ROUGHNESS=mix(ROUGHNESS,.192,stain);
        CLEARCOAT=max(CLEARCOAT,.372*stain);
        CLEARCOAT_ROUGHNESS=mix(CLEARCOAT_ROUGHNESS,.358,stain);
    }
    vec3 surface=normalize(NORMAL + (TANGENT*(grain.x-.5)+BINORMAL*(grain.y-.5))*.451);
    vec3 light=bounce(VERTEX,surface,VIEW,shade,ROUGHNESS,kind==0?.58:.018,wear*.27);
    EMISSION+=light*(kind==0?.617:.537)*(.41+.73*max(.0,dot(key_aim,surface)));
    ALBEDO=shade;
}
