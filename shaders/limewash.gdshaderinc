// The 24 m panels meet only at changes of axis. Project by dominant axis
// so the chart continues across the corridor's sloping returns.
uniform sampler2D limewash : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D relief : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D erosion : filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec3 enamel : source_color = vec3(.253, .373, .354);
uniform float stripe_height = 1.35;

vec2 plaster_chart(vec3 point, vec3 face) {
    vec2 p;
    if (abs(face.x) > abs(face.z)) {
        p = face.x > 0. ? vec2(9.50-point.z, 0.) : vec2(14.50+point.z, 3.);
    } else {
        p = face.z > 0. ? vec2(2.17+point.x, 0.) : vec2(21.87-point.x, 3.);
    }
    return p + vec2(0.,2.92-point.y);
}

// Keep the ordinary skim, the old lime below it, and the exposed aggregate
// separate. The same profile follows every fragment of the breakable wall.
void lime_surface(vec2 chart, float y, vec3 ray, vec3 chips, vec2 stone_normal, vec2 flake,
        out vec3 base, out float rough, out float spec, out vec3 detail, out float ao,
        out float coat) {
    vec2 panel = chart / vec2(24.,6.);
    // The machinery hall continues above the original spring line.
    panel.y+=max(0.,y-2.875)/3.;
    vec4 wear = texture(limewash,panel);
    // Look into the exposed 3–10 mm layer. At oblique angles the side
    // of the missing skim occludes some of the aggregate underneath.
    vec2 dx = dFdx(panel);
    vec2 dy = dFdy(panel);
    float ledge = .0;
    if (wear.a>.183 && flake.y<.5) {
        float depth = mix(.0032,.0108,smoothstep(.57,.823,wear.a));
        vec2 shift = ray.xy*depth / (max(ray.z,.31)*vec2(24.,6.));
        vec4 back = textureGrad(limewash,panel+shift,dx,dy);
        ledge = smoothstep(.074,.312,wear.a-back.a);
        wear.b = mix(wear.b,back.b,(1.-ledge)*.45);
    }
    vec2 uv = chart * vec2(.431,.521) + vec2(.529,.417);
    vec3 glaze = texture(erosion, uv).rgb;
    vec3 bloom = texture(erosion, chart*vec2(.197,.339)+.173).rgb;
    vec2 pore = texture(relief, uv).rg-.5;
    float fine = dot(chips, vec3(.23,.66,.11));
    float speck = clamp((fine-.209)*.95 + (glaze.b-.68)*.48,-.218,.265);
    float runoff = mix(glaze.g,bloom.g,.61);
    float weather = clamp(wear.b + speck*.35 - (runoff-.52)*.248,0.,1.);
    float wet = 1.-smoothstep(.082,.459,weather);
    float splash = 1.-smoothstep(.081,.635,y + .26*(weather-.46) + .27*speck);
    float crown = 1.-smoothstep(.016,.417,2.77-y + .21*(weather-.44));

    float layer = wear.a + .187*speck;
    float lost = smoothstep(.176,.487,layer);
    float stone = smoothstep(.54,.739,layer);
    float occluded = smoothstep(.544,.693,layer)*(1.-smoothstep(.693,.812,layer));
    occluded += smoothstep(.848,.978,layer);
    // Geometry covers some loose edges. Its face keeps the old paint,
    // the back and the torn cross section show chalk.
    lost = mix(lost,flake.x,flake.y);
    stone *= 1.-flake.y;
    occluded *= 1.-flake.y;
    coat = 1.-lost;
    float line = y + .009*(glaze.g-.5) + .015*speck + .009*(weather-.52);
    float aa = clamp(.58*fwidth(line),.0014,.014);
    float low = 1.-smoothstep(stripe_height-aa,stripe_height+aa,line);
    float salt = smoothstep(.042,.174,speck + .137*(.5-glaze.r) + .035*splash);
    float scars = smoothstep(.135,.202,speck + .12*(.5-glaze.r) + .035*splash);
    vec3 lime = vec3(.197,.254,.265);
    vec3 paint = mix(lime,enamel,low);
    paint = mix(paint,vec3(.236,.183,.131),(salt*.23+scars*.571)*low);
    vec3 chalk = mix(vec3(.181,.157,.123),vec3(.327,.292,.234),bloom.r);
    vec3 mortar = vec3(.189,.178,.161) * (.518 + 2.19*fine);
    vec3 dry = mix(paint,mix(chalk,mortar,stone),lost);
    dry = mix(dry,vec3(.225,.179,.126)*(.447+.97*glaze.g),ledge*.74);
    vec3 leach = mix(vec3(1.),vec3(.699,.588,.463),wet);
    float tide = (1.-.361*splash)*(1.-.329*crown);
    float lightness = clamp(.239 + 1.359*weather + .88*speck, .248,1.52);
    // The primer is grey-green. Moisture stains at the base pick up
    // the cooler oxide, while a broken edge reveals pale warm plaster.
    dry*=mix(vec3(1.),vec3(.719,.949,1.092),low*coat);
    dry*=1.+.139*lost*(1.-stone)+.167*flake.x*flake.y;
    base = dry*leach*tide*lightness*(1.-.467*occluded);
    rough = clamp(.809-.147*low*coat - .261*wet - .098*splash + .114*stone + .177*speck, .389,.952);
    spec = .276 + .051*low*coat + .07*wet;
    vec2 relief_xy = (wear.rg-.5)*(1.-flake.y);
    relief_xy += mix(.69*pore,1.18*stone_normal,stone);
    relief_xy += stone_normal*.271;
    detail = vec3(.5+relief_xy,1.);
    ao = .961 - .37*occluded - .098*splash;
}
