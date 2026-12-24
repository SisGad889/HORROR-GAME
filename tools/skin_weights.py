"""Segment and diffuse weights along the welded surface, before splitting UV seams."""
import numpy as np
from scipy.sparse import coo_matrix,diags
from scipy.spatial import cKDTree
from collar import relax as relax_skin
from anatomy import ARMS, CHEEKS, EYES, digits


def fade(a,b,x):
    t = np.clip((x-a)/(b-a), 0., 1.)
    return t*t*(3.-2.*t)


def ellipsoid(v,c,r):
    return np.linalg.norm((v-c)/r,axis=1)


def closest(v, chain):
    d=np.diff(chain,axis=0)
    lengths=np.linalg.norm(d,axis=1)
    proj=(np.sum((v[:,None,:]-chain[None,:-1,:])*d[None,:,:],axis=2)/lengths**2).clip(0,1)
    line=chain[None,:-1,:]+d[None,:,:]*proj[:,:,None]
    dist=np.linalg.norm(v[:,None,:]-line,axis=2)
    which=np.argmin(dist,axis=1)
    arc=np.r_[0,np.cumsum(lengths)]
    ij=np.arange(len(v)),which
    return dist[ij],arc[which]+lengths[which]*proj[ij],arc


class Painter:
    def __init__(self, v, f, rig):
        self.v = v
        self.f = f
        self.rig = rig
        self.ids = {k:i for i,k in enumerate(rig.bones)}
        self.w = np.zeros((len(v),len(self.ids)),'f')
        self.particle_verts = np.array([rig.bones['Tissue'+str(k)][1] for k in range(len(rig.soft))])
        self.rows = np.arange(len(v))
        self.relax=np.full(len(v),.78,'f')
        self.body()
        self.face()
        self.limbs()
        self.diffuse()

    def layer(self,bone,alpha):
        take=alpha>1e-5
        a=alpha[take].astype('f')
        self.w[take]*=1.-a[:,None]
        self.w[take,self.ids[bone]]+=a

    def fat(self,start,stop,mask,sigma,k=7):
        use=mask>1e-6
        pp=self.particle_verts[start:stop]
        dist,ii=cKDTree(pp).query(self.v[use],k=k)
        w=np.exp(-.5 * (dist/sigma)**2)
        w/=np.maximum(1.e-25,w.sum(1,keepdims=True))
        self.w[use]*=1-mask[use,None]
        self.w[self.rows[use,None],ii+self.ids['Tissue0']+start]+=mask[use,None]*w

    def body(self):
        v=self.v
        x,y,z=v.T
        ax=np.abs(x)
        self.w[:,self.ids['Spine4']]=1.
        self.fat(0,91, np.ones(len(x)),.177)
        neck=fade(.58,1.32,y)*fade(-.72,.34,z)
        self.layer('Neck', neck*.51)
        skull=np.maximum(fade(.65,1.39,y)*fade(-.45,.29,z),fade(.55,1.05,z)*fade(.271,.64,y))
        skull=np.maximum(skull,fade(1.37,1.86,y)*fade(-.48,-.12,z))
        skull*=fade(.884,.532,ax)
        self.layer('Skull', skull)
        for i,c in enumerate(CHEEKS):
            soft=1-fade(.51,1.46,ellipsoid(v,c,[.193,.218,.204]))
            soft*=fade(.186,.332,np.abs(x-.058))*fade(.934,1.078,y)*fade(1.59,1.397,y)
            self.fat(91+i*13,91+(i+1)*13,soft*.95,.098,6)

    def face(self):
        v=self.v
        x,y,z=v.T
        side=np.abs(x-.07)
        cut=1.09+.091*(x-.074)
        # Tight separation between opposing teeth, broader at the hinge.
        width=.008+.135*fade(.219,.465,side)+.087*fade(1.16,.85,z)
        jaw=fade(cut+width,cut-width,y)*fade(.72,1.116,z)
        jaw*=fade(.543,.305,side)*fade(.313,.522,y)
        jaw=np.maximum(jaw,fade(1.073,1.15,z)*fade(.38,.28,side)*fade(cut+.007,cut-.007,y)*fade(.463,.55,y))
        self.layer('Jaw',jaw)
        self.layer('Chin',fade(1.25,.25,ellipsoid(v,(.076,.646,1.282),(.209,.129,.125)))*.64)
        self.layer('LipSuperior',fade(1.24,.39,ellipsoid(v,(.065,1.331,1.383),(.214,.073,.086)))*fade(1.27,1.312,y))
        self.layer('LipInferior',fade(1.1,.37,ellipsoid(v,(.09,.73,1.392),(.23,.067,.095)))*fade(.789,.744,y))
        tongue=fade(.889,1.028,z)*fade(1.242,1.122,z)*fade(.205,.101,side)*fade(.864,.966,y)*fade(1.136,1.052,y)
        self.layer('Tongue',tongue)
        self.layer('TongueTip',tongue*fade(1.006,1.118,z))
        for i,(cx,cy,cz,rad) in enumerate(EYES):
            s=i*2-1
            q=ellipsoid(v,(cx,cy,cz),(rad,rad,rad))
            self.layer('Brow'+str(i),fade(1.25,.36,ellipsoid(v,(cx,cy+.119,cz-.007),(.195,.109,.114)))*fade(1.04,1.35,q))
            self.layer('Skull',fade(1.29,1.01,q))
            self.layer(f'Ear{i}',fade(1.26,.65,ellipsoid(v,(s*.625,1.198,.777),(.142,.157,.21)))*.86)
            self.layer(f'Bud{i}',fade(1.35,.52,ellipsoid(v,(s*.727,1.539,.247),(.097,.107,.116)))*.93)
            self.layer(f'Vestige{i}',fade(1.2,.51,ellipsoid(v,(s*.727,1.476,.334),(.084,.103,.112)))*.98)
            self.layer(f'Gland{i}',fade(1.34,.4,ellipsoid(v,(s*.665,.91,.573),(.152,.236,.153)))*.89)
        self.relax[(z>1.0)&(side<.38)&(y<1.38)]=.22

    def limbs(self):
        v=self.v
        x,y,z=v.T
        ax=abs(x)
        # Mark distal patches first. Diffusion is constrained by the real
        # edge graph, so a nearby finger across a narrow gap stays separate.
        for i,landmarks in enumerate(ARMS):
            a=i//2
            s=i%2*2-1
            chain=np.array(landmarks)
            fingers=digits(i)
            if a==0:
                mask=fade(.67,1.13,ax+.16*fade(.1,.55,z))*fade(-.42,.16,z)*fade(1.09,.79,y)
                mask=np.maximum(mask,fade(.44,.9,z)*fade(.94,.59,y)*fade(.482,.819,ax))
                mask=np.maximum(mask,fade(.88,1.095,z)*fade(.48,.595,ax)*fade(.65,.39,y))
                mask=np.maximum(mask,fade(.9,1.17,ax)*fade(-.42,-.104,z)*fade(.94,.628,y)*fade(.084,.34,y))
                mask*=fade(.016,.175,y)
                mask=np.maximum(mask,fade(.46,.79,z)*fade(.47,.775,ax)*fade(.96,.61,y))
                mask=np.maximum(mask,fade(.996,1.212,z)*fade(.482,.591,ax)*fade(.53,.295,y))
                mask=np.maximum(mask,fade(.971,1.30,ax)*fade(-.24,.1,z)*fade(1.05,.63,y))
                # The posterior shoulder fold is wider than the hard arm.
                # It belongs to the outer ring of the soft volume.
                mask *= 1.-.94*fade(.95,1.222,ax)*fade(.342,-.113,z)*fade(1.08,.87,y)
                mask *= 1.-fade(1.0,.786,ax)*fade(.83,.468,z)*fade(.421,.283,y)
            elif a==1:
                mask=fade(.75,1.047,ax)*fade(.941,1.124,y)*fade(1.56,1.326,y)*fade(-.22,.134,z)
                mask=np.maximum(mask,fade(1.031,1.245,ax)*fade(.949,1.14,y)*fade(1.59,1.406,y)*fade(-.022,.172,z))
                mask=np.maximum(mask,fade(1.155,1.392,ax)*fade(.8,.946,y)*fade(1.71,1.41,y)*fade(.018,.19,z))
                if i==2:
                    mask=np.maximum(mask,fade(1.25,1.403,ax)*fade(.621,.829,y)*fade(.21,.464,z))
                    mask=np.maximum(mask,fade(1.36,1.433,ax)*fade(.35,.514,z)*fade(.62,.85,y))
                else:
                    mask=np.maximum(mask,fade(1.345,1.505,ax)*fade(.708,.87,y)*fade(.022,.14,z)*fade(1.921,1.744,y))
            else:
                mask=fade(.673,1.005,ax)*fade(1.251,1.584,y)*fade(.435,.176,z)
                mask=np.maximum(mask,fade(.915,1.179,ax)*fade(1.406,1.637,y)*fade(.403 if i==4 else .18,.135 if i==4 else -.01,z))
                mask=np.maximum(mask,fade(1.,1.215,ax)*fade(1.72,1.911,y))
                # The raised tip of the adjacent right web looks close in
                # projection. Keep every nearby claw weight off that hand.
                mask *= 1.-fade(1.099,1.297,ax)*fade(1.786,1.675,y)*fade(.058,.171,z)
                if i==4:
                    mask *= 1.-fade(.342,.51,z)
            mask *= x*s > .54
            take=np.flatnonzero(mask>1e-5)
            p=v[take]
            w=np.zeros((len(take),len(self.ids)),np.float32)
            prefix=f'A{i}_'
            _,arc,stations=closest(p,chain)
            # Smooth each hinge in physical distance; interpolate wrist twist
            # over the distal forearm so rolling the palm won't pinch the skin.
            prev=1.
            for j in range(len(chain)-1):
                at=stations[j+1]
                width=[.235,.098,.116][a]
                if j==len(chain)-2:
                    roll=fade(stations[j]+.29*(at-stations[j]),at-.09*(at-stations[j]),arc)
                    u=fade(at-[.134,.063,.071][a],at+.014,arc)
                    w[:,self.ids[prefix+str(j)]]=prev*(1.-roll)
                    w[:,self.ids[prefix+'Roll']]=prev*roll*(1-u)
                    w[:,self.ids[prefix+'Palm']]=prev*roll*u
                else:
                    ahead=fade(at-width,at+width,arc)
                    w[:,self.ids[prefix+str(j)]]=prev*(1.-ahead)
                    prev=prev*ahead
            finger_dist=np.full(len(p),1e3)
            fd=np.zeros_like(w)
            amounts=np.zeros(len(p))
            for j,points in enumerate(fingers):
                dist,run,stations=closest(p,points)
                radius=[.087,.052,.045][a]
                # Include a short extrapolation into the webbing.
                u=(points[1]-points[0])/stations[1]
                behind=np.minimum(0,(p-points[0])@u)
                amp=fade(radius*1.67,radius*.98,dist)*fade(-radius*1.14,radius*.49,run+behind)
                amp=np.maximum(amp,fade(radius*1.96,radius*.71,dist)*fade(0.,radius*1.8,run))
                if a==1:
                    amp=np.maximum(amp,fade(.152,.117,dist)*fade(.024,.132,run))
                    amp=np.maximum(amp,fade(.171,.09,dist)*fade(stations[-2]-.062,stations[-2]+.019,run))
                nearer=dist<finger_dist
                finger_dist[nearer]=dist[nearer]
                amounts[nearer]=amp[nearer]
                fd[nearer]=0
                prev=np.ones(len(p))
                for k,at in enumerate(stations[1:]):
                    width=min([.077,.042,.046][a],.49*(at-stations[k]))
                    if k==len(stations)-2:
                        t=fade(stations[-2]-.002,at-.012,run) if a==1 else fade(stations[-2],at-.015,run)
                    else:
                        t=fade(at-width,at+width,run)
                    fd[nearer,self.ids[f'{prefix}D{j}_{k}']]=(prev*(1-t))[nearer]
                    prev*=t
                fd[nearer,self.ids[f'{prefix}D{j}_{len(stations)-1}']]=prev[nearer]
            w=w*(1-amounts[:,None])+fd*amounts[:,None]
            self.w[take]=self.w[take]*(1.-mask[take,None])+w*mask[take,None]
            self.relax[take[amounts>.95]]=.52

    def diffuse(self):
        f=self.f
        pairs=np.concatenate((f[:,[0,1]],f[:,[1,2]],f[:,[2,0]]))
        mat=coo_matrix((np.ones(len(pairs),'f'),(pairs[:,0],pairs[:,1])),shape=(len(self.v),len(self.v))).tocsr()
        mat=mat+mat.T
        mat=diags(self.relax/np.maximum(np.asarray(mat.sum(1)).ravel(),1.))@mat + diags(1.-self.relax)
        # Smooth weights along shared edges (stitched UV seams) before limiting
        # influence count. Match the four-weight glTF skin path.
        for k in range(13):
            self.w=mat@self.w
        joints=np.argpartition(self.w,-4,axis=1)[:,-4:]
        w=np.take_along_axis(self.w,joints,axis=1)
        order=np.argsort(-w,axis=1)
        self.joints=np.take_along_axis(joints,order,axis=1).astype('uint16')
        self.weights=np.take_along_axis(w,order,axis=1)
        self.weights/=self.weights.sum(1,keepdims=True)
        self.joints[self.weights<1.e-7]=0
        patches=self.v,self.f,self.joints,self.weights,list(self.rig.bones),fade
        relax_skin(*patches)
        relax_skin(*patches,iterations=202,hold=.0012,shoulders=True)
        assert np.isfinite(self.weights).all() and (self.weights.max(1)>.24999).all()
        del self.w
