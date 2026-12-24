shader_type spatial;
#include "res://shaders/highlights.gdshaderinc"
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;
#include "res://shaders/blood_color.gdshaderinc"

uniform sampler2D fibres : repeat_enable, filter_linear_mipmap;
uniform sampler2D tissue : hint_normal, repeat_enable, filter_linear_mipmap;

// COLOR stores depth, exposed fibres, variation and the torn scleral edge.
// The local wound coordinates stay attached when a jaw or digit moves.
void fragment() {
    float depth = clamp(COLOR.r,0.,1.);
    vec2 sample_at = UV2*8.15 + UV*.097 + vec2(.021,.071)*depth;
    vec3 grain = texture(fibres,sample_at).rgb;
    vec3 detail = texture(tissue,sample_at*1.53).rgb;
    vec3 clots = texture(fibres,UV2*3.1+vec2(.13,.25)*depth).rgb;
    float strand = cos(17.*UV.x + 16.*UV.y + 9.3*depth + 4.*grain.b + 2.4*detail.r);
    float ligament = smoothstep(.57,.84, .19*strand + .36*grain.r + .41*COLOR.g + .29*grain.g);
    float ivory=1.-smoothstep(.065,.14,COLOR.a);
    float medulla=smoothstep(.076,.112,COLOR.a)*(1.-smoothstep(.143,.183,COLOR.a));
    float membrane = smoothstep(.149,.198,COLOR.a)*(1.-smoothstep(.163,.821, COLOR.a)) * (.254+.396*grain.g) * smoothstep(.1,.75,grain.b+.27*strand);
    float pool = smoothstep(.19,.56,depth + .33*(clots.b-.5) - .114*strand);
    vec3 wall = mix(vec3(.028,.00047,.00144),vec3(.196,.0073,.0075),clots.g*.74+COLOR.b*.24);
    vec3 pale = vec3(.383,.093,.027)*(.31+.69*grain.b);
    vec3 red = mix(wall,pale,ligament*(1.-depth)*.63);
    red = mix(red,blood_pigment(.573+.39*pool),pool*(.641+.245*clots.b));
    red = mix(red,vec3(.471,.203,.146)*(.824+.276*strand),membrane);
    float edge_film=(1.-smoothstep(.028,.274,depth))*(1.-membrane);
    red=mix(red,blood_pigment(.44+.373*grain.g),edge_film*(.554+.27*clots.b));
    float deposit=smoothstep(.196,.847,grain.g+.233*strand);
    vec3 splinter=mix(vec3(.104,.023,.009),vec3(.412,.231,.131),deposit);
    red=mix(red,splinter,ivory*(.53+.47*clots.r));
    vec2 gyrus=sample_at*3.18+vec2(.26*grain.r,.58*clots.b);
    float lobe=sin(gyrus.x*5.31+sin(gyrus.y*5.78)*2.12+grain.r*2.7);
    red=mix(red,vec3(.227,.043,.039)*(.63+.36*lobe),medulla*.83);
    float shade = 1.-.824*smoothstep(.218,.93,depth);
    shade=max(shade,.377*medulla);
    ALBEDO = red*shade*(.688+.746*grain.g);
    ROUGHNESS = filtered_roughness(.236+.142*detail.g+.153*depth-.048*pool,NORMAL,(detail.xy-.5)*1.8);
    SPECULAR = (.411-depth*.238)*(.28+.72*shade);
    CLEARCOAT = shade*(.354+pool*.135);
    CLEARCOAT_ROUGHNESS = .415+.172*grain.g;
    NORMAL_MAP = detail;
    NORMAL_MAP_DEPTH = 1.28-.79*edge_film+.32*ivory;
    SSS_STRENGTH = .055*shade;
    AO = clamp(1.-depth*.86,.081,1.);
    AO_LIGHT_AFFECT = .598;
}

