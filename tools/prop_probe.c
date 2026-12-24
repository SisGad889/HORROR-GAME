// Independent vertex audit of the rigid parts and the recorded plastic folds.
// The shape is exported in body coordinates, including the ten possible dents.
#include <math.h>

static float inset(const float *folds,float x,float y,float z,int lid) {
    float maximum=0;
    for(int i=0;i<(int)folds[120];i++) {
        const float *f=folds+12*i, *n=f+4, *a=f+8;
        if ((fabsf(n[1])>.5f)!=lid)continue;
        float px=x-f[0],py=y-f[1],pz=z-f[2];
        if(px*n[0]+py*n[1]+pz*n[2]<(lid?-.19f:-.176f))continue;
        float u=(px*a[0]+py*a[1]+pz*a[2])/n[3];
        float h=(lid?n[1]*(px*a[2]-pz*a[0]):py)/a[3];
        if(fabsf(h)>1.29f||fabsf(u)>1.17f)continue;
        float w=1.f-.81f*(u*u+h*h+.25f*u*h);
        if(w<=0)continue;
        float ridge=fmaxf(0,1.f-fabsf(h+.232f*u-.171f*u*u)*6.37f);
        float crease=fmaxf(0,1.f-fabsf(u-h*.39f)*8.34f);
        float profile=(.746f+.18f*ridge*ridge+.074f*crease*crease)*w*w*(1.71f-.71f*w);
        maximum=fmaxf(maximum,f[3]*profile);
    }
    return maximum;
}
// Invert the plastic coordinate chart, then test the deformed lid and
// wall separately. This audit consumes only the recorded transforms,
// load direction and persistent damage, never the collision engine.
static float folded(const float *f,float X,float Y,float Z) {
    const float r=.2905f,h=.4405f,c=f[122],k=1.f-c;
    const int upright=f[123]>6.f;
    float scale=1.f;
    if (upright) {
        Y/=k;
        float u=Y/h;
        if (f[120]>0) {
            X+=.171f*c*(1.f+u)*f[0];
            Z+=.171f*c*(1.f+u)*f[2];
        }
        float rho=hypotf(X,Z),tx=rho>0?X/rho:0,tz=rho>0?Z/rho:0;
        float petal=tx*(tx*tx-3.f*tz*tz);
        float dip=f[120]>0?(f[0]*tx+f[2]*tz)/r:0;
        float skew=2.f*tx*tz;
        float wave=cosf(10.51f*u+(.726f-.535f*u)*petal+(.954f*u+.411f)*skew+.84f*dip-.53f*tz);
        float edge=fminf(1.f,fmaxf(0.f,(.972f-fabsf(u))*8.f));
        float w=wave/(.407f+.593f*fabsf(wave));
        float ratio=1.f+c*(.035f+.056f*dip+.062f*petal+edge*(.077f+(.282f-.062f*petal+.051f*skew)*w+.102f*skew+.049f*tx));
        X/=ratio; Z/=ratio;
    } else {
        float a=cosf(f[123]),b=sinf(f[123]);
        float along=(a*X+b*Z)/k, u=along/r;
        float ratio=1.f+c*(.386f+.063f*cosf(10.3f*Y/h+u)+.044f*sinf(17.f*Y/h-3.1f*u));
        float across=(a*Z-b*X)/ratio;
        X=a*along-b*across;
        Z=b*along+a*across;
        float len=hypotf(X,Z);
        if (len>.0001f) scale=1.f/sqrtf(1.f+(1.f/(k*k)-1.f)*(along*along/(len*len)));
    }
    const float len=hypotf(X,Z);
    float L=r-len,D=h-fabsf(Y);
    if (len>.001f) L-=inset(f,X*r/len,Y,Z*r/len,0);
    if (D<.173f) D-=inset(f,X,copysignf(h,Y),Z,1);
    return fminf(L*scale,D*(upright?k:1.f));
}
#define dot(a) (a[0]*x+a[1]*y+a[2]*z)
void probes(const float *mesh,int n,int count,const float *props,const float *deformations,float *stats) {
    for(int k=0;k<count;k++){
        const float *s=props+15*k,*a=s,*b=s+3,*c=s+6,*o=s+9,*e=s+12;
        float *t=stats+6*k;
        int cyl=e[0]<0;
        float ex=fabsf(e[0]),ey=e[1],ez=e[2];
        float dy=ex*fabsf(a[1])+ey*fabsf(b[1])+ez*fabsf(c[1]);
        if(cyl)dy=ey*fabsf(b[1])+ex*sqrtf(a[1]*a[1]+c[1]*c[1]);
        const float *folds=deformations+124*k;
        t[4]=cyl?folds[121]:o[1]-dy;
        const float ux=ex*fabsf(a[0])+ey*fabsf(b[0])+ez*fabsf(c[0]);
        const float uz=ex*fabsf(a[2])+ey*fabsf(b[2])+ez*fabsf(c[2]);
        for(int i=0;i<n;++i){
            const float *p=mesh+3*i;
            float y=p[1]-o[1]; if(fabsf(y)>dy)continue;
            float z=p[2]-o[2]; if(fabsf(z)>uz)continue;
            float x=p[0]-o[0]; if(fabsf(x)>ux)continue;
            float Y=ey-fabsf(dot(b)); if(Y<0)continue;
            float X=dot(a),Z=dot(c);
            float L=cyl?ex-sqrtf(X*X+Z*Z):fminf(ex-fabsf(X),ez-fabsf(Z));
            if (cyl && L>0 && folds[122]>0) {
                L=folded(folds,X,dot(b),Z);
            } else if (cyl && L>0 && folds[120]>0) {
                const float r=ex-L;
                if(r>.001f)L-=inset(folds,X*ex/r,dot(b),Z*ex/r,0);
                if(Y<.173f)Y-=inset(folds,X,copysignf(ey,dot(b)),Z,1);
            }
            float d=fminf(Y,L);
            if(d<=0)continue;
            if(d>t[0]){t[0]=d;t[1]=i;t[5]=p[1];}
            t[2]++;if(d>.01)t[3]++;
        }
    }
}
