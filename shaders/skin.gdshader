shader_type spatial;
#include "res://shaders/highlights.gdshaderinc"
render_mode diffuse_burley, specular_schlick_ggx;
#include "res://shaders/blood_color.gdshaderinc"
uniform sampler2D skin_map : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D tangent_detail : hint_normal, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D tissue_map : repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D pores : hint_normal, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D plexus : repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D clot_map : hint_default_black, repeat_disable, filter_linear;
#include "res://combat/effects/splatter.gdshaderinc"
uniform sampler2D splatter : hint_default_black, repeat_disable, filter_linear_mipmap_anisotropic;
uniform int spots_active=0;
uniform vec4 spots[24];
uniform vec4 spot_u[24];
uniform vec4 spot_v[24];
varying vec3 rest_point;

void vertex() {
    rest_point=CUSTOM0.xyz;
}

float impact_prints() {
    vec3 dp=dFdx(rest_point),dq=dFdy(rest_point);
    float h=.0;
    for (int i=0;i<spots_active;++i) {
        vec3 delta=rest_point-spots[i].xyz;
        if (dot(delta,delta)>spots[i].w) continue;
        vec4 u=spot_u[i],v=spot_v[i];
        float offset=abs(dot(delta,normalize(cross(u.xyz,v.xyz))));
        float reach=sqrt(spots[i].w)*.269;
        if (offset>reach) continue;
        vec2 uv=vec2(dot(delta,u.xyz),dot(delta,v.xyz))+.5;
        if (any(greaterThan(abs(uv-.5),vec2(.5)))) continue;
        vec2 dx=vec2(dot(dp,u.xyz),dot(dp,v.xyz));
        vec2 dy=vec2(dot(dq,u.xyz),dot(dq,v.xyz));
        vec2 wet=wet_print(splatter,uv,u.w,dx,dy);
        float mask=1.-smoothstep(.19*reach,reach,offset);
        h=max(h,v.w*mask*(wet.y*.839+wet.x*.161));
    }
    return h;
}

uniform bool injured = false;
uniform bool loose_skin = false;
uniform float moisture : hint_range(0.,1.) = .64;
uniform float spill_age=50.;
uniform float relief : hint_range(0.,2.) = 1.04;

// UV2 encodes the rest x and y. Vertical streams follow deforming cheeks.
vec3 rivulet(vec2 p) {
    vec2 k = p*vec2(13.,2.83);
    float lane = floor(k.x);
    float seed = fract(sin(lane*13.127+7.61)*2583.274);
    float slide = TIME*(.116+.39*seed);
    float y = fract(k.y + slide + seed*6.25);
    float meander = .099*sin(k.y*7.93+seed*31.4)+.053*sin(k.y*19.08);
    float x = fract(k.x)-.5 + meander;
    float width = .013+.07*exp(-abs(y-.169)*20.);
    float tail = (1.-smoothstep(.15,.55,y))*smoothstep(.071,.17,y);
    float film = (1.-smoothstep(.0,width,abs(x)))*tail;
    return vec3(sign(x)*film,(y-.18)*film*3.,film);
}
void fragment() {
    vec3 c = texture(skin_map, UV, -.43).rgb;
    vec3 pbr = texture(tissue_map, UV).rgb;
    vec3 bump = texture(tangent_detail,UV,-.51).xyz;
    float blood = clamp((c.r-c.g)*5.4,.0,1.)*(1.-smoothstep(.26,.65,c.g));
    float tooth = smoothstep(.16,.33,c.g)*smoothstep(.05,.35,c.r);
    // Narrow UV triangles stretch along the scan's central forehead seam.
    // This local rest-to-atlas transform samples the adjacent intact skin.
    // UV stays unchanged for all blood deposition and cut edges.
    vec2 brow = UV2-vec2(.017,2.053);
    vec2 atlas = vec2(.82560,.58827)+mat2(vec2(.08785,-.14812),vec2(-.10782,-.10273))*brow;
    float fill = 1.-smoothstep(.043,.079,length(brow*vec2(1.,.47)));
    // The rear of the skull shares the same rest XY but a different chart.
    fill *= step(1.18,UV.x+UV.y);
    vec2 along = dFdx(atlas),across = dFdy(atlas);
    if (fill>.0) {
        c = mix(c,textureGrad(skin_map,atlas,along,across).rgb,fill);
        pbr = mix(pbr,textureGrad(tissue_map,atlas,along,across).rgb,fill);
        bump = mix(bump,textureGrad(tangent_detail,atlas,along,across).xyz,fill);
    }
    float exposed = COLOR.r;
    float throat = COLOR.g;
    float muzzle = COLOR.b;
    vec3 fluid = rivulet(UV2)*muzzle;
    vec2 fine_uv = UV*11.31;
    vec2 fine = texture(pores,fine_uv).xy-.5;
    vec3 veins = texture(plexus,fine_uv).rgb;
    vec2 secondary = texture(pores,vec2(fine_uv.y,-fine_uv.x)*.51).xy-.5;
    float organic = 1.-tooth*.81;
    float open = .42+.58*exposed;
    float cavity = mix(.29+.71*pow(exposed,1.12),1.,.317);

    // Both rows of teeth share their UV atlas with the face. Restrict
    // enamel to the arch. The tongue sits forward of the unlit throat.
    vec2 jaw = UV2-vec2(.076,1.077);
    float tongue = throat*(1.-smoothstep(.092,.216,abs(jaw.x)))
                         *(1.-smoothstep(.048,.133,abs(UV2.y-.989)));
    float recess = max(.0,throat-.921*tongue);
    float occlusion = cavity*(1.-recess*.847);
    float arch = muzzle*(1.-smoothstep(.27,.351,abs(jaw.x)))
                       *(1.-smoothstep(.178,.255,abs(jaw.y-.091*jaw.x)));
    float enamel = arch*smoothstep(.076,.199,c.g)*smoothstep(.0,.095,c.g-.19*c.r);
    float gum = arch*(1.-enamel)*(1.-tongue);
    float skin = (1.-.91*arch)*(1.-throat);

    // A second, sparser plexus follows the skin through folds and cuts.
    // Compensate for subpixel pores in the two unmipped detail textures.
    vec2 warp = sin(UV2.yx*vec2(21.,27.)+.84*sin(UV2*17.));
    vec2 bed_uv = UV*4.17+.0097*warp;
    vec3 bed = texture(plexus,bed_uv).rgb;
    vec2 relief_bed = texture(pores,bed_uv).xy-.5;
    if (fill>.0) {
        vec2 st = atlas*4.17+.0097*warp;
        bed = mix(bed,textureLod(plexus,st,.0).rgb,fill);
        relief_bed = mix(relief_bed,textureLod(pores,st,.0).xy-.5,fill);
    }
    float span = length(fwidth(fine_uv));
    float detail = (1.-.84*fill)*(1.-smoothstep(.003,.031,span));
    float middle = 1.-smoothstep(.011,.069,span);
    float branch = smoothstep(.247,.782,bed.r)*smoothstep(.18,.609,veins.g+.27*bed.b);
    float vessel = smoothstep(.193,.799,bed.b);
    float capillary = smoothstep(.08,.84,veins.r)*detail;
    vec3 color = c*vec3(1.027,.996,.637);
    color.b += c.g*.052;
    color *= 1.+((veins.g-.51)*.566*detail+(bed.g-.49)*.234)*organic;
    color *= 1.-(capillary*vec3(.13,.31,.215)+veins.b*vec3(.115,.12,.018)*detail)*organic;
    color *= 1.+(.108-branch*vec3(.241,.656,.528)-vessel*vec3(.262,.136,.019))*skin*middle;

    // Trace the old haematoma up the temple. The underlying bruising
    // remains visible through the oily film, below fresh impact blood.
    vec2 temple = UV2-vec2(.226,2.013);
    temple.x += .527*temple.y;
    float pool = 1.-smoothstep(.28,1.24,length(temple*vec2(4.79,3.13)));
    float red = 1.-smoothstep(.098,.368,c.g/max(.018,c.r));
    vec2 lobes = sin(UV2.yx*vec2(74.,59.)+1.27*warp+.61*sin(UV2*139.));
    float patch = .39*red+.163*bed.r+.124*bed.b+.123*(bed.g-.5)+dot(lobes,vec2(.173,.259));
    float bruise = smoothstep(.454,.663,patch+.495*pool)*smoothstep(.112,.531,pool);
    bruise = max(bruise,.371*red*red)*skin;
    color = mix(color,color*vec3(.254,.039,.096)+vec3(.051,.002,.006),bruise);
    color = mix(color,c*vec3(1.076,.956,.593)*(.866+.298*bed.g),tongue);
    color = mix(color,c*vec3(.706,.651,.451)*(.89+.274*bed.g),gum);
    color = mix(color,c*vec3(.661,.551,.401)*(.916+.17*veins.g),enamel);
    float coating = 0.;
    float flood = 0.;
    if (spill_age<44. && muzzle>.02 && UV2.y<1.135 && abs(UV2.x-.064)<.283) {
        float age=max(.0,spill_age-.018);
        float x=UV2.x-.064+.009*sin(UV2.y*39.)+.017*(veins.g-.5);
        float strand=.5+.5*cos(x*132.+.57*sin(x*52.)+UV2.y*4.9);
        float wet_zone = (1.-smoothstep(.135,.249,abs(x)))*(1.-smoothstep(1.015,1.127,UV2.y));
        float leading=1.029-.521*smoothstep(.0,.957,age)*(.671+.329*strand);
        float ribbon=smoothstep(.219,.823,strand+.58*(veins.g-.38)+.57*smoothstep(.69,.961,UV2.y));
        coating=smoothstep(leading-.037,leading+.041,UV2.y)*wet_zone*ribbon*muzzle;
        coating*=smoothstep(.0,.12,age)*(1.-smoothstep(15.,43.,age));
        color=mix(color,blood_pigment(.097+.681*coating)*(.64+.67*veins.g),coating);
        fluid.z=max(fluid.z,coating);
        flood=.82*coating;
    }
    if (injured) {
        float stain = max(texture(clot_map, UV).r,impact_prints());
        float edge = smoothstep(.054,.441,stain + stain*(1.-stain)*((veins.g-.48)*1.23+fine.y*.608));
        float deep = smoothstep(.127,.963,stain);
        vec3 tint=blood_pigment(.061+.9*deep)*(.706+.593*veins.g);
        color=mix(color,tint,edge);
        fluid.z=max(fluid.z,edge);
        coating=max(coating,edge);
        flood=max(flood,deep*edge);
        // Derivatives in millimetres on the moving, deformed surface.
        // The glint on a meniscus must not get wider as we approach it.
        float height=.0042*stain*stain+.00053*stain;
        vec3 du=dFdx(VERTEX),dv=dFdy(VERTEX);
        vec3 axis_x=cross(dv,NORMAL),axis_y=cross(NORMAL,du);
        float cell=dot(du,axis_x);
        vec3 grad=(axis_x*dFdx(height)+axis_y*dFdy(height))*(sign(cell)/max(1.e-9,abs(cell)));
        vec2 slope=vec2(dot(TANGENT,grad),dot(BINORMAL,grad));
        bump.xy=mix(bump.xy,vec2(.5)+(bump.xy-.5)*.44,edge);
        bump.xy-=clamp(slope,-.39,.39)*.373;
        vec2 wet_ridges=texture(pores,vec2(fine_uv.y,-fine_uv.x)*.181).xy-.5;
        bump.xy+=wet_ridges*.27*flood;
    }
    if (loose_skin) {
        float fringe=(1.-smoothstep(.243,.98,COLOR.a))*(.561+.425*veins.g);
        color=mix(color,blood_pigment(.199+.42*veins.r),fringe);
        flood=max(.08,fringe);
        coating=fringe;
        occlusion=max(.64,occlusion);
    }
    ALBEDO = color*vec3(1.079,1.052-recess*.66,1.041-recess*.49)*occlusion;
    float crease = smoothstep(.149,.574,bed.r+.27*bed.b);
    vec2 grain = fine*.468*detail+secondary*.362*middle;
    grain += relief_bed*middle*(skin*(.827+.791*crease)+.502*tongue);
    grain *= organic*(1.-.85*flood);
    bump.xy = .5+(bump.xy-.5)*1.12+grain+fluid.xy*.14;
    NORMAL_MAP = bump;
    NORMAL_MAP_DEPTH = relief;
    float fresh = blood*.037+fluid.z*.097;
    float film = .538*bed.g+.137*veins.g+.179*vessel+.146*crease;
    ROUGHNESS = clamp(.378-.095*moisture-.044*coating+.593*pbr.g + .192*fine.x*detail
                      - fresh - .113*film - .013*gum + .049*enamel -.041*crease*skin,.292,.596);
    ROUGHNESS=mix(ROUGHNESS,.201+.048*veins.g,flood);
    ROUGHNESS=filtered_roughness(ROUGHNESS,NORMAL,(bump.xy-.5)*2.*relief);
    SPECULAR = (.337+.115*moisture)*open*(1.-recess*.537)*(1.-.264*enamel);
    CLEARCOAT = (.068+moisture*(.16+.136*film)+.115*fluid.z)*open*(1.-recess*.48)*(1.-.32*enamel);
    SPECULAR=mix(SPECULAR,.354,flood);
    CLEARCOAT=mix(CLEARCOAT,.241,flood);
    // A perfectly smooth second lobe makes a hard dot at grazing angles,
    // even on rough skin. Keep a narrower reflection on fresh liquid.
    CLEARCOAT_ROUGHNESS=mix(.689-.097*film-.047*gum,.451,flood);
    AO = .4+.6*exposed;
    AO_LIGHT_AFFECT = .395;
    SSS_STRENGTH = (.05+.076*blood)*organic*(1.-coating);
    SSS_TRANSMITTANCE_COLOR = vec4(.58,.14,.08,1.);
    SSS_TRANSMITTANCE_DEPTH = .043;
    SSS_TRANSMITTANCE_BOOST = .095;
}
