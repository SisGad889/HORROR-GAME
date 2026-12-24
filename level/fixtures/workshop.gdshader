shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

// Both data sheets tile in metres. Only the type and instrument plate is sRGB.
uniform sampler2D oxide : repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D relief : repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D inscriptions : source_color, repeat_disable, filter_linear_mipmap_anisotropic;
varying vec3 local;
varying vec4 stock;
varying float horizontal;
varying flat float finish;
varying flat vec2 phase;

void vertex() {
    local = VERTEX;
    stock = CUSTOM0;
    horizontal = abs(NORMAL.y);
    finish = UV2.x;
    phase = fract(MODEL_MATRIX[3].xz*vec2(.367,.711)+.31*MODEL_MATRIX[3].y);
}

void fragment() {
    vec2 edges = stock.zw-abs(stock.xy);
    float dist = min(edges.x,edges.y);
    float exposed = max(UV2.y,1.-smoothstep(.0,.012,dist));
    float underside = 1.-smoothstep(.01,.38,local.y);
    vec2 coord = UV+phase;
    vec4 wear = texture(oxide,coord);
    vec4 fine = texture(relief,coord);
    // Rust runs down vertical skins. Rain pools in patches on a horizontal ledge.
    float flatness = smoothstep(.47,.905,horizontal);
    vec2 across = vec2(local.x+.783*local.z,local.y+.714*local.z*flatness);
    vec4 grime = texture(oxide,across*.721+phase+.601);
    float grain = mix(wear.g-.5,.534*(wear.r-.453)+.348*(wear.a-.472),flatness);
    float pit = wear.a-.5;
    float sediment = .391+.586*(grime.a-.46)+.329*(grime.r-.442);
    float frost = smoothstep(.44,.764,mix(grime.b,sediment,flatness)+.141*underside);
    float stain = clamp(.31*frost+.145*underside+.472*(1.-COLOR.a),.0,.786);
    vec3 base = pow(max(COLOR.rgb,vec3(.001)),vec3(2.2));
    vec3 rust = mix(vec3(.051,.019,.009),vec3(.256,.094,.035),smoothstep(.251,.857,wear.a));
    vec3 steel = vec3(.199,.178,.146)*(.719+.563*wear.g);
    float rough = .523;
    float metal = .0;
    float shine = .392;
    float depth = .385;
    float cut = wear.r+.078*(grime.a-.41)+.29*exposed+.049*underside+.103*stain;
    float peeled = smoothstep(.721,.774,cut);
    float brown = smoothstep(.268,.713,wear.a-.221*exposed+.089*underside);
    int kind = int(finish+.5);
    if (kind==0) {
        // Enamel wears down to a dusty primer and polished metal at touched edges.
        float primer = smoothstep(.674,.711,cut);
        base *= 1.+.414*grain-.127*frost;
        base = mix(base,vec3(.29,.231,.161),primer*.563);
        base = mix(base,mix(steel,rust,brown),peeled);
        rough = .441+.201*wear.g+peeled*(.238*brown-.194)+.059*frost;
        metal = .041+.774*peeled*(1.-brown);
        depth = .337+.963*peeled+.24*primer;
    } else if (kind==1 || kind==2) {
        float old = smoothstep(.59,.868,wear.r+.084*underside+.115*frost);
        vec3 oxide_tone = kind==2 ? vec3(.032,.077,.067) : rust;
        base *= 1.+.66*grain+.117*exposed;
        base = mix(base,oxide_tone,old*.82);
        rough = .264+.184*wear.g+.165*old-.053*exposed;
        metal = mix(.817,.223,old);
        shine = .472;
        depth = .394+.681*old;
    } else if (kind==3) {
        base *= 1.+.483*grain+.471*exposed+.17*wear.b;
        rough = .719-.157*wear.b;
        depth = .314;
    } else if (kind==4) {
        float fibre = texture(relief,vec2(coord.x*.81,coord.y*1.89)).b;
        float split = smoothstep(.673,.832,fibre+.074*grain);
        base *= 1.+(fibre-.5)*1.51+.271*grain;
        base = mix(base,vec3(.337,.201,.102),peeled*.463);
        base *= 1.-.52*split-.227*frost;
        rough = .572+.207*wear.a;
        depth = .877;
    } else if (kind==5 || kind==6) {
        float thread = texture(relief,coord*3.69).a-.5;
        float fray = smoothstep(.819,.924,cut);
        base *= 1.+.571*grain+.418*thread-.227*frost;
        base = mix(base,vec3(.374,.261,.145),fray*.624);
        rough = kind==5 ? .363+.189*wear.g : .824;
        shine = kind==5 ? .401 : .253;
        depth = kind==5 ? .624 : .93;
    } else if (kind==7) {
        base *= 1.+.28*grain-.272*frost+.138*exposed;
        rough = .782;
        depth = .14;
        shine = .258;
    } else if (kind==8) {
        base = mix(base,vec3(.243,.13,.057),smoothstep(.884,.963,cut)*.707);
        rough = .237+.116*wear.g;
        depth = .189;
    } else if (kind==9 || kind==10) {
        base = texture(inscriptions,UV).rgb;
        base *= 1.-.261*frost+.16*pit;
        rough = kind==10 ? .221 : .566;
        shine = kind==10 ? .51 : .29;
        depth = kind==10 ? .091 : .218;
    } else if (kind==11) {
        base *= 1.+.178*grain+.224*exposed;
        rough = .267+.108*wear.g;
        depth = .121;
    } else {
        base *= 1.-.417*wear.r+.115*grain;
        depth = .131;
        rough = .753;
    }
    ALBEDO = max(base*(1.-stain*.611)*(.603+.397*COLOR.a),vec3(.002));
    METALLIC = metal;
    ROUGHNESS = clamp(rough,.197,.943);
    SPECULAR = shine;
    NORMAL_MAP = vec3(fine.xy,1.);
    NORMAL_MAP_DEPTH = depth;
    AO = .23+.77*COLOR.a;
    AO_LIGHT_AFFECT = .31;
}
