shader_type canvas_item;
render_mode unshaded;
uniform sampler2D abrasion : filter_linear_mipmap,repeat_enable;
varying vec2 p;

void vertex() {
    p=VERTEX;
}

void fragment() {
    vec3 wide=texture(abrasion,p/439.+vec2(.33,.06)).rgb;
    vec3 pitting=texture(abrasion,p/883.+vec2(.08,.38)).rgb;
    float grit=fract(52.982*fract(dot(floor(p*1.871),vec2(.06711056,.00583715))));
    float lost=smoothstep(.587,.757,.64*pitting.b+.45*wide.b+.19*grit);
    float white=.814+.18*wide.r+.132*grit;
    COLOR=vec4(COLOR.rgb*white,COLOR.a*(1.-.94*lost));
}
