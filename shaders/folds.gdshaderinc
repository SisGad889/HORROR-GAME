// Same material map as DrumShell::material in tools/native/drum.cpp.
// Three vectors per dent: centre/depth, normal/width, across/length.
// The undeformed vertex still carries its original paint and blood chart.
uniform vec4 folds[30];
uniform int fold_count = 0;
uniform vec4 compression = vec4(0.,1.,0.,0.);
const float drum_radius = .2905;
const float drum_height = .4405;

float inset(vec3 p, bool lid) {
    float depth=0.;
    for (int i=0; i<fold_count; i++) {
        vec4 n=folds[3*i+1];
        if ((abs(n.y)>.5)!=lid) continue;
        vec4 centre=folds[3*i];
        vec4 across=folds[3*i+2];
        vec3 delta=p-centre.xyz;
        if (dot(delta,n.xyz)<(lid?-.19:-.176)) continue;
        float u=dot(delta,across.xyz)/across.w;
        float h=(lid?dot(delta,cross(n.xyz,across.xyz)):delta.y)/n.w;
        if (abs(h)>1.29 || abs(u)>1.17) continue;
        float w=max(0.,1.-.81*(u*u+h*h+.25*u*h));
        float ridge=max(0.,1.-abs(h+.232*u-.171*u*u)*6.37);
        float crease=max(0.,1.-abs(u-h*.39)*8.34);
        float crown=(.746+.18*ridge*ridge+.074*crease*crease)*w*w*(1.71-.71*w);
        depth=max(depth,centre.w*crown);
    }
    return depth;
}

vec3 fold_point(vec3 p) {
    vec3 q=p;
    if (fold_count>0) {
        vec3 radial=vec3(p.x,0.,p.z);
        float r=length(radial);
        if (r>.00002) {
            vec3 along=radial/r;
            float d=inset(along*drum_radius+vec3(0.,p.y,0.),false);
            q-=along*(d*min(r/drum_radius,1.));
        }
        if (abs(p.y)>.19) {
            float side=sign(p.y);
            float d=inset(radial+vec3(0.,side*drum_height,0.),true);
            q.y-=side*d*clamp((abs(p.y)-.19)/(drum_height-.19),0.,1.);
        }
    }
    float load=compression.w;
    if (load<=0.) return q;
    vec3 axis=compression.xyz;
    float h=dot(axis,q);
    vec3 other=q-axis*h;
    vec3 v=axis*(h*(1.-load));
    if (axis.y<.5) {
        float u=h/drum_radius;
        float y=other.y/drum_height;
        float rate=.386+.063*cos(10.3*y+u)+.044*sin(17.*y-3.1*u);
        v+=other*(1.+load*rate);
        v.y=q.y;
    } else {
        float u=h/drum_height;
        vec3 t=other/max(length(other),1.e-10);
        vec3 offset=fold_count>0?vec3(folds[0].x,0.,folds[0].z):vec3(0.);
        float lobes=(t.x*t.x-t.z*t.z)*t.x-2.*t.x*t.z*t.z;
        float dip=dot(t,offset)/drum_radius;
        float skew=2.*t.x*t.z;
        float turn=(.726-.535*u)*lobes+(.954*u+.411)*skew+.84*dip-.53*t.z;
        float wave=cos(10.51*u+turn);
        float pleat=wave/(.407+.593*abs(wave));
        float rim=clamp((.972-abs(u))*8.,0.,1.);
        float flare=.282-.062*lobes+.051*skew;
        float rate=.035+.056*dip+.062*lobes+rim*(.077+flare*pleat+.102*skew+.049*t.x);
        v+=other*(1.+load*rate)+offset*(-.171*load*(1.+u));
    }
    return v;
}

void buckle(inout vec3 p, inout vec3 n, inout vec3 tangent, inout vec3 binormal) {
    vec3 prev=p;
    p=fold_point(prev);
    if (dot(p-prev,p-prev)<.000000001) return;
    vec3 across=cross(n,tangent);
    vec3 a=tangent*.00194;
    vec3 b=across*.00194;
    vec3 u=fold_point(prev+a)-fold_point(prev-a);
    vec3 w=fold_point(prev+b)-fold_point(prev-b);
    vec3 next=cross(u,w);
    if (dot(next,next)<=.001*dot(u,u)*dot(w,w)) return;
    n=normalize(next);
    tangent=normalize(u);
    binormal=cross(n,tangent)*sign(dot(across,binormal));
}
