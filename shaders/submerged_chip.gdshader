shader_type spatial;
render_mode cull_back,depth_draw_never,diffuse_burley,specular_schlick_ggx;
uniform sampler2D aggregates : filter_linear_mipmap,repeat_enable;
uniform sampler2D surface : hint_normal,filter_linear_mipmap,repeat_enable;
uniform sampler2D zbuffer : hint_depth_texture,filter_nearest,repeat_disable;
uniform vec3 variation;

void fragment() {
    // The impact tile sits two millimetres above the continuous water film.
    // Leave the surrounding reflection intact, including over the fractures.
    vec4 projected=INV_PROJECTION_MATRIX*vec4(SCREEN_UV*2.-1.,textureLod(zbuffer,SCREEN_UV,0.).x,1.);
    float gap=(-projected.z/max(.000001,projected.w)+VERTEX.z)*abs(dot(NORMAL,VIEW));
    if (gap<-.00081 || gap>.0094) discard;
    vec2 p=UV*2.-1.;
    p.y*=variation.z;
    vec2 uv=p*.337+variation.xy;
    vec3 grit=texture(aggregates,uv).rgb;
    vec2 rough=texture(surface,uv*1.41).xy-.5;
    float a=atan(p.y,p.x);
    float r=length(p);
    float edge=.284+.046*sin(a*7.+variation.x)+.031*cos(a*13.+variation.y)+.123*rough.x;
    float hollow=1.-smoothstep(edge-.128,edge+.041,r);
    float split=abs(fract(a*1.27323954+variation.x+.079*grit.b)-.5);
    float crack=(1.-smoothstep(.0,.017,split*r))*(1.-smoothstep(.221,.458+.37*grit.r,r));
    float lip=smoothstep(edge-.118,edge,r)*(1.-smoothstep(edge,edge+.083,r));
    float stain=max(max(hollow*.84,lip*.55),crack*.61);
    if (stain<.017) discard;
    vec3 chip=vec3(.076,.069,.056)*(.23+.91*grit.b+.68*rough.x);
    ALBEDO=mix(vec3(.0024,.0021,.0017),chip,lip*(1.-crack));
    ALPHA=stain;
    NORMAL_MAP=vec3(.5+rough*.25+vec2(-p.x,p.y)*lip*.263,1.);
    ROUGHNESS=.217+.216*lip;
    SPECULAR=.49;
}
