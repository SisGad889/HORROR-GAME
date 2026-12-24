shader_type canvas_item;
render_mode unshaded;
uniform float pressure = 0.0;
uniform float ache = 0.0;
uniform float fade = 0.0;
uniform float time = 0.0;
void fragment() {
    vec2 p=abs(UV-.5)*2.;
    float d=length(p*vec2(.88,1.1));
    float cycle=fract(time*1.223);
    float beat=exp(-19.*abs(cycle-.15))+.6*exp(-23.*abs(cycle-.39));
    float edge=smoothstep(.454,1.32,d);
    float fog=edge*(ache*.492+pressure*(.221+.12*beat));
    COLOR=vec4(mix(vec3(.26,.009,.006),vec3(.0),fade),clamp(fog+fade,.0,1.));
}
