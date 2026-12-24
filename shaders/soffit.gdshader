shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

// Underside of the poured slabs. These are continuous world coordinates:
// the two ceiling boxes meet inside the same formwork panel at the elbow.
uniform sampler2D finish : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D relief : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D erosion : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D lime : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D aggregate : filter_linear_mipmap_anisotropic, repeat_enable;
varying vec2 world;

void vertex() {
    world=(MODEL_MATRIX*vec4(VERTEX,1.)).xz;
    TANGENT=vec3(1.,0.,0.);
    BINORMAL=vec3(0.,0.,1.);
}

void fragment() {
    vec2 p=world;
    vec2 coarse=texture(erosion,p*.129-.46).gr;
    vec3 chips=texture(aggregate,p*.488).rgb;
    vec3 sand=texture(erosion,p*1.63).rgb;
    float pixel=clamp(max(length(dFdx(p)),length(dFdy(p))),.0005,.027);
    vec2 slab=vec2(1.862,2.911);
    vec2 warped=p+vec2(.723,.519)+.011*(sand.xy-.5)+.028*(chips.xy-.5);
    vec2 cell=floor(warped/slab);
    vec2 panel=fract(warped/slab+.5)-.5;
    vec2 seam=abs(panel)*slab;
    float gap=min(seam.x,seam.y);
    float split=mix(.0038,.011,coarse.g);
    float bind=1.-smoothstep(split-pixel,split+.0036+pixel,gap);
    float lip=1.-smoothstep(split,split+.034+pixel,gap);
    float chip=smoothstep(.454,.704,chips.b+.172*(sand.x-.5))*lip;
    vec2 side=vec2(step(seam.x,seam.y),step(seam.y,seam.x))*sign(panel);
    float mottling=fract(sin(dot(cell,vec2(71.64,122.138)))*6498.5);
    float run=abs(sin(p.x*3.794+coarse.g*3.1+chips.x*.23));
    float leach=(1.-smoothstep(.0,.32,run))*smoothstep(.26,.65,coarse.r);
    // Stagger the finer shuttering grain between pours. Small pin holes
    // left by form ties sit inside the face, away from the wide joints.
    vec2 pin=abs((abs(panel)-.138)*slab);
    float pit=1.-smoothstep(.012,.017+pixel,length(pin));
    float board=abs(fract(warped.x*5.91+.1*chips.r+.048*sand.y)-.5);
    float grain=(1.-smoothstep(.0,.029+pixel*4.,board))*(.36+.56*sand.r);
    vec3 rock=texture(finish,p/2.54).rgb;
    vec3 plaster_base=texture(lime,p*.36+vec2(.21,-.19)).rgb;
    vec3 grit=texture(finish,p.yx*1.64).rgb;
    vec3 color=mix(rock,plaster_base*vec3(.614,.619,.636),.32+.22*coarse.x);
    color=mix(color,grit,.129+chip*.44);
    color*=vec3(.834,.864,.912)*(.846+.22*mottling);
    color*=1.-.172*grain-.238*chip;
    color*=mix(vec3(1.),vec3(.644,.549,.449),leach*.64);
    color*=1.-.71*max(bind,pit);
    vec2 n=texture(relief,p/2.54).rg-.5;
    vec2 micro=texture(relief,p.yx*1.64).gr-.5;
    n=n*.73+micro*.28-side*(lip-bind)*(.152+.116*chip);
    float damp=smoothstep(.64,.88,coarse.y+.16*chips.g-.09*sand.r);
    ALBEDO=color*vec3(.437,.589,.671);
    NORMAL_MAP=vec3(clamp(.5+n,vec2(.025),vec2(.975)),1.);
    NORMAL_MAP_DEPTH=1.;
    ROUGHNESS=clamp(.733+grain*.11-.082*sand.r-.195*damp,.412,.95);
    SPECULAR=.272+.161*damp;
    AO=clamp(.78+.206*chips.g-.19*lip-.274*pit,.18,1.);
    AO_LIGHT_AFFECT=.572;
}

