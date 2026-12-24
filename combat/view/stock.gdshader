shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

uniform sampler2D abrasion : repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D letters : repeat_disable, filter_linear_mipmap_anisotropic;

varying vec3 local;
varying vec3 ink;
varying flat float finish;

void vertex() {
    local = VERTEX;
    ink = CUSTOM0.rgb;
    finish = UV2.x;
}

void fragment() {
    // All parts share a metric wear field. Printed characters follow the
    // same light and patina as the surface immediately beneath them.
    vec2 sample_at = (local.xz+local.y*vec2(.663,-.809));
    vec3 grain = texture(abrasion,sample_at*16.3).rgb;
    vec3 marks = texture(abrasion,sample_at*3.2+vec2(.41,.37)).rgb;
    float edge = UV2.y;
    float rub = smoothstep(.49,.81,grain.g+.23*edge+.086*marks.b);
    float dirt = smoothstep(.46,.79,marks.b+.15*grain.r);
    float letter = texture(letters,UV).a;
    vec3 albedo = mix(COLOR.rgb,ink,letter);
    vec3 base = pow(max(albedo,vec3(.007)),vec3(2.2));
    float metal = 0.;
    float rough = .79;
    float value = .46;
    float relief = .063;
    float coat = .0;
    int type = int(finish+.5);
    if(type==0) {
        // Exposed fibres along the folded carton.
        base = mix(base,vec3(.42,.30,.18),edge*rub*.39);
    } else if(type==1) {
        float chip = smoothstep(.74,.97,rub+.11*grain.b)*edge;
        base = mix(base,vec3(.225,.179,.116),chip*.79);
        metal = .052+.72*chip;
        rough = .488+.18*chip;
        coat = .113;
    } else if(type==2 || type==3) {
        value = .754;
        metal = type==2?.82:.728;
        rough = type==2?.387:.303;
        base *= 1.+.204*rub;
        relief = .039;
    } else if(type==4) {
        value = .32;
        rough = .397;
        relief = .014;
        coat = .212;
    } else {
        value = .382;
        rough = .539;
        relief = .022;
        coat = .119;
    }
    base *= (.853+.279*grain.r)*(1.-.267*dirt);
    ALBEDO = base*value;
    ROUGHNESS = clamp(rough+.16*(grain.g-.44)+.116*dirt,.18,.91);
    METALLIC = metal;
    CLEARCOAT = coat;
    CLEARCOAT_ROUGHNESS = .46;
    NORMAL = normalize(NORMAL+(grain-vec3(.5))*relief);
}
