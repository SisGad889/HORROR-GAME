shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
#include "res://shaders/coating.gdshaderinc"
#include "res://shaders/highlights.gdshaderinc"

uniform sampler2D rusted : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D relief : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D patina : filter_linear_mipmap, repeat_enable;
uniform float waterline = .105;
varying float elevation;

void vertex() {
    local_point = VERTEX;
    local_normal = NORMAL;
    elevation = (MODEL_MATRIX * vec4(VERTEX, 1.)).y;
}

void fragment() {
    vec3 n = normalize(local_normal);
    float edge = COLOR.r;
    float inside = COLOR.b;
    vec2 uv = mix(UV, local_point.xz, smoothstep(.73,.97,abs(n.y)) *
        (1.-smoothstep(-.96,-.84,local_point.y/half_size.y)) * COLOR.a);
    uv += cylinder ? vec2(.398,.683) : vec2(.831,.493);
    vec3 patina_field = texture(patina,uv*1.67).rgb;
    vec3 flake = texture(patina,uv*6.28+.47).rgb;
    vec3 grit = texture(patina,uv*18.6-.28).rgb;
    vec2 metal_uv = uv*2.83;
    vec3 iron = texture(rusted,metal_uv).rgb;
    vec3 bump = texture(relief,metal_uv).rgb;
    // The oxide runs down from the rolled lip. Keep the stains locked
    // to the piece as it tips and rolls, independently of the waterline.
    float h = local_point.y/half_size.y;
    float rain = texture(patina,vec2(uv.x*6.91+.147*patina_field.r,uv.y*.88)).r;
    float leak = smoothstep(.57,.84,rain+.073*flake.r)*smoothstep(-.61,.91,h+.49*grit.g);
    float line = 1.-smoothstep(.018,.064,abs(h+.58+.17*patina_field.g));
    float speck = .31*patina_field.r+.42*flake.r+.27*grit.g;
    float decay = speck+.212*edge+.158*leak+.064*line+.33*COLOR.g+.05*inside;
    float exposed = smoothstep(.699,.756,decay);
    float oxide = smoothstep(.584,.728,decay+.077*patina_field.r);
    vec3 base = cylinder ? vec3(.553,.506,.414) : vec3(.476,.414,.309);
    base *= .75+.27*patina_field.g+.125*grit.r;
    base *= 1.-inside*(.076+.28*(1.-smoothstep(-.9,.61,h)));
    base *= mix(vec3(1.),vec3(.675,.423,.241),clamp(.65*leak+.39*line+.42*oxide,.0,1.));
    vec3 stain = mix(vec3(.194,.068,.017),vec3(.049,.016,.005),flake.r);
    vec3 steel = iron*vec3(.74,.508,.321)+vec3(.011,.005,.002);
    base = mix(base,stain,oxide*.77);
    base = mix(base,steel,exposed);
    float moisture = 1.-smoothstep(.004,.042,elevation-waterline-.009*patina_field.g);
    base *= 1.-.27*moisture;
    float rough = mix(.395+.107*grit.g,.637,exposed)-.122*moisture;
    float metal = .052+.38*exposed;
    float relief_gain = .047+.86*exposed+.245*oxide;
    if (stained) {
        vec2 wet = film_at(local_point,n);
        float coverage = smoothstep(.037+.086*grit.r,.421,wet.r);
        base = mix(base,coating_tint(wet,flake.b),coverage);
        metal *= 1.-coverage;
        rough = mix(rough,.415-.165*wet.g,coverage);
        relief_gain *= 1.-.83*coverage*wet.g;
    }
    ALBEDO = base;
    ROUGHNESS = filtered_roughness(rough,NORMAL,(bump.xy-.5)*relief_gain);
    SPECULAR = .385;
    METALLIC = metal;
    AO = 1.-inside*.39*(1.-smoothstep(-.83,.92,h));
    AO_LIGHT_AFFECT = .48;
    NORMAL_MAP = bump;
    NORMAL_MAP_DEPTH = relief_gain;
}
