// The generated atlas supplies only wetting coverage and optical density.
// Pigment, sheen and direction of the reflected light come from the room.
vec2 wet_print(sampler2D stamps,vec2 coord,float quadrant,vec2 dx,vec2 dy) {
    vec2 shift=vec2(mod(quadrant,2.),floor(quadrant*.5));
    vec2 st=(coord*.992+.004+shift)*.5;
    vec4 ink=textureGrad(stamps,st,dx*.496,dy*.496);
    vec2 fade=smoothstep(vec2(.0),vec2(.024),min(coord,1.-coord));
    float cover=ink.a*fade.x*fade.y;
    float h=cover*clamp(.24+.986*(1.-ink.r)+.038*ink.g,.0,1.);
    return vec2(cover,h);
}
