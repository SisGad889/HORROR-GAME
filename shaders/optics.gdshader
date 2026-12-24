shader_type canvas_item;
render_mode unshaded, blend_disabled;
uniform sampler2D frame : hint_screen_texture, filter_linear, repeat_disable;
uniform float edge_falloff : hint_range(0.,1.) = .287;
uniform float clarity : hint_range(0.,.5) = .218;
uniform float stock : hint_range(0.,.03) = .0048;
void fragment() {
    vec2 dir = SCREEN_UV-.5;
    float r2 = dot(dir,dir)*2.;
    vec2 dx = vec2(SCREEN_PIXEL_SIZE.x,0.);
    vec2 dy = vec2(0.,SCREEN_PIXEL_SIZE.y);
    vec3 central = textureLod(frame,SCREEN_UV,0.).rgb;
    vec3 above = textureLod(frame,SCREEN_UV+dy,0.).rgb;
    vec3 below = textureLod(frame,SCREEN_UV-dy,0.).rgb;
    vec3 left = textureLod(frame,SCREEN_UV-dx,0.).rgb;
    vec3 right = textureLod(frame,SCREEN_UV+dx,0.).rgb;
    vec3 diffuse = (above+below+left+right)*.25;
    vec3 c = central + clarity*clamp(central-diffuse,vec3(-.06),vec3(.132));
    // A soft toe preserves wet detail in the shade. Keep the lamp whites
    // neutral. Copper and sodium highlights stay warm in their own light.
    float luma=dot(c,vec3(.258,.634,.108));
    float low=1.-smoothstep(.20,.465,luma);
    float white=smoothstep(.29,.83,luma);
    float warmth=smoothstep(.03,.208,c.r-c.b);
    float shadow=.065*(1.-exp(-12.4*luma))*low*(1.-.316*warmth);
    float lift=.064*white*(1.-smoothstep(.75,1.,luma));
    c*=1.-shadow/max(luma,.004);
    c+=lift;
    float tint=low*(1.-smoothstep(.034,.199,c.r-c.b));
    c*=mix(vec3(1.),vec3(.877,1.024,1.065),tint);
    float floor_value=dot(c,vec3(.239,.658,.103));
    c=mix(vec3(floor_value),c,.877+.123*smoothstep(.01,.132,luma));
    c *= 1.-smoothstep(.01,.925,r2)*edge_falloff;
    float grain = fract(52.982 * fract(dot(FRAGCOORD.xy + floor(18.*TIME),vec2(.06711056,.00583715))))-.5;
    c+=grain*stock*(.32+.81*smoothstep(.015,.16,luma));
    COLOR=vec4(max(c,vec3(.0)),1.);
}
