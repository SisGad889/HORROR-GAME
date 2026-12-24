"""Workshop storage. Hasp hardware, records, castors, trays and service stock."""
from hardware import *


def wheel(m,c,yaw=0.,r=.056,paint=GREEN):
    """Swivelling fork with an offset axle, axle nuts and twin face plates."""
    with m.at(c,ry(yaw)):
        z=r*.36
        x=-r*.27
        m.cyl((x,r,0.),Z,r,z*1.6,TYRE,18,.006)
        for side in (-1,1):
            m.cyl((x,r,z*side*.85),Z,r*.639,.006,DULL,16,b=.0016)
            m.cyl((x,r,z*side*1.013),Z,r*.339,.006,paint,12)
            m.bar((x,r*.92,z*side*1.26),(.0,r*2.235,z*side*1.26),(r*.732,.006),STEEL,.001,Z)
            m.bolt((x,r,z*side*1.423),Z*side,.0062,IRON,.005,slot=False)
        m.cyl((0.,2.214*r,.0),Y,r*.721,.013,DULL,14,b=.002)
        m.cyl((0.,2.371*r,.0),Y,r*.557,.011,STEEL,14)
        m.box((0.,2.52*r,0.),(.079,.012,.072),paint,.002)


def bottle(m,c,h=.233,r=.036,mat=JADE,label='tonic'):
    with m.at(c):
        profile=[(.0,.854),(.021,.978),(.069,1.),(.705,1.),(.747,.971),(.824,.546),(.857,.419),
                 (.902,.414),(.913,.476),(.945,.461)]
        m.turn((0.,0.,0.),Y,[(a*h,b*r) for a,b in profile],mat,16)
        m.cyl((0.,h*.948,.0),Y,r*.576,h*.093,CHAR,14,.002)
        with m.detail(1):
            if label:
                u,v,w,l = m.regions[label]
                a=np.linspace(-.412*pi,.412*pi,16)
                q=np.array([np.stack((np.sin(a)*(r+.00074),a*0.+y,np.cos(a)*(r+.00074)),1) for y in (h*.25,h*.25+r*1.73)])
                uv=np.stack(np.meshgrid(np.linspace(u,u+w,len(a)),[v+l,v]),-1)
                m.patch(q,(PLATE,'ffffff'),uv=uv)
            m.cyl((0.,h*.083,0.),Y,r*1.007,.003,mat,16)


def oilcan(m,c,mat=OCHRE,rot=None):
    with m.at(c,rot):
        m.box((0.,.107,.0),(.158,.214,.103),mat,.014)
        for h in (.014,.197):
            m.box((0.,h,.0),(.159,.016,.105),shade(mat,.812),.005)
        m.box((.0,.22,.0),(.108,.029,.048),IRON,.007)
        m.tube(fillet([(-.017,.223,.0),(-.017,.264,.0),(.058,.264,.0),(.058,.208,.0)],.017),
               .008,mat,8)
        m.cyl((-.049,.23,.0),Y,.026,.028,CHAR,14,.0021)
        m.print((0.,.1,.052),(.109,.077),'carbon')


def archive_box(m,c,size=(.28,.19,.32),mat=CARD,top=DOC,rot=None,key='archive'):
    w,h,d=size
    with m.at(c,rot):
        m.box((0.,.456*h,0.),(.986*w,.912*h,.984*d),mat,.0028)
        m.box((0.,.928*h,0.),(w,.144*h,d),top,.0027)
        m.box((0.,.553*h,.494*d),(.396*w,.102*h,.004),HOLE,.0017)
        with m.detail(1):
            m.print((0.,.256*h,.495*d),(.408*w,.184*h),key)
            for x in (-.439*w,.439*w):
                m.box((x,.404*h,.494*d),(.025*w,.733*h,.0021),shade(mat,.83))


def steel_case(m,c,size=(.674,.282,.429),mat=GREEN_DARK,rot=None):
    w,h,d=size
    with m.at(c,rot):
        m.box((0.,.375*h,0.),(w,h*.75,d),mat,.016)
        m.box((0.,.752*h,0.),(.985*w,h*.055,.985*d),TYRE,.004)
        m.box((0.,.887*h,0.),(w,.226*h,d),shade(mat,1.08),.017)
        for y in (.075,.713,.826):
            m.box((.0,h*y,.0),(w+.005,.022,d+.005),shade(mat,.921),.006)
        for x in (-.316*w,.316*w):
            latch(m,(x,.756*h,.5*d+.002),s=min(.11,w*.174))
            hinge(m,(x,.758*h,-d*.5-.004),.086,.008,X)
        # Pressed strengthening ribs at the four lower corners.
        for sign in (-1,1):
            for z in (-.451*d,.451*d):
                m.box((sign*w*.5,h*.38,z),(.009,h*.69,.027),shade(mat,1.249),.0031)
            for z in (-.5*d,.5*d):
                m.box((sign*w*.466,h*.373,z),(.026,h*.643,.011),shade(mat,1.19),.0027)
            grip(m,(sign*w*.505,h*.439,.0),min(.18,d*.526),.023,.007,STEEL,False,ry(sign*90.))
            m.box((sign*w*.312,.987*h,.0),(.084,.014,.697*d),mat,.005)
        plate(m,(0.,.428*h,d*.5),(.213,.065),'shelf',rim=BRONZE)


def stencil(m,c,scale,mat):
    """Open stencil bridges form the original Cyrillic inventory mark ЗИП 04."""
    glyphs={
        'З': [[(.0,.86),(.133,1.),(.51,1.)],[(.64,1.),(.829,.858),(.829,.648),(.535,.511)],
              [(.332,.51),(.613,.51),(.867,.36),(.867,.158),(.685,.0)],[(.53,.0),(.173,.0),(.0,.142)]],
        'И': [[(.0,.0),(.0,1.)],[(.084,.055),(.738,.932)],[(.843,1.),(.843,.0)]],
        'П': [[(.0,.0),(.0,1.),(.38,1.)],[(.5,1.),(.85,1.),(.85,.0)]],
        '0': [[(.369,1.),(.166,.974),(.0,.8),(.0,.225),(.18,.026),(.369,0.)],
              [(.5,0.),(.686,.028),(.84,.206),(.84,.784),(.684,.973),(.5,1.)]],
        '4': [[(.579,1.),(.0,.32),(.883,.32)],[(.679,1.),(.679,.46)],[(.679,.201),(.679,.0)]]
    }
    with m.at(c),m.detail(1):
        for i,k in enumerate('ЗИП04'):
            pos=i*1.21+(.502 if i>2 else .0)-3.113
            for line in glyphs[k]:
                for a,b in zip(line,line[1:]):
                    a=np.array([pos+a[0],a[1]-.5])*scale
                    b=np.array([pos+b[0],b[1]-.5])*scale
                    n=unit(b-a)
                    d=np.array([-n[1],n[0]])*scale*.075
                    a-=n*.019*scale
                    b+=n*.019*scale
                    q=np.array([a+d,b+d,a-d,b-d])
                    m.add(np.column_stack((q,np.zeros(4))),[(0,1,2),(2,1,3)],Z,q,mat)


def crates(m):
    # A transport chest supports a smaller latched metal case.
    for i in range(4):
        z=-.21+i*.14
        m.box((0.,.399,z),(.862,.039,.137),shade(PINE,[.82,.926,1.02,.937][i]),.005)
    for x in (-.407,.407):
        m.box((x,.202,0.),(.043,.354,.539),ASH,.004)
    for i in range(3):
        y=.082+.116*i
        for sign in (-1,1):
            m.box((0.,y,sign*.261),(.861,.112,.031),shade(ASH,[.901,1.063,.979][i]),.003)
    for x in (-.338,.338):
        m.box((x,.015,.0),(.093,.03,.537),OAK,.003)
        m.box((x,.427,.0),(.086,.023,.541),ASH,.003)
        for side in (-1,1):
            m.box((x,.215,side*.28),(.077,.39,.015),PINE,.0026)
            for y in (.061,.207,.369):
                m.bolt((x,y,side*.288),Z*side,.0058,DULL,.003,washer=False)
        # Low handles stop just short of the stacking rails.
        m.box((x,.391,.288),(.079,.072,.005),BRONZE,.001)
    for sign in (-1,1):
        for sd in (-1,1):
            m.box((sign*.421,.2,sd*.274),(.034,.371,.008),DULL,.0011)
            m.box((sign*.434,.201,sd*.232),(.008,.37,.09),DULL,.001)
            for y in (.077,.335):
                m.bolt((sign*.438,y,sd*.237),X*sign,.0052,slot=False)
        grip(m,(sign*.432,.237,.0),.203,.015,.006,DULL,False,ry(90.*sign))
        latch(m,(sign*.249,.341,.278),s=.089)
    stencil(m,(0.,.201,.2774),.072,(TAPE,'33291e'))
    plate(m,(-.114,.316,.277),(.16,.049),'fragile',rim=BRONZE,screws=False)
    steel_case(m,(-.038,.439,.026),(.676,.301,.413),GREEN_DARK,ry(-6.9))


def stack(m,c,w,d,h,colour=DOC,rot=None,pages=7):
    with m.at(c,rot):
        for i in range(pages):
            a=m.rng.uniform(-.043,.043)
            v=m.rng.uniform(.917,1.084)
            m.box((a*.194,h*(i+.504)/pages,-a*.101),
                  (w,h/pages*.985,d),shade(colour,v),.00039,ry(a*37.))


def folder(m,c,w=.281,d=.365,h=.046,mat=CARD,key='log',rot=None,tied=True):
    with m.at(c,rot):
        m.box((0.,.0018,0.),(w,.0034,d),mat,.00086)
        m.box((-w*.493,h*.5,0.),(.0061,h,d),shade(mat,.82),.0014)
        stack(m,(.002,.003,.0),w*.942,d*.969,h-.006,pages=7)
        m.box((0.,h-.0018,0.),(w,.0035,d),shade(mat,1.07),.00076)
        m.print((.019,h+.00035,-d*.259),(w*.513,d*.127),key,rx(-90))
        m.box((-.441*w,h+.00017,.0),(.012,.0007,d*.984),shade(mat,.758))
        for z in (-.307*d,.307*d):
            m.cyl((-.439*w,h+.001,z),Y,.0052,.0014,BRONZE,10)
            m.cyl((-.439*w,h+.0018,z),Y,.00294,.0011,HOLE,10)
        if tied:
            for z in (.021,.025):
                path=fillet([(-w*.5,.001,z),(-w*.509,h+.002,z),(w*.509,h+.002,z+.011),
                             (w*.509,.0,z+.011)],.006,3)
                m.tube(path,.00165,CANVAS,6,False)
            for x in (.035,.039):
                path=fillet([(x,.001,d*.503),(x,h+.003,d*.505),(x-.008,h+.003,-d*.505),
                             (x-.008,.001,-d*.505)],.006,3)
                m.tube(path,.00162,CANVAS,6,False)
            with m.detail(1):
                for sign in (-1,1):
                    loop=[(.034,h+.005,.03),(.045+.024*sign,h+.007,.042),
                          (.052+.036*sign,h+.006,.021),(.036,h+.005,.03),
                          (.049+.019*sign,h+.006,.013),(.062+.037*sign,h+.002,-.006)]
                    m.tube(spline(loop,22),.0015,CANVAS,6,False)


def files(m):
    folder(m,(-.111,.0,.0),.288,.362,.048,CARD,'archive',ry(-3.9))
    folder(m,(-.102,.053,-.007),.285,.356,.059,(CLOTH,'61563a'),'log',ry(4.1))
    with m.at((.158,.0,.018),ry(-3.9)):
        stack(m,(0.,0.,.0),.201,.286,.025,pages=8)
        # One loose curled work order is lifted at the upper corner.
        u,v=np.meshgrid(np.linspace(-.5,.5,14),np.linspace(-.5,.5,18))
        p=np.stack((u*.202,.027+.017*ease(.535,.952,u-v)**2+.0014*np.sin(v*17.+u*2.),v*.286),-1)
        x,y,w,h=m.regions['order']
        uv=np.stack((x+w*(u+.5),y+h*(v+.5)),-1)
        m.patch(p,(PLATE,'ffffff'),flip=True,uv=uv)
        m.patch(p-[0.,.00068,0.],DOC)
        with m.at((.015,.034,.019),ry(37)):
            m.cyl((.0,.0,.0),Z,.0046,.153,OCHRE,6)
            m.turn((.0,.0,.0),Z,[(.076,.0046),(.094,.001)],PINE,6)
            m.cyl((.0,.0,.095),Z,.0012,.004,BLACK,8)
            m.cyl((.0,.0,-.077),Z,.00496,.013,STEEL,10)
            m.cyl((.0,.0,-.088),Z,.00494,.011,(RUBBER,'924d3c'),10)


def coil(m,c,r=.126,rot=None):
    """A four-turn heavy flexible lead, with a moulded plug and strain relief."""
    with m.at(c,rot):
        angle=np.linspace(.13*pi,8.315*pi,103)
        radius=r*(.971+.024*np.sin(2.16*angle)+.018*np.sin(3.*angle))
        centreline=np.stack((radius*np.sin(angle),.009+.0173*(angle-angle[0])/(2*pi),
                             radius*np.cos(angle)),1)
        end=centreline[-1]
        free=[end,(r*1.043,.069,r*.143),(r*1.222,.037,.0),(r*1.291,.021,r*.401),
              (r*1.218,.021,r*.716)]
        m.tube(np.vstack((centreline,spline(free,15)[1:])),.00843,CORD,8)
        m.cyl((r*1.218,.022,r*.76),Z,.011,.036,TYRE,10)
        m.cyl((r*1.218,.022,r*.977),Z,.022,.042,CHAR,12,b=.005)
        for x in (-.009,.009):
            m.cyl((r*1.218+x,.022,r*.977+.029),Z,.0028,.019,GOLD,8)


def spanner(m,c,length=.215,rot=None):
    with m.at(c,rot):
        m.box((.0,.004,.0),(length,.008,.022),DULL,.0024)
        m.box((.0,.0078,.0),(length*.63,.0019,.012),IRON,.00071)
        m.ring((-length*.5,.006,0.),Y,.018,.006,STEEL,16,6)
        for sign in (-1,1):
            m.bar((length*.45,.004,.0),(length*.541,.004,sign*.022),(.008,.015),STEEL,.001,Y)
            m.bar((length*.529,.004,sign*.021),(length*.637,.004,sign*.017),(.008,.013),STEEL,.001,Y)


def shelving(m,levels,paint=GREEN):
    # Slotted angle uprights and two thin diagonal straps on the back.
    for sign in (-1,1):
        for side in (-1,1):
            x=.685*sign
            z=.216*side
            m.box((x,.01,z),(.049,.02,.048),IRON,.003)
            m.box((x,1.009,.229*side),(.048,2.002,.007),paint,.0013)
            m.box((.705*sign,1.009,.209*side),(.008,2.002,.049),GREEN_DARK,.0013)
            with m.detail(1):
                for i in range(32):
                    y=.066+i*.06
                    m.box((x,y,.233*side),(.011,.022,.0019),HOLE)
                    if i%2==0:
                        m.box((.709*sign,y,.206*side),(.0015,.021,.011),HOLE)
        m.bar((-.676,.159 if sign==1 else 1.905,-.214),(.676,1.905 if sign==1 else .159,-.214),
              (.024,.003),DULL,.0008,Z)
    for j,h in enumerate(levels):
        m.box((.0,h-.008,.0),(1.389,.016,.43),shade(CHALK,.851),.003)
        for side in (-1,1):
            m.box((.0,h-.023,.215*side),(1.375,.046,.017),shade(paint,.831+j*.046),.0025)
        for sign in (-1,1):
            m.bolt((sign*.684,h-.024,.233),Z,.0075,STEEL,slot=False)
            m.box((.684*sign,h-.024,.0),(.018,.047,.438),paint,.0021)


def shelf(m):
    levels=[.142,.532,.936,1.327,1.707,1.991]
    shelving(m,levels)
    # Negative space at eye level is deliberate. The larger cases sit low.
    steel_case(m,(-.296,levels[0],.003),(.557,.247,.303),shade(GREEN,.718),ry(2.))
    for j in range(3):
        oilcan(m,(.13+j*.171,levels[0],-.021+.017*j),[OCHRE,WINE,CHALK][j],ry([6.,-9.,4.][j]))
    archive_box(m,(-.421,levels[1],-.029),(.374,.244,.269),CARD,shade(CARD,1.049),ry(-3.))
    archive_box(m,(-.061,levels[1],.031),(.263,.17,.247),shade(CARD,.85),CARD,ry(-7.),'supply')
    coil(m,(.367,levels[1],.007),.151)
    for i,typ in enumerate([JADE,AMBER,CHAR,AMBER]):
        bottle(m,(-.546+.102*i,levels[2],.067-.071*(i%2)),[.212,.189,.201,.232][i],.043,typ,'mask' if i%2 else 'tonic')
    folder(m,(.395,levels[2],.0),.339,.297,.069,(PAPER,'928361'),'log',ry(-13.),False)
    with m.at((-.502,levels[3],.0)):
        for i in range(5):
            mat=[GREEN_DARK,CARD,BLUE,WINE,CHALK][i]
            with m.at((i*.065,.0,.0),rz(-3.2 if i<4 else -8.7)):
                m.box((.0,.152,-.036),(.051,.304,.265),shade(DOC,.731),.0014)
                for side in (-1,1):
                    m.box((.027*side,.152,-.029),(.0038,.307,.279),mat,.0012)
                m.box((.0,.153,.106),(.057,.308,.011),mat,.003)
                m.print((.0,.204,.112),(.13,.036),'archive',rz(-90.))
                with m.detail(1):
                    m.cyl((.0,.061,.113),Z,.014,.004,STEEL,12)
                    m.cyl((.0,.061,.1157),Z,.0118,.0022,HOLE,12)
    plate(m,(.37,levels[3]-.021,.224),(.101,.031),'desk',rim=DULL)
    for i in range(2):
        archive_box(m,(.036+i*.353,levels[4],-.04+i*.04),(.297,.179,.269),
                    shade(CARD,.806+i*.13),CARD,ry(-4.+i*8.),'shelf')


def cart(m):
    # A folded side handle below the clean upper work surface.
    c=-.05
    for i in (-1,1):
        for j in (-1,1):
            wheel(m,(c+i*.341,.0,j*.184),i*19.+j*23.,.057,WINE)
            m.box((c+i*.382,.529,j*.211),(.041,.733,.045),WINE,.005)
            m.box((c+i*.389,.51,j*.234),(.022,.656,.009),shade(WINE,.817),.002)
    for level in (.171,.467,.845):
        m.box((c,level,.0),(.817,.034,.491),WINE,.006)
        for side in (-1,1):
            m.box((c,level+.022,.232*side),(.824,.071,.018),shade(WINE,.883),.003)
            m.box((c+.399*side,level+.022,.0),(.025,.073,.465),WINE,.004)
            m.cyl((c,level+.055,.233*side),X,.0063,.779,shade(WINE,1.174),10)
            for x in (-1,1):
                m.bolt((c+x*.373,level+.021,.242*side),Z*side,.0062,DULL,slot=False)
    m.box((c,.892,.0),(.826,.028,.505),IRON,.006)
    m.box((c,.905,.0),(.803,.01,.476),TYRE,.0034)
    for i in range(2):
        y=.647+i*.125
        m.box((c,y,-.007),(.72,.12,.43),shade(WINE,.726),.004)
        m.box((c,y,.213),(.719,.117,.037),shade(WINE,.993+i*.072),.004)
        m.box((c,y+.027,.237),(.553,.028,.016),DULL,.002)
        m.box((c,y+.014,.239),(.549,.009,.014),IRON,.0013)
        m.box((c,y+.038,.244),(.566,.008,.01),STEEL,.0011)
        if i==0:plate(m,(c-.18,y-.021,.234),(.12,.036),'toolkit')
        else:keyhole(m,(c+.313,y-.017,.233),.028)
    grip(m,(.357,.823,0.),.339,.085,.014,STEEL,False,ry(90.))
    m.cyl((.442,.823,.0),Z,.021,.278,CHAR,16,.0036)
    coil(m,(c-.169,.191,.0),.123,ry(17))
    oilcan(m,(c+.233,.19,.021),CHALK,ry(-6.))
    spanner(m,(.139,.488,.141),.247,ry(11.))
    for i in range(5):
        h=.044+.009*i
        r=.014+.0022*i
        where=(c-.292+i*.061,.483+h*.5,.087)
        m.cyl(where,Y,r,h,CHROME,12)
        m.cyl(np.array(where)+Y*(h*.5+.0004),Y,r*.723,.0017,HOLE,6)
def memo(m,c,size,angle,label,corner,seed=1.,tear=0,under=(),fold=.0314,crop=(.0,.0,1.,1.)):
    """Sheet with a ragged silhouette, water marks and a turned corner."""
    w,d=size
    sx,sz=corner
    cols=22 if w>.116 else 14
    rows=30 if d>.151 else 15
    a,b=np.meshgrid(np.linspace(.0,1.,cols),np.linspace(.0,1.,rows))
    # Sample torn margins and the curled corner more densely than the centre.
    u=a-.5-.077*np.sin(2*pi*a)
    v=b-.5-.077*np.sin(2*pi*b)
    left=.0006+.0022*(.5+.5*np.cos(34.*v+seed))
    right=.001+.0011*np.sin(18.*v+seed)
    t=np.abs(v+.1*np.cos(seed))
    notch=.034*np.exp(-((t-.037)/.062)**2)+.0125*np.exp(-((t-.113)/.017)**2)
    if tear==-1:left+=notch+.0041*(1.-np.cos(92.*v+2.6*seed))
    if tear==1:right+=notch+.0035*(1.-np.cos(116.*v+seed))
    x=w*u+(.5-u)*left-(u+.5)*right
    top=.0026*(.5+.5*np.cos(25.*u+seed))
    bottom=.0037*(.5+.5*np.cos(36.*u+1.6*seed))
    z=d*v+(.5-v)*top-(v+.5)*bottom
    edge=np.minimum((.5-abs(u))*w,(.5-abs(v))*d)
    grain=.006*np.sin(14.*u+16.*v+seed)+.0045*np.sin(29.*u-31.*v+seed)
    tide=.016+grain+.013*np.cos(6.*u-3.1*v)
    damp=.987-.298*(1.-ease(tide-.002,tide+.009,edge))
    damp-=.134*np.exp(-((edge-tide)/.0048)**2)
    damp-=.273*np.exp(-((np.hypot(x-.034,z+.031)-.043)/.0029)**2)
    y=.00061+.0024*(1.-ease(.0,.018,edge))*(.5+.49*np.cos(36.*u-29.*v+seed))**2
    # Lower sheets touch the surface. Only the overlap region rises by a leaf.
    world=np.stack((x,y,z),-1)@ry(angle).T+c
    for where,(width,depth),turn in under:
        rel=(world-where)@ry(turn)
        margin=np.minimum(width*.5-abs(rel[...,0]),depth*.5-abs(rel[...,2]))
        y+=.00174*ease(-.024,.0,margin)
    uvx,uvy,uw,uh=m.regions[label]
    ux,uy,dx,dy=crop
    uvx,uvy=uvx+ux*uw,uvy+uy*uh
    uw,uh=uw*dx,uh*dy
    uv=np.stack((uvx+uw*np.clip(x/w+.5,0.,1.),
                 uvy+uh*np.clip(z/d+.5,0.,1.)),-1)
    bend=np.maximum(.0,fold-(w*(.5-u*sx)+d*(.5-v*sz))*.707107)
    r=fold*.479
    shorten=(bend-r*np.sin(bend/r))*.707107
    p=np.stack((x-sx*shorten,y+r*(1.-np.cos(bend/r)),z-sz*shorten),-1)
    dv,du=np.gradient(p,axis=(0,1))
    n=unit(np.cross(dv,du))
    back=p-n*.00061
    with m.at(c,ry(angle)):
        m.patch(p,(PLATE,'ffffff'),normals=n,uv=uv,damp=damp)
        m.patch(back,shade(DOC,.842),normals=-n,damp=damp)
        boundary=lambda q:np.vstack((q[0],q[1:,-1],q[-1,-2::-1],q[-2::-1,0]))
        m.patch([boundary(p),boundary(back)],shade(DOC,.819))
    return c,size,angle
def forms(m):
    a=memo(m,(-.204,.0,-.051),(.193,.285),11.,'order',(-1,-1),.87,-1)
    b=memo(m,(.048,.0,-.097),(.201,.269),-13.,'list',(1,-1),2.1,1,fold=.018)
    memo(m,(.197,.0,.068),(.191,.265),19.,'order',(1,1),3.7,1,[b],.025,(.02,.185,.954,.762))
    memo(m,(-.077,.0,.122),(.172,.187),-24.,'list',(-1,1),5.41,-1,[a,b],.021,(.116,.351,.875,.635))
    memo(m,(.254,.0,-.148),(.077,.097),27.,'list',(1,1),6.3,1,fold=.013,crop=(.621,.26,.374,.34))


def rack(m):
    """The stripped bay has a double-height opening where a shelf was removed."""
    levels=[.142,.741,1.052,1.649,1.992]
    shelving(m,levels,BLUE)
    # A bent length of pipe and removable elbows left after a repair.
    with m.at((-.295,levels[0]+.043,-.103),ry(-9.)):
        m.cyl((.0,.0,.0),X,.039,.614,shade(GREEN,.692),16,caps=False)
        for side in (-1,1):
            m.cyl((.296*side,.0,.0),X,.043,.037,IRON,14,caps=False)
            m.cyl((.277*side,.0,.0),X,.037,.006,HOLE,14)
    m.ring((-.145,levels[0]+.011,.086),Y,.072,.011,TYRE,18,8)
    m.ring((-.032,levels[0]+.009,.126),Y,.042,.009,DULL,18,6)
    archive_box(m,(.431,levels[0],.006),(.364,.213,.261),shade(CARD,.847),CARD,ry(9.),'supply')
    with m.at((-.405,levels[1]+.044,-.039),ry(-23)@rz(-90.)):
        bottle(m,(.0,.0,.0),.207,.044,(RESIN,'725031'),'tonic')
    memo(m,(.361,levels[1],-.019),(.185,.273),7.,'order',(-1,-1),.44,1,fold=.022)
    m.cyl((-.114,levels[1]+.008,.109),Y,.029,.016,CHAR,14,.002)
    m.cyl((-.114,levels[1]+.016,.109),Y,.025,.002,HOLE,14)
    for i,mat in enumerate(((RESIN,'665035'),(GLAZE,'a3a58a'),JADE)):
        bottle(m,(.389+i*.107,levels[2],.013-.073*(i%2)),[.174,.241,.212][i],.04,
               mat,'tonic' if i==0 else None)
    with m.at((-.381,levels[2],.047)):
        spanner(m,(.014,.0,-.051),.241,ry(-21.))
        for i in range(3):
            m.bolt((.083-.037*i,.0,.106-.027*(i%2)),Y,.0086,DULL,.012,slot=False)
    m.box((-.441,levels[3]+.013,.044),(.267,.026,.29),shade(CANVAS,.773),.009,ry(-9))
    m.box((-.419,levels[3]+.032,.104),(.244,.019,.303),CANVAS,.008,ry(-1.))
    with m.at((-.425,levels[3],.0)):
        bedding(m,.041,.247,.221,.208,CANVAS)
    plate(m,(.36,levels[3]-.023,.224),(.114,.036),'shelf',rim=IRON)
