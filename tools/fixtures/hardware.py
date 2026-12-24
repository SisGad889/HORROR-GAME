"""Small manufactured fittings shared by medical and plant-room equipment."""
from forms import *


def grip(m, c, width=.14, lift=.036, r=.007, mat=STEEL, upright=False, rot=None):
    """Folded U pull with ferrules peened over both ends. Local +Z points out."""
    with m.at(c, rot):
        with m.at((0.,0.,0.), rz(90) if upright else None):
            h = width*.5
            m.tube(fillet([(-h,0.,0.),(-h,0.,lift),(h,0.,lift),(h,0.,0.)],lift*.56,4),r,mat,10,False)
            with m.detail(1):
                for x in (-h,h):
                    m.cyl((x,0.,.004),Z,r*1.83,.009,DULL,12,b=.0016)


def plate(m, c, size, key, rot=None, rim=STEEL, screws=True):
    w,h = size
    with m.at(c, rot):
        m.box((0.,0.,.0018),(w,h,.0038),rim,.00115)
        m.print((0.,0.,.0041),(w-.004,h-.004),key)
        if screws:
            with m.detail(2):
                for x in (-w*.439,w*.439):
                    m.bolt((x,.0,.0044),Z,.0029,DULL,.00155,washer=False)


def feet(m, x, z, y=.0, radius=.023, height=.032):
    m.cyl((x,y+.5*height,z),Y,radius,height,TYRE,12,b=.003)
    m.cyl((x,y+height+.008,z),Y,radius*.57,.024,IRON,10)


def keyhole(m, c, diameter=.026):
    with m.at(c):
        m.cyl((0.,0.,.003),Z,diameter*.5,.006,DULL,16,b=.0012)
        m.cyl((0.,0.,.007),Z,diameter*.381,.004,GOLD,14)
        with m.detail(1):
            m.box((0.,0.,.00938),(.0024,.014,.00094),HOLE)
            m.cyl((0.,.003,.0098),Z,.00235,.00068,HOLE,10)


def louvres(m, c, width, count, step=.027, mat=GREEN_DARK, rot=None):
    """Stamped hood over a recessed black vent. The bottom lip turns inward."""
    with m.at(c,rot):
        for i in range(count):
            y=(i-.5*(count-1))*step
            h = step*.6
            with m.at((0.,y,.0)):
                m.box((.0,-h*.191,.00084),(width,h*.753,.0022),HOLE)
                x = np.array([-.514,-.48,-.41,.41,.48,.514])*width
                rows = [(.548,.00021),(.39,.0049),(.03,.0094),(-.28,.0101),(-.41,.0087)]
                wave = np.array([.03,.82,1.,1.,.82,.03])
                p = np.array([np.stack((x,np.full(len(x),v*h),wave*d+.00036),1) for v,d in rows])
                m.patch(p,shade(mat,1.027),flip=True,wear=.118)
                with m.detail(1):
                    m.patch(p[::-1]*[1.,1.,.93],DULL,flip=True)


def hinge(m, c, h=.091, radius=.0074, axis=Y):
    p = np.asarray(c)
    m.cyl(p,axis,radius,h,DULL,10,b=.0012)
    with m.detail(1):
        m.cyl(p,axis,radius*1.09,h*.46,STEEL,10)
        m.cyl(p+axis*(h*.518),axis,radius*1.18,h*.046,IRON,10)


def latch(m,c,rot=None,s=.085):
    """Over-centre draw latch with a folded loop and a thumb lip."""
    with m.at(c,rot):
        w=s*.49
        for sign in (-1,1):
            m.box((0.,sign*s*.222,.003),(w,s*.352,.006),BRONZE,.0011)
            for x in (-1,1):
                m.bolt((x*w*.316,sign*s*.321,.006),Z,s*.0325,GOLD,.0021,washer=False)
        m.cyl((0.,s*.144,.011),X,.0043,w*.819,GOLD,10)
        m.box((.0,-s*.098,.014),(w*.477,s*.495,.007),GOLD,.0018,rx(-8))
        m.box((.0,-s*.346,.019),(w*.54,.008,.01),GOLD,.0017)
        loop = [[-w*.352,-s*.096,.0085],[-w*.352,s*.209,.011],
                [w*.352,s*.209,.011],[w*.352,-s*.096,.0085]]
        m.tube(fillet(loop,.006,3),.0025,STEEL,8,False)


def rolled_edge(m,c,size,r,mat,segments=5,rot=None):
    w,h = np.asarray(size)*.5
    with m.at(c,rot):
        points=[]
        radius=min(.028,w*.185,h*.185)
        for sx,sy,offset in [(1,1,0),(-1,1,.5),(-1,-1,1),(1,-1,1.5)]:
            for a in np.linspace(offset*pi,(offset+.5)*pi,segments):
                points.append([sx*(w-radius)+radius*cos(a),sy*(h-radius)+radius*sin(a),.0])
        m.tube([*points,points[0]],r,mat,8,False)


def bedding(m,height,front,span,drop,mat=LINEN):
    """Turned hem with scallops, used for a towel over the open locker shelf."""
    u,v=np.meshgrid(np.linspace(-.5,.5,20),np.linspace(0.,1.,12))
    x=span*u+.011*np.sin(v*4.+u*7.)
    y=height-drop*v+v*v*(.013*np.sin(u*11.)+.011*u)
    z=front+.015*np.cos(u*22.+v*1.9)+.008*np.sin(41.*u-v*4.)+.012*v
    p=np.stack((x,y,z),-1)
    m.patch(p,mat,flip=True)
    m.patch(p-[0.,0.,.002],shade(mat,.748))
    m.tube(p[-1],.0025,shade(mat,.77),6,False)


def gauge(m,c,diameter,key,reading=.42,rot=None):
    """Sealed dial with rubber gasket, machined bezel and a raised pointer."""
    r=diameter*.5
    with m.at(c,rot):
        m.cyl((.0,.0,r*.119),Z,r,r*.236,TYRE,32,.003)
        m.turn((.0,.0,.0),Z,[(r*.201,r*.951),(r*.219,r*.974),(r*.292,r*.961),
                                (r*.317,r*.876),(r*.292,r*.803),(r*.239,r*.797)],STEEL,36,caps=False)
        m.cyl((.0,.0,r*.226),Z,r*.815,r*.042,CHAR,32)
        m.disc((.0,.0,r*.253),Z,r*.801,(DIAL,'ffffff'),36,key)
        with m.at((.0,.0,.0), rz(-138.-264.*reading)):
            m.box((r*.217,.0,r*.274),(r*.904,r*.022,r*.013),BLACK)
            m.box((-r*.131,.0,r*.276),(r*.136,r*.056,r*.018),IRON)
            m.box((r*.573,.0,r*.275),(r*.183,r*.024,r*.017),WINE)
        m.cyl((0.,0.,r*.281),Z,.079*r,.037*r,BLACK,14)
        m.cyl((0.,0.,r*.302),Z,.036*r,.012*r,GOLD,10)
        with m.detail(1):
            for i in range(4):
                x,y=arc(pi*.25+i*.5*pi,r*.902)
                m.bolt((x,y,r*.314),Z,r*.033,DULL,.00137,washer=False)


def pushbutton(m,c,r=.021,mat=STOP,emergency=False):
    with m.at(c):
        m.cyl((.0,.0,.003),Z,r*1.472,.009,OCHRE if emergency else TYRE,18,.002)
        m.cyl((.0,.0,.009),Z,r*1.162,.011,STEEL,16,.002)
        if emergency:
            m.cyl((.0,.0,.021),Z,r*.682,.024,CHAR,14)
            m.cyl((.0,.0,.049),Z,r*1.061,.035,mat,20,.009)
        else:
            m.turn((0.,0.,.014),Z,[(0.,r),(.0061,r),(.0095,r*.86),(.011,r*.419)],mat,16,smooth=True)


def toggle(m,c,s=.013,angle=-17):
    with m.at(c):
        m.cyl((0.,.0,.003),Z,s*1.263,.007,IRON,14)
        m.cyl((0.,.0,.008),Z,s,.009,STEEL,6)
        with m.at((.0,.0,.013),rx(angle)):
            m.cyl((0.,.0,s*1.28),Z,s*.288,s*2.559,CHROME,10)
            m.cyl((0.,.0,s*2.83),Z,s*.531,s*1.154,CHAR,10,b=.0022)


def dial(m,c,r=.035,angle=-25.,mat=CHAR):
    with m.at(c,rz(angle)):
        m.cyl((.0,.0,r*.109),Z,r*1.146,r*.21,IRON,20)
        m.cyl((.0,.0,r*.608),Z,r,r*.967,mat,18,r*.068)
        m.cyl((.0,.0,r*1.113),Z,r*.712,r*.071,shade(mat,1.256),16)
        m.box((.0,r*.517,r*1.16),(r*.098,r*.614,r*.036),CREAM)
        with m.detail(1):
            for i in range(12):
                x,y=arc(2*pi*i/12.,r)
                m.cyl((x,y,.623*r),Z,.037*r,r*.714,shade(mat,1.366),5)
