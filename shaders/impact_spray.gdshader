shader_type spatial;
render_mode cull_disabled,depth_draw_never,diffuse_burley,specular_schlick_ggx;
uniform bool sheet=false;
uniform sampler3D field : filter_linear,repeat_enable;
varying float film;
varying float pad;
varying vec3 flow;

void vertex() {
    film=1.;
    pad=smoothstep(.0,.211,COLOR.r);
    flow=vec3(.0);
    if (sheet) {
        float age=INSTANCE_CUSTOM.x;
        float speed=INSTANCE_CUSTOM.y;
        float shear=INSTANCE_CUSTOM.z;
        float phase=INSTANCE_CUSTOM.w;
        float a=UV.x;
        float edge=UV.y;
        float tooth=.5+.5*cos(a*13.+phase+1.23*cos(a*5.-phase));
        float jet=pow(tooth,2.3)*(.64+.36*sin(a*7.+phase));
        float rib=sin(a*25.-phase+edge*1.52);
        float lift=speed*(.405+.423*jet+.19*cos(3.*a+phase)+.093*rib+.136*sin(a));
        float height=max(.0,lift*(1.+pad*.741)-4.905*age)*age;
        float radius=.017+age*(.34+.48*speed)*(.49+.38*edge*edge+.12*sin(a*6.-phase)+.064*rib+.11*jet);
        radius+=COLOR.r*(1.249+.147*tooth+.034*rib)+pad*age*speed*(.48+.562*edge+.188*jet);
        VERTEX.xz=vec2(cos(a),sin(a))*radius;
        VERTEX.z+=shear*age*(.27+.79*edge);
        VERTEX.y=edge*height;
        flow=vec3(vec2(cos(a),sin(a))*(1.32+.31*edge),phase+edge*.391-.57*age);
        film=smoothstep(.0,.017,height)*(.55+.45*tooth)*(1.-smoothstep(.021+.017*pad,.113,age/speed));
    }
}

void fragment() {
    vec3 n=NORMAL;
    float density=.67+.15*pad;
    float foam=pad*(.276+.29*abs(n.y));
    if (sheet) {
        n=normalize(cross(dFdx(VERTEX),dFdy(VERTEX)));
        n*=sign(dot(n,VIEW));
        vec4 lace=textureLod(field,flow,0.);
        vec4 spray=textureLod(field,flow*2.35+lace.xyz*.19,0.);
        // The thinning rim breaks into filaments and transparent patches.
        float coverage=smoothstep(.24,.62,.51*lace.a+.49*spray.a+.144*(1.-UV.y));
        float rim=smoothstep(.62,1.,UV.y+.32*(lace.a-.5));
        density=film*(.144+.161*pad+.56*smoothstep(.77-.117*pad,.99,UV.y));
        density*=mix(1.,coverage,pad);
        foam=pad*mix(.124,rim,coverage);
        n=normalize(n+pad*.65*(spray.xyz-.5));
    }
    float grazing=pow(1.-clamp(dot(n,VIEW),.0,1.),3.);
    NORMAL=n;
    ROUGHNESS=sheet ? .134 : .087;
    SPECULAR=.904;
    ALBEDO=mix(vec3(.093,.110,.124),vec3(.54,.56,.58),mix(grazing,1.,foam));
    BACKLIGHT=ALBEDO*.59*pad;
    ALPHA=density*mix(.63+.14*pad,1.,grazing);
}
