"""Measured rest landmarks of the multiview reconstruction, in Godot metres.
All local frames are initially parallel. The runtime can transport a segment
by its rest vector without relying on a DCC's bone-axis convention.
"""
import numpy as np
from scipy.spatial import ConvexHull

# Fit the source landmarks in their measured coordinates. Convert to the
# full adult size only on export, including inverse binds and support hulls.
BUILD_SCALE = 1.06
EYES = [(-.25152,1.53582,1.15978,.10128), (.29241,1.64266,1.10882,.09982)]
SPINE = [(-1.60,.26),(-1.21,.43),(-.78,.57),(-.36,.71),(0.,.77),(.35,.76),(.69,.64)]
# Height and radii at floor, lower roll, mid-mass, shoulder and dorsal fold.
SECTIONS = [
    (.60, .390,.472,.426,.276,.140),
    (1.09,.796,.826,.761,.576,.30),
    (1.42,1.001,1.052,.903,.765,.482),
    (1.62,.985,1.081,1.294,.882,.639),
    (1.67,.919,1.161,1.342,1.016,.724),
    (1.48,.841,1.039,1.176,.947,.688),
    (.98,.50,.686,.651,.538,.322),
]
CHEEKS = [(-.371,1.205,1.157),(.468,1.257,1.093)]

# Shoulder, elbow(s), carpus. On the middle pair a second hinge reverses
# the bend between the radial fold and the webbed palm.
ARMS = [
    [(-.87,.713,-.016),(-1.257,.607,.433),(-1.175,.323,.973)],
    [(.88,.707,-.015),(1.282,.598,.423),(1.221,.321,.972)],
    [(-.808,1.365,.032),(-1.074,1.186,.215),(-1.217,1.328,.372),(-1.357,1.154,.559)],
    [(.811,1.348,-.012),(1.071,1.18,.104),(1.237,1.281,.253),(1.365,1.141,.387)],
    [(-.766,1.536,.034),(-1.216,1.718,-.04),(-1.500,1.919,.167)],
    [(.781,1.551,-.05),(1.233,1.723,-.168),(1.514,1.933,-.028)],
]
# The lower pair have a small rear spur in addition to the six large claws.
FORE_DIGITS = [
    [(.910,.239,1.132),(.803,.202,1.223),(.691,.158,1.312),(.616,.045,1.385)],
    [(.981,.244,1.352),(.898,.228,1.459),(.836,.147,1.60),(.788,.025,1.711)],
    [(1.100,.249,1.374),(1.072,.232,1.55),(1.061,.152,1.708),(1.036,.013,1.829)],
    [(1.270,.241,1.36),(1.314,.219,1.52),(1.333,.144,1.641),(1.317,.001,1.76)],
    [(1.413,.239,1.248),(1.464,.215,1.351),(1.508,.157,1.441),(1.564,.021,1.53)],
    [(1.460,.216,1.128),(1.562,.204,1.15),(1.63,.153,1.18),(1.70,.037,1.20)],
    [(1.445,.222,1.017),(1.513,.199,.988),(1.575,.15,.93),(1.626,.033,.877)],
]
PADS_L = [
    [(-1.48,1.33,.59),(-1.49,1.49,.60),(-1.53,1.61,.66),(-1.61,1.68,.74)],
    [(-1.58,1.33,.61),(-1.67,1.41,.64),(-1.75,1.47,.69),(-1.83,1.48,.72)],
    [(-1.61,1.21,.64),(-1.72,1.24,.67),(-1.81,1.25,.71),(-1.85,1.19,.72)],
    [(-1.59,1.12,.66),(-1.66,1.06,.68),(-1.71,.99,.71),(-1.76,.94,.71)],
    [(-1.46,1.10,.66),(-1.47,1.02,.74),(-1.49,.97,.817),(-1.52,.94,.86)],
]
PADS_R = [
    [(1.430,1.33,.37),(1.49,1.53,.36),(1.63,1.62,.38),(1.745,1.60,.41),(1.8,1.53,.43)],
    [(1.521,1.34,.31),(1.65,1.44,.27),(1.79,1.41,.27),(1.86,1.34,.30),(1.85,1.28,.31)],
    [(1.522,1.25,.32),(1.68,1.28,.23),(1.75,1.18,.23),(1.75,1.11,.25),(1.73,1.06,.25)],
    [(1.496,1.18,.31),(1.66,1.11,.25),(1.65,1.,.27),(1.61,.95,.29),(1.57,.92,.30)],
    [(1.363,1.139,.45),(1.377,1.14,.525),(1.433,1.166,.578),(1.491,1.186,.612)],
]
HOOKS = [
    [(1.46,2.,.19),(1.39,2.02,.23),(1.28,2.068,.27),(1.23,2.15,.301)],
    [(1.47,2.12,.23),(1.40,2.24,.23),(1.35,2.3,.24),(1.26,2.31,.30)],
    [(1.54,2.15,.22),(1.51,2.28,.23),(1.46,2.39,.22),(1.35,2.45,.24)],
    [(1.62,2.15,.21),(1.64,2.26,.21),(1.63,2.37,.20),(1.54,2.47,.21)],
    [(1.66,2.12,.23),(1.72,2.21,.25),(1.76,2.27,.24),(1.70,2.36,.26)],
]


def digits(i):
    if i == 2: return [np.array(d) for d in PADS_L]
    if i == 3: return [np.array(d) for d in PADS_R]
    d = np.array(FORE_DIGITS if i < 2 else HOOKS)
    if i % 2 == 0:
        d[:,:,0] *= -1
    elif i == 1:
        d[:,:,0] += np.array([.066,.093,.099,.098,.075,.05,.058])[:,None]
        d[5:,:,2] -= .015
    else:
        d[:,:,0] += .017
        d[:,:,1] += .009
        d[:,:,2] -= np.array([.172,.18,.2,.222,.236])[:,None]
    return d


class Rig:
    def __init__(self):
        self.bones = {}
        self.tets = []
        self.soft = []
        self.limbs = []
        self.add('Root',None,(0,0,0))
        for i,(z,y) in enumerate(SPINE):
            self.add(f'Spine{i}', 'Root' if i == 4 else f'Spine{i+1 if i < 4 else i-1}', (0,y,z))
        self.add('Neck','Spine5',(.0,1.125,.32))
        self.add('Skull','Neck',(.008,1.463,.596))
        self.add('Jaw','Skull',(.034,1.097,.826))
        self.add('Tongue','Jaw',(.065,.961,.887))
        self.add('TongueTip','Tongue',(.071,.973,1.066))
        self.add('LipSuperior','Skull',(.064,1.318,1.373))
        self.add('LipInferior','Jaw',(.085,.737,1.342))
        self.add('Chin','Jaw',(.084,.646,1.274))
        for idx,(x,y,z,_) in enumerate(EYES):
            for name in ['Eye','LidUpper','LidLower']:
                self.add(name+str(idx),'Skull',(x,y,z))
            side=idx*2-1
            self.add(f'Brow{idx}','Skull',(x,y+.088,z-.01))
            self.add(f'Ear{idx}','Skull',(side*.601,1.206,.782))
            self.add(f'Bud{idx}','Neck',(side*.739,1.579,.227))
            self.add(f'Vestige{idx}',f'Bud{idx}',(side*.73,1.497,.306))
            self.add(f'Gland{idx}','Spine5',(side*.668,1.049,.432))
        for a,chain in enumerate(ARMS):
            prefix = f'A{a}_'
            parent = 'Spine4' if a < 2 else 'Neck'
            for j,pos in enumerate(chain[:-1]):
                parent=self.add(prefix+str(j),parent,pos)
            self.add(prefix+'Roll',parent,np.array(chain[-2])*.39+np.array(chain[-1])*.61)
            self.add(prefix+'Palm',parent,chain[-1])
            fingers = digits(a)
            for d,points in enumerate(fingers):
                parent=prefix+'Palm'
                for k,pos in enumerate(points):
                    parent=self.add(f'{prefix}D{d}_{k}',parent,pos)
            self.limbs.append(dict(joints=len(chain)-1,digits=[len(t) for t in fingers]))
        self.make_cage()

    def add(self, name, parent, p):
        self.bones[name]=(parent,np.asarray(p,dtype=float))
        return name

    def particle(self, pos, parent, role):
        self.add('Tissue'+str(len(self.soft)),parent,pos)
        self.soft.append(role)

    def tet(self, a,b,c,d):
        self.tets.append([a,b,c,d])

    def make_cage(self):
        for i,((z,_),(h,b,lo,mid,hi,top)) in enumerate(zip(SPINE,SECTIONS)):
            ring = [(0,.072),(b,.092),(lo,.225*h+.034),(mid,h*.454),(hi,h*.685),(top,h*.875),(0,h)]
            ring += [(-x,y) for x,y in ring[1:-1][::-1]]
            ring += [(0,h*.433)]
            for k,(x,y) in enumerate(ring):
                role = 'core' if k==12 else ('sole' if k in (0,1,11) else ('fold' if k in (2,3,9,10) else 'back'))
                self.particle((x,y,z),'Spine'+str(i),role)
        # Extrude each fan triangle as three equal-orientation tetrahedra.
        for r in range(len(SPINE)-1):
            o = r * 13
            for i in range(12):
                a,b,c=sorted([o+i, o+(i+1)%12, o+12])
                self.tet(a,b,c,c+13)
                self.tet(a,b,b+13,c+13)
                self.tet(a,a+13,b+13,c+13)
        # An icosahedral volume around each zygomatic fat pad.
        phi=(1+5**.5)*.5
        pts=np.array([np.roll([0,a,b],d) for a in [-1,1] for b in [-phi,phi] for d in range(3)])
        pts=pts / np.linalg.norm(pts[0])
        for i,center in enumerate(CHEEKS):
            o = len(self.soft)
            self.particle(center,'Skull','zygoma')
            for p in pts:
                self.particle(center + p*[.169,.197,.173], 'Skull', 'cheek')
            for a,b,c in ConvexHull(pts).simplices:
                self.tet(o,int(o+a+1),int(o+b+1),int(o+c+1))
        # Orient every tetrahedron positively for the signed-volume constraint.
        pts = np.array([self.bones['Tissue'+str(i)][1] for i in range(len(self.soft))])
        for t in self.tets:
            a,b,c,d = pts[t]
            six_v = np.dot(b-a,np.cross(c-a,d-a))
            assert abs(six_v) > .0001
            if six_v < 0:
                t[2],t[3]=t[3],t[2]
