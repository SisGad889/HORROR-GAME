"""Original workshop forms in Godot coordinates. Dimensions in metres, Y up, face +Z."""
from contextlib import contextmanager
from functools import lru_cache
from math import ceil, cos, pi, sin, sqrt
from pathlib import Path
from struct import pack
import numpy as np
from scipy.interpolate import CubicSpline, PchipInterpolator
from scipy.spatial.transform import Rotation

ROOT = Path(__file__).resolve().parents[2]
WORK = ROOT / ".work/furnish"
WORK.mkdir(parents=True, exist_ok=True)
X, Y, Z = np.eye(3)
SIZE = {
    "lockers": (1.14, 1.94, .53), "bench": (1.54, .45, .40),
    "desk": (1.48, .81, .72), "chair": (.48, .86, .53),
    "shelf": (1.42, 2.01, .48), "cart": (.94, .91, .51),
    "gurney": (.78, 1.07, 2.08), "sink": (.74, 1.12, .55),
    "console": (1.68, 1.42, .74), "motor": (2.45, 1.32, 1.17),
    "tank": (1.45, 2.41, 1.45), "radio": (.41, .25, .25),
    "files": (.53, .124, .39), "crates": (.90, .74, .59),
    "screen": (1.66, 1.825, .48), "iv": (.495, 1.982, .495),
    "forms": (.673, .024, .481), "rack": (1.42, 2.01, .48),
}

# Sample sets used by the approved 48-ray bakes. Libigl shares its C random
# stream between successive models. Resetting it per part also lets a single
# prop be rebuilt in isolation with exactly the same corner occlusion.
AO_SET = {
    "lockers":0, "bench":1, "desk":2, "chair":3, "shelf":4, "cart":0,
    "gurney":6, "sink":7, "console":0, "motor":9, "tank":10, "radio":11,
    "files":1, "crates":13, "screen":0, "iv":0, "forms":0, "rack":1,
}

# The same numbers select the finishes in workshop.gdshader.
PAINT, METAL, BRASS, RUBBER, WOOD, VINYL, CLOTH, PAPER, GLAZE, PLATE, DIAL, RESIN, TAPE = range(13)
GLASS = 13  # Isolated transparent overlay for the infusion bottle.
GREEN = (PAINT, '52736b')
GREEN_DARK = (PAINT, '3d5850')
MINT = (PAINT, '849988')
CHALK = (PAINT, 'a39d89')
CREAM = (PAINT, 'b7b9a7')
BLUE = (PAINT, '516469')
OCHRE = (PAINT, 'b78134')
WINE = (PAINT, '86372a')
INK = (PAINT, '414541')
STEEL = (METAL, '8e8d81')
DULL = (METAL, '686964')
CHROME = (METAL, 'b2b4a9')
IRON = (METAL, '414443')
BLACK = (METAL, '282a28')
GOLD = (BRASS, 'b88a49')
BRONZE = (BRASS, '846035')
COPPER = (BRASS, '995839')
TYRE = (RUBBER, '363332')
CORD = (RUBBER, '22211f')
HOLE = (RUBBER, '151514')
ASH = (WOOD, '936538')
OAK = (WOOD, '724125')
PINE = (WOOD, 'a77a4b')
HIDE = (VINYL, '6c362b')
BOTTLE = (VINYL, '39544d')
CANVAS = (CLOTH, '8d886f')
LINEN = (CLOTH, 'bdb9a4')
DOC = (PAPER, 'c5b99d')
CARD = (PAPER, 'a38455')
PORCELAIN = (GLAZE, 'bdc1b5')
CHAR = (RESIN, '2e302b')
STOP = (RESIN, 'a53921')
AMBER = (RESIN, 'c58c35')
JADE = (RESIN, '55895d')


def shade(material, amount):
    kind, colour = material
    rgb = np.clip(np.round(np.array(list(bytes.fromhex(colour))) * amount), 0, 255)
    return kind, bytes(rgb.astype(np.uint8)).hex()


def unit(v):
    a = np.asarray(v, dtype=float)
    return a / np.maximum(1e-12, np.linalg.norm(a, axis=-1, keepdims=True))


def rx(degrees):
    return Rotation.from_euler('x', degrees, degrees=True).as_matrix()


def ry(degrees):
    return Rotation.from_euler('y', degrees, degrees=True).as_matrix()


def rz(degrees):
    return Rotation.from_euler('z', degrees, degrees=True).as_matrix()


def frame(n, up=Y):
    n = unit(n)
    if abs(n @ up) > .98:
        up = -Z
    a = unit(np.cross(up, n))
    return np.stack((a, np.cross(n, a), n), axis=1)


def arc(angle, radius):
    return np.array([radius * cos(angle), radius * sin(angle)])


def ease(a, b, x):
    t = np.clip((x-a)/(b-a), 0., 1.)
    return t*t*(3.-2.*t)


def strip_index(rows, columns):
    return grid_index(np.arange(rows * columns).reshape(rows, columns))


def grid_index(grid):
    a,b,c,d=grid[:-1,:-1],grid[:-1,1:],grid[1:,:-1],grid[1:,1:]
    return np.stack((a,c,b,b,c,d),axis=-1).reshape(-1,3)


@lru_cache(maxsize=2048)
def rings(segments,radius):
    """Use the same symmetric polygon for a turned shell, its seams and end caps."""
    cuts=[]
    for error in (.0037,.0117):
        half_angle=np.arccos(1.-min(.98,error/radius))
        target=min(segments,max(5,int(ceil(pi/half_angle))))
        if target%2!=segments%2:
            target+=1
        cuts.append(np.rint(np.linspace(0,segments,target+1)).astype(int))
    return cuts


def sparse(size,step):
    if size<10:return np.arange(size)
    return np.r_[np.arange(0,size-1,step),size-1]


@lru_cache(maxsize=256)
def sparse_grids(rows,cols):
    grid=np.arange(rows*cols).reshape(rows,cols)
    return [grid_index(grid[sparse(rows,s)][:,sparse(cols,s)]) for s in (2,3)]


def tube_sections(points,length,error):
    """Reduce only nearly straight sections. A sharp hose bend survives any stride."""
    keep={0,len(points)-1}
    stack=[(0,len(points)-1)]
    while stack:
        a,b=stack.pop()
        if a+1==b:continue
        t=((length[a+1:b]-length[a])/(length[b]-length[a]))[:,None,None]
        delta=points[a+1:b]-(points[a]+t*(points[b]-points[a]))
        distance=np.sum(delta*delta,axis=-1).max(axis=1)
        i=np.argmax(distance)
        if distance[i]>error**2:
            mid=a+1+i
            keep.add(mid)
            stack.extend(((a,mid),(mid,b)))
    return sorted(keep)


def spline(points, samples=24):
    p = np.asarray(points, dtype=float)
    t = np.r_[0., np.linalg.norm(np.diff(p, axis=0), axis=1).cumsum()]
    return CubicSpline(t, p, bc_type='natural')(np.linspace(0., t[-1], samples))


def fillet(points, radius, steps=4):
    """Round each centreline corner without overshooting its straight limbs."""
    p = np.array(points, float)
    result = [p[0]]
    for a, b, c in zip(p, p[1:], p[2:]):
        ab, cb = a-b, c-b
        r = min(radius, np.linalg.norm(ab)*.48, np.linalg.norm(cb)*.48)
        a0, c0 = b + unit(ab)*r, b + unit(cb)*r
        for t in np.linspace(0., 1., steps+1):
            result.append((1.-t)**2*a0 + 2.*(1.-t)*t*b + t*t*c0)
    return np.array([*result, p[-1]])


class Fixture:
    """One indexed batch. Exact metre UVs share two wear maps and one print sheet."""
    def __init__(self, kind, regions):
        self.kind = kind
        self.regions = regions
        self.parts = []
        self.rotation = np.eye(3)
        self.offset = np.zeros(3)
        self.rng = np.random.default_rng(2160 + list(SIZE).index(kind))
        self.lod = 0

    @contextmanager
    def at(self, centre, rot=None):
        pos, basis = self.offset, self.rotation
        self.offset = pos + basis @ centre
        if rot is not None:
            self.rotation = basis @ rot
        try:
            yield
        finally:
            self.offset, self.rotation = pos, basis

    @contextmanager
    def detail(self, tier=1):
        previous = self.lod
        self.lod = max(previous, tier)
        try:
            yield
        finally:
            self.lod = previous

    def add(self, p, faces, normal, uv, mat, wear=.0, edge=None, seed=None,
            lods=None, levels=(0,1,2),tint=None,damp=None):
        p = np.asarray(p, float).reshape(-1, 3)
        n = len(p)
        normal = np.broadcast_to(np.array(normal).reshape(-1, 3), (n, 3))
        mode, tone = mat
        colour = np.array(list(bytes.fromhex(tone)), float) / 255.
        if seed is None:
            seed = self.rng.uniform(0., 6., 2)
        tex = np.asarray(uv, float).reshape(-1, 2)
        if mode not in (PLATE, DIAL):
            tex = tex + seed
        data = np.empty((n, 18), float)
        data[:, 0:3] = p @ self.rotation.T + self.offset
        data[:, 3:6] = normal @ self.rotation.T
        data[:, 6:8] = tex
        data[:, 8] = mode
        data[:, 9] = np.asarray(wear).reshape(-1)
        data[:, 10:13] = colour
        if tint is not None:
            data[:,10:13]*=np.asarray(tint).reshape(-1,3)
        data[:, 13:17] = (0., 0., 1., 1.) if edge is None else np.asarray(edge).reshape(-1, 4)
        data[:,17]=1. if damp is None else np.asarray(damp).reshape(-1)
        index=[faces,*(lods if lods is not None else (faces,faces))]
        passes=[(level,np.asarray(index[level],dtype=np.int64).reshape(-1,3))
                for level in levels if level+self.lod<3]
        if passes:self.parts.append((data,passes))

    def patch(self, points, mat, flip=False, normals=None, uv=None, wear=.0, edge=None,
              seed=None,lods=None,levels=(0,1,2),tint=None,damp=None):
        p = np.asarray(points, float)
        rows, cols = p.shape[:2]
        if normals is None:
            dv, du = np.gradient(p, axis=(0, 1))
            normals = unit(np.cross(du, dv)) * (-1 if flip else 1)
        if uv is None:
            s = np.linalg.norm(np.diff(p, axis=1), axis=2).mean(axis=0).cumsum()
            t = np.linalg.norm(np.diff(p, axis=0), axis=2).mean(axis=1).cumsum()
            uv = np.stack(np.meshgrid(np.r_[0., s], np.r_[0., t]), -1)
        if lods is None:lods=sparse_grids(rows,cols)
        self.add(p,strip_index(rows,cols),normals,uv,mat,wear,edge,seed,lods,levels,tint,damp)

    @staticmethod
    def _knots(radius, bevel):
        flat = radius-bevel
        k = max(2, 1+int(ceil(2.*flat/.305)))
        line = np.linspace(-flat, flat, k)
        return line if bevel == 0 else np.r_[-radius, line, radius]

    def box(self, c, size, mat=GREEN, b=.0, rot=None, grain=None, wear=.0):
        """Rounded edges, broad flat faces and grain aligned to the stock."""
        r = np.array(size, float)*.5
        assert min(r) > 0.
        b = min(b, min(r)*.89)
        spans = [self._knots(s, b) for s in r]
        seed = self.rng.uniform(0., 6., 2)
        with self.at(c, rot):
            for d in range(3):
                a, h = (d+1)%3, (d+2)%3
                if a == 1 or (d == 1 and h == 0):
                    a, h = h, a
                if mat[0] == WOOD and (h == grain or (grain is None and r[h] > r[a])):
                    a, h = h, a
                s, t = np.meshgrid(spans[a], spans[h])
                uv = np.stack((s, t), -1)
                edge = np.stack((s, t, s*0.+r[a], t*0.+r[h]), -1)
                for side in (-1, 1):
                    p = np.zeros(s.shape + (3,))
                    p[..., a], p[..., h], p[..., d] = s, t, side*r[d]
                    if b:
                        inner = np.clip(p, b-r, r-b)
                        norm = unit(p-inner)
                        p = inner + b*norm
                        rim = np.clip(1.-np.abs(norm[..., d]), 0., 1.)*1.932
                    else:
                        norm = np.eye(3)[d]*side
                        rim = 0.
                    # Preserve the exact outer dimensions and planar shading when the
                    # bevel is sub-pixel. Corner normals alone would round the whole face.
                    offset=seed+np.array([side*.197+d*.51, d*.31])
                    proxy=1 if 0.<b<=.0043 else (2 if 0.<b<=.0121 else 3)
                    self.patch(p,mat,normals=norm,uv=uv,wear=np.maximum(wear,rim),edge=edge,
                               seed=offset,levels=range(proxy))
                    if proxy+self.lod<3:
                        u,v=np.meshgrid(self._knots(r[a],.0),self._knots(r[h],.0))
                        flat=np.zeros(u.shape+(3,))
                        flat[...,a],flat[...,h],flat[...,d]=u,v,side*r[d]
                        coords=np.stack((u,v),-1)
                        outer=np.stack((u,v,u*.0+r[a],v*.0+r[h]),-1)
                        self.patch(flat,mat,normals=np.eye(3)[d]*side,uv=coords,wear=wear,
                                   edge=outer,seed=offset,levels=range(proxy,3))

    def bar(self, start, end, size, mat=GREEN, b=.002, up=Y):
        a, c = np.array(start, float), np.array(end, float)
        v = c-a
        self.box((a+c)*.5, (*size, np.linalg.norm(v)), mat, b, frame(v, up), grain=2)

    def disc(self, c, axis, r, mat, n=24, region=None, tangent=None, wear=.0, cuts=None):
        axis = unit(axis)
        basis = frame(axis)
        right = basis[:, 0] if tangent is None else unit(tangent)
        up = np.cross(axis, right)
        a = np.arange(n)*2*pi/n
        uv = np.vstack([np.zeros((1, 2)), np.stack((np.cos(a), np.sin(a)), -1)])
        p = uv @ np.stack((right, up))*r+c
        edge = np.stack((np.linalg.norm(uv, axis=1)*r, uv[:, 1]*0., uv[:, 1]*0.+r, uv[:, 1]*0.+r), -1)
        if region is not None:
            x, y, w, h = self.regions[region]
            st = np.array([x, y]) + (.5 + uv*np.array([.5, -.5])) * [w, h]
        else:
            st = uv*r
        i = np.arange(1, n+1)
        if cuts is None:cuts=rings(n,r)
        lods=[np.stack((j[:-1]*0,j[:-1]+1,j[1:]%n+1),-1) for j in cuts]
        self.add(p, np.stack((i*0, i, i%n+1), -1), axis, st, mat, wear, edge,lods=lods)

    def turn(self, c, axis, profile, mat=STEEL, n=24, caps=True, smooth=False, wear=.0,
             tangent=None):
        """Lathe a list of axial distance, radius pairs. Order from low to high."""
        axis = unit(axis)
        tangent = frame(axis)[:, 0] if tangent is None else unit(tangent)
        other = np.cross(axis, tangent)
        a = np.linspace(0., 2*pi, n+1)
        radial = np.outer(np.cos(a), tangent)+np.outer(np.sin(a), other)
        q = np.asarray(profile, float)
        v = q[:, 0]
        r = q[:, 1]
        assert min(r) > 0. and np.linalg.norm(np.diff(q, axis=0), axis=1).min() > 1e-8
        pts = np.asarray(c)[None,None,:]+np.outer(v,axis)[:,None,:]+r[:,None,None]*radial
        s = r.max()*a
        t = np.r_[0., np.linalg.norm(np.diff(q, axis=0), axis=1).cumsum()]
        uv = np.stack(np.meshgrid(s,t), -1)
        edge = np.stack((uv[...,0]*0., uv[...,1]-t[-1]*.5, uv[...,0]*0.+1., uv[...,1]*0.+t[-1]*.5), -1)
        d = unit(np.diff(q, axis=0))
        pairs = np.stack((np.arange(len(q)-1),np.arange(1,len(q))), -1).flatten()
        slope = np.repeat(d, 2, axis=0)
        bends = (d[:-1]*d[1:]).sum(1)
        for i in np.flatnonzero(bends > (-.76 if smooth else .63)):
            slope[2*i+1:2*i+3] = unit(d[i]+d[i+1])
        normals = slope[:,None,0:1]*radial-slope[:,None,1:2]*axis
        ring_wear = np.broadcast_to(wear, (len(q),))
        w = np.repeat(ring_wear[pairs], n+1)
        cuts=rings(n,float(r.max()))
        grids=np.arange(len(pairs)*(n+1)).reshape(-1,2,n+1)
        def lathe_indices(grid):
            return np.stack((grid[:,0,:-1],grid[:,1,:-1],grid[:,0,1:],
                             grid[:,0,1:],grid[:,1,:-1],grid[:,1,1:]),-1).reshape(-1,3)
        tri=lathe_indices(grids)
        lods=[lathe_indices(grids[:,:,columns]) for columns in cuts]
        self.add(pts[pairs], tri, normals, uv[pairs], mat, w, edge[pairs],lods=lods)
        if caps:
            self.disc(np.asarray(c)+axis*v[0], -axis, r[0], mat, n, tangent=tangent,cuts=cuts)
            self.disc(np.asarray(c)+axis*v[-1], axis, r[-1], mat, n, tangent=tangent,cuts=cuts)

    def cyl(self, c, axis, radius, width, mat=STEEL, n=16, b=.0, caps=True, wear=.0):
        h = width*.5
        b = min(b, .88*min(radius,h))
        if b:
            profile = [(-h,radius-b),(-h+b,radius),(h-b,radius),(h,radius-b)]
            wear = [max(.5,wear),wear,wear,max(.5,wear)]
        else:
            profile = [(-h,radius),(h,radius)]
        self.turn(c, axis, profile, mat, n, caps=caps, wear=wear)

    def rod(self, a, b, r, mat=STEEL, n=12, bevel=.0, caps=True):
        a, b = np.array(a), np.array(b)
        self.cyl((a+b)*.5, b-a, r, np.linalg.norm(b-a), mat, n, bevel, caps)

    def tube(self, path, r, mat=CORD, n=10, caps=True, hint=Z, wear=.0):
        p = np.array(path,float)
        if len(p)==2 and np.isscalar(r):
            self.rod(*p,r,mat,n,caps=caps)
            return
        along = unit(np.diff(p,axis=0))
        assert np.all(np.linalg.norm(along,axis=1)>.9)
        tangent = np.vstack((along[0],unit(along[1:]+along[:-1]),along[-1]))
        start = np.array(hint,float)
        if abs(start@tangent[0])>.95:
            start = frame(tangent[0])[:,0]
        basis = []
        for axis in tangent:
            start = unit(start-axis*(start@axis))
            basis.append(start)
        basis = np.array(basis)
        side = np.cross(tangent,basis)
        a = np.linspace(0.,2*pi,n+1)
        norm = basis[:,None,:]*np.cos(a)[None,:,None]+side[:,None,:]*np.sin(a)[None,:,None]
        radii = np.broadcast_to(r, (len(p),))
        positions = p[:,None,:]+radii[:,None,None]*norm
        t = np.r_[0.,np.linalg.norm(np.diff(p,axis=0),axis=1).cumsum()]
        uv = np.stack(np.meshgrid(a*radii.max(),t), -1)
        cuts=rings(n,float(radii.max()))
        grid=np.arange(len(t)*(n+1)).reshape(-1,n+1)
        lods=[grid_index(grid[tube_sections(positions,t,error)][:,cut])
              for cut,error in zip(cuts,(.0038,.0118))]
        self.patch(positions,mat,normals=norm,uv=uv,wear=wear,lods=lods)
        if caps:
            self.disc(p[0],-tangent[0],radii[0],mat,n,tangent=basis[0],cuts=cuts)
            self.disc(p[-1],tangent[-1],radii[-1],mat,n,tangent=basis[-1],cuts=cuts)

    def ring(self,c,axis,r,wire,mat=STEEL,n=24,m=8):
        basis = frame(axis)
        a = np.linspace(0.,2*pi,n+1)
        b = np.linspace(0.,2*pi,m+1)
        radial = np.outer(np.cos(a),basis[:,0])+np.outer(np.sin(a),basis[:,1])
        norm = np.cos(b)[:,None,None]*radial+np.sin(b)[:,None,None]*basis[:,2]
        grid=np.arange((m+1)*(n+1)).reshape(m+1,n+1)
        lods=[grid_index(grid[rows][:,cols]) for rows,cols in zip(rings(m,wire),rings(n,r+wire))]
        self.patch(np.asarray(c)+radial*r+norm*wire,mat,normals=norm,lods=lods)

    def sphere(self,c,r,mat=STEEL,n=16,bands=8):
        a = np.linspace(-pi/2+.037,pi/2-.037,bands+1)
        self.turn(c,Y,np.stack((r*np.sin(a),r*np.cos(a)),1),mat,n,smooth=True)

    def print(self, c, size, name, rot=None, kind=PLATE):
        x,y,w,h = self.regions[name]
        dx,dy = np.asarray(size)*.5
        p = np.array([[-dx,-dy,0.],[dx,-dy,0.],[-dx,dy,0.],[dx,dy,0.]])
        uv = [(x,y+h),(x+w,y+h),(x,y),(x+w,y)]
        with self.at(c, rot):
            self.add(p,[(0,1,2),(1,3,2)],Z,uv,(kind,'ffffff'))

    def bolt(self, c, axis, size=.0075, mat=STEEL, thick=.004, slot=True, washer=True):
        with self.detail(1):
            with self.at(c,frame(axis)):
                if washer:
                    self.cyl((0.,0.,thick*.16),Z,size*1.38,thick*.34,DULL,12)
                depth = thick*(.777 if washer else .496)
                self.cyl((0.,0.,depth),Z,size,thick,mat,6 if not slot else 10)
                if slot:
                    with self.detail(2):
                        self.box((0.,0.,depth+thick*.5+.00014),
                                 (size*1.26,size*.205,.00038),HOLE,rot=rz(self.rng.uniform(-85.,85.)))

    def save(self, samples=48):
        """Check topology, orient all triangles for Godot and bake per-vertex AO."""
        from ctypes import CDLL
        import igl.embree
        pieces, faces = [], [[],[],[]]
        count = 0
        for data,passes in self.parts:
            pieces.append(data)
            for level,triangles in passes:
                faces[level].append(triangles+count)
            count += len(data)
        block = np.concatenate(pieces)
        surfaces=[np.concatenate(level) for level in faces]
        counts=[len(level) for level in surfaces]
        assert counts[0]>=counts[1]>=counts[2]>0,counts
        tri = np.concatenate(surfaces)
        p = block[:,:3]
        n = block[:,3:6]
        assert np.isfinite(block).all()
        near=p[surfaces[0].ravel()]
        lo, hi = near.min(axis=0), near.max(axis=0)
        # A square proxy corner on a tilted plate can project very slightly past
        # the chamfer it replaces. Keep the placement bounds of the original.
        np.clip(p,lo,hi,out=p)
        scale = np.array(SIZE[self.kind])/(hi-lo)
        assert np.all(abs(scale-1.)<.113), (self.kind,hi-lo,scale)
        p[:] = (p-(hi+lo)*.5)*scale
        p[:,1] += SIZE[self.kind][1]*.5
        n[:] = unit(n/scale)
        cross = np.cross(p[tri[:,1]]-p[tri[:,0]],p[tri[:,2]]-p[tri[:,0]])
        area = np.linalg.norm(cross,axis=1)
        good = area>1e-11
        if not good.all():
            raise ValueError(f"{self.kind}: {sum(~good)} collapsed faces")
        dot = (cross*n[tri].mean(axis=1)).sum(axis=1)
        tri[dot>0]=tri[dot>0,::-1]
        # Weld only identical vertices. Sharp edges, printed panels and UV seams remain split.
        block, inv = np.unique(block.astype('f'),axis=0,return_inverse=True)
        tri = inv.ravel()[tri]
        indices = tri
        # Alternate one-quad faces must not occlude the chamfers they replace.
        near = indices[:counts[0]]
        p = block[:,:3].astype(float)
        n = block[:,3:6].astype(float)
        uv = block[:,6:8].astype(float)
        assert np.all(abs(np.linalg.norm(n,axis=1)-1.)<.0005)
        glass=block[:,8]==GLASS
        if samples:
            solid=near[~glass[near[:,0]]]
            CDLL(None).srand(1)
            for _ in range(AO_SET[self.kind]):
                igl.random_dir_stratified(samples)
            occ = igl.embree.ambient_occlusion(p,solid[:,::-1].copy(),p+.00079*n,n,samples)
            ao = np.clip(1.-.737*occ,.21,1.)
        else:
            ao = np.ones(len(p))
        # Mikk-style tangent sign. Godot normal maps use positive Y upwards.
        original=np.bincount(near.ravel(),minlength=len(p))>0
        tri=np.vstack((near,indices[~original[indices[:,0]]]))
        du = uv[tri[:,1]]-uv[tri[:,0]]
        dv = uv[tri[:,2]]-uv[tri[:,0]]
        dp = p[tri[:,1]]-p[tri[:,0]]
        dq = p[tri[:,2]]-p[tri[:,0]]
        sign = np.where(du[:,0]*dv[:,1]-dv[:,0]*du[:,1]>0.,1.,-1.)
        tangent = unit((dp*dv[:,1:2]-dq*du[:,1:2])*sign[:,None])
        t = np.zeros_like(p)
        flip = np.zeros(len(p))
        for j in range(3):
            np.add.at(t,tri[:,j],tangent)
            np.add.at(flip,tri[:,j],sign)
        t = unit(t-n*(t*n).sum(axis=1)[:,None])
        bad = np.isnan(t).any(1)|(np.linalg.norm(t,axis=1)<.9)
        for i in np.flatnonzero(bad):
            t[i] = frame(n[i])[:,0]
        tangent = np.column_stack((t,np.where(flip>0.,1.,-1.)))
        color = np.column_stack((block[:,10:13],ao*block[:,17]))
        for transparent in (False,True):
            mask=glass==transparent
            if not np.any(mask):continue
            suffix='_glass' if transparent else ''
            groups=np.split(indices,np.cumsum(counts)[:-1])
            mapped=np.cumsum(mask)-1
            groups=[mapped[g[mask[g[:,0]]]] for g in groups]
            with (WORK/(self.kind+suffix+'.batch')).open('wb') as out:
                out.write(pack('<IIII',int(mask.sum()),*[len(g) for g in groups]))
                for attr in [p,n,tangent,uv,block[:,8:10],color]:
                    out.write(attr[mask].astype('<f4').tobytes())
                out.write(block[mask,13:17].astype('<f2').tobytes())
                out.write(np.vstack(groups).astype('<i4').tobytes())
        print(f"{self.kind:10s} {len(p):6d} vertices, {counts[0]:6d}/{counts[1]:6d}/{counts[2]:6d} faces, scale {np.round(scale,4)}",flush=True)
