shader_type canvas_item;
render_mode unshaded, blend_disabled;
uniform sampler2D frame : hint_screen_texture, filter_linear_mipmap, repeat_disable;

uniform bool broad = false;

void fragment() {
    vec2 uv = SCREEN_UV;
    float dist = uv.x * max(1.0, SCREEN_PIXEL_SIZE.y / SCREEN_PIXEL_SIZE.x * .5625);
    float shade = 1.0 - smoothstep(.08, .74, dist);
    if (broad) shade=max(shade,.87*(1.-smoothstep(.59,.87,dist)));
    vec3 picture = textureLod(frame, uv, .28 + 2.45 * shade).rgb;
    float vignette = dot(uv - vec2(.52, .48), uv - vec2(.52, .48));
    float luma = dot(picture, vec3(.24, .65, .11));
    vec3 washed = mix(picture, vec3(luma), .26 + .34 * shade);
    float grain = fract(52.982 * fract(dot(FRAGCOORD.xy, vec2(.06711056,.00583715)))) - .5;
    vec3 toned = mix(washed * (.84 - vignette * 1.2), vec3(.033,.029,.026), .91 * shade);
    COLOR = vec4(toned + grain * (.022 + .011 * shade), 1.0);
}
