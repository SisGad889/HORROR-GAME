"""Skid-mounted centrifugal pump, induction motor and pressure receiver."""
from hardware import *


CAST = (PAINT,'426864')
HULL = (PAINT,'536c72')
UNDER = (PAINT,'3c4847')
DUST = (PAINT,'999985')


def flange(m,face,axis,r,mat=CAST,count=8,open_end=True):
    """Raised face with a gasket land and a dark, recessed bore."""
    with m.at(face,frame(axis)):
        profile=[(-.34,.953),(-.301,1.),(-.077,1.),(-.035,.967),(-.035,.695),
                 (.0,.664),(.0,.544),(-.029,.517),(-.67,.517),(-.67,.62),
                 (-.37,.64),(-.34,.703),(-.34,.953)]
        m.turn((.0,.0,.0),Z,np.array(profile)*r,mat,32,False)
        if open_end:
            m.disc((.0,.0,-.536*r),Z,.532*r,HOLE,32)
            m.turn((.0,.0,.0),Z,np.array([(.004,.543),(.005,.662),(-.018,.684)])[::-1]*r,
                   DULL,32,False)
        else:
            m.cyl((.0,.0,.004*r),Z,.648*r,.033*r,shade(mat,1.079),24)
        for a in range(count):
            x,y=arc((a+.5)*2*pi/count,r*.834)
            m.bolt((x,y,-.034*r),Z,r*.087,STEEL,r*.087,slot=False)
            with m.detail(1):
                m.cyl((x,y,-.374*r),Z,r*.093,r*.092,IRON,6)
                m.cyl((x,y,-.421*r),Z,r*.051,r*.068,DULL,8)


def skid(m):
    for side in (-1,1):
        z=.483*side
        m.box((.0,.087,z),(2.295,.156,.036),UNDER,.004)
        for y in (.017,.159):
            m.box((.0,y,z),(2.318,.032,.18),UNDER,.004)
        for x in (-1.049,-.494,.136,.915):
            m.box((x,.086,z),(.028,.139,.149),UNDER,.004)
            m.box((x,.015,.496*side),(.129,.03,.178),IRON,.004)
            m.bolt((x,.175,.53*side),Y,.018,DULL,.021,slot=False)
        m.box((1.123*side,.091,.0),(.049,.136,.933),UNDER,.006)
    for x in (-.875,-.589,.179,.854):
        m.box((x,.195,.0),(.154,.048,.883),UNDER,.007)
def volute(m):
    """Expand the spiral passage into a round, tangent vertical outlet."""
    h=.698
    hub=-.761
    rows=[]
    b=np.linspace(.0,2*pi,29)
    for t in np.linspace(.0,1.,61):
        a=t*2*pi
        width=.108+.068*t
        offset=.257+.106*t
        r=offset+(.066+.076*t)*np.sin(b)
        x=hub+width*np.cos(b)
        rows.append(np.stack((x,h+r*sin(a),-r*cos(a)),1))
    for lift,width,r in ((.046,.176,.142),(.119,.173,.147),(.243,.159,.149),
                         (.337,.145,.145),(.551,.131,.131)):
        rows.append(np.stack((hub+width*np.cos(b),np.full(len(b),h+lift),-.363-r*np.sin(b)),1))
    p=np.asarray(rows)
    dv=np.gradient(p,axis=0)
    du=np.roll(p,-1,axis=1)-np.roll(p,1,axis=1)
    du[:,0]=du[:,-1]=p[:,1]-p[:,-2]
    m.patch(p,CAST,normals=unit(np.cross(du,dv)))
    # Raised seam along the casting's outermost line.
    m.tube(p[:,7],.0096,shade(CAST,.898),8,False)
    flange(m,(hub,1.30,-.363),Y,.199,CAST,10)
    m.cyl((hub,1.077,-.363),Y,.153,.026,CAST,28,b=.005)
    m.cyl((hub,h,.0),X,.303,.294,shade(CAST,.879),36,.021)
    for side in (-1,1):
        m.turn((hub,h,.0),X*side,[(.079,.311),(.134,.33),(.163,.308),(.166,.278),
              (.184,.272),(.193,.233),(.203,.215),(.218,.142)],CAST,36)
        m.ring((hub+.182*side,h,.0),X,.271,.0082,DULL,32,7)
        for i in range(10):
            dy,dz=arc(2*pi*(i+.33)/10.,.254)
            m.bolt((hub+.19*side,h+dy,dz),X*side,.0147,IRON,.019,slot=False)
        # Webbed feet and base shims.
        for x in (-.875,-.589):
            m.box((x,.245,.281*side),(.129,.057,.225),CAST,.007)
            m.bar((x,.248,.251*side),(x-.046,.548,.158*side),(.092,.066),CAST,.009,X)
            m.bolt((x,.275,.347*side),Y,.019,DULL,.026,slot=False)
    m.turn((hub,h,.0),-X,[(.212,.177),(.257,.166),(.302,.143),(.388,.131)],CAST,32,caps=False)
    flange(m,(-1.207,h,.0),-X,.207,CAST,10)
    # The mechanical seal and the exposed shaft just inside the safety guard.
    m.turn((hub,h,.0),X,[(.2,.152),(.26,.139),(.287,.121),(.328,.121)],CAST,28)
    m.cyl((-.422,h,.0),X,.137,.04,DULL,24,.005)
    m.cyl((-.244,h,.0),X,.056,.373,CHROME,20)
    m.cyl((-.277,h,.0),X,.102,.136,IRON,20,.009)
    m.cyl((-.282,h,.0),X,.111,.032,TYRE,18)
    # Grease fitting and a pressure tapping on the discharge side.
    m.cyl((-.469,.854,.0),Y,.024,.064,BRONZE,8)
    m.cyl((-.469,.891,.0),Y,.021,.023,GOLD,14,.004)
    m.tube(fillet([(hub,1.153,-.26),(hub,1.153,-.079),(-.928,1.128,-.023),
                   (-.943,1.045,.196),(hub,1.045,.196),(hub,1.167,.193)],.042),.0141,COPPER,10)
    m.cyl((hub,1.153,-.216),Z,.029,.041,BRONZE,6)
    m.cyl((hub,1.09,.193),Y,.028,.064,GOLD,6)
    m.cyl((hub,1.207,.193),Z,.106,.066,INK,24,.005)
    gauge(m,(hub,1.207,.224),.211,'pressure',.29,rx(-7))
    m.box((hub,.744,.423),(.218,.092,.032),CAST,.005)
    plate(m,(hub,.744,.439),(.199,.072),'pump')
def cowling(m,h):
    """The fan cover has a recessed fan and individual ventilation slots."""
    m.turn((.91,h,.0),X,[(.0,.322),(.026,.392),(.041,.407),(.18,.405),
             (.216,.397),(.26,.382),(.281,.357),(.298,.309),(.298,.285)],HULL,36)
    m.cyl((1.21,h,.0),X,.289,.007,HOLE,36)
    with m.detail(1):
        for i in range(-9,10):
            y=i*.028
            halfspan=sqrt(.283**2-y*y)
            m.box((1.218,h+y,.0),(.013,.012,halfspan*2.),HULL,rot=rz(7))
    m.ring((1.211,h,.0),X,.287,.012,HULL,36,7)
    m.cyl((1.216,h,.0),X,.069,.018,HULL,20,.003)
    m.cyl((1.224,h,.0),X,.044,.009,DULL,18,.003)
    for i in range(6):
        dy,dz=arc((i+.5)*pi/3.,.368)
        m.bolt((.949,h+dy,dz),-X,.012,DULL,.012,slot=False)


def drive(m):
    h=.698
    m.turn((.0,h,.0),X,[(-.095,.108),(-.052,.174),(-.052,.254),
           (-.021,.319),(.062,.364),(.092,.367),(.103,.329),(.891,.329),
           (.908,.367),(.952,.369),(.989,.312)],HULL,40)
    m.cyl((.076,h,.0),X,.381,.036,HULL,36,.007)
    m.cyl((.89,h,.0),X,.376,.027,HULL,36,.005)
    m.cyl((-.098,h,.0),X,.126,.041,DULL,24,.009)
    for i in range(26):
        with m.at((.0,h,.0),rx(i*360./26.)):
            m.box((.49,.348,.0),(.759,.074,.017),HULL,.005)
    for i in range(10):
        dy,dz=arc((i+.5)*pi*.2,.344)
        m.bolt((.038,h+dy,dz),-X,.015,IRON,.019,slot=False)
    cowling(m,h)
    for x in (.179,.854):
        for side in (-1,1):
            m.box((x,.249,.289*side),(.132,.065,.222),HULL,.009)
            m.bar((x,.265,.255*side),(x,.496,.169*side),(.127,.094),HULL,.01,X)
            m.bolt((x,.283,.354*side),Y,.02,DULL,.023,slot=False)
    m.box((.49,.704,.384),(.298,.131,.026),shade(HULL,.751),.004)
    plate(m,(.49,.704,.397),(.264,.093),'electric',rim=BRONZE)
    m.cyl((.259,1.091,.0),Y,.048,.095,HULL,12,.006)
    m.cyl((.259,1.139,.0),Y,.044,.024,IRON,6)
    m.ring((.259,1.211,.0),Z,.064,.017,DULL,20,8)
    # Terminal box, gland, retaining bolts, and the heavy line tied to the skid.
    m.box((.65,1.089,.015),(.257,.176,.261),HULL,.018)
    m.box((.65,1.177,.015),(.27,.019,.278),TYRE,.006)
    m.box((.65,1.199,.015),(.273,.039,.281),HULL,.009)
    for sign in (-1,1):
        for sd in (-1,1):
            m.bolt((.65+.103*sign,1.219,.124*sd+.015),Y,.0128,DULL,.012,slot=False)
    plate(m,(.65,1.219,.015),(.167,.066),'danger',rx(-90))
    m.cyl((.68,1.109,.158),Z,.051,.056,BRONZE,6)
    m.cyl((.68,1.109,.197),Z,.039,.038,IRON,12)
    m.tube(spline([(.68,1.109,.209),(.712,1.113,.338),(.838,.996,.449),
                   (.932,.737,.492),(.906,.412,.505),(.676,.259,.488),(.44,.219,.46),
                   (.242,.206,.479),(.041,.197,.469),(-.162,.19,.427),(-.271,.16,.363)],35),.0226,CORD,12)
    for x in (.083,.405):
        m.box((x,.197,.472),(.034,.051,.071),DULL,.007)
def guard(m):
    # The guard is open below, clamped to two channel supports.
    a,x=np.meshgrid(np.linspace(-pi*.5,pi*.5,21),[-.414,-.091])
    normal=np.stack((x*.0,np.cos(a),np.sin(a)),2)
    for r,sign,mat in ((.215,1.,OCHRE),(.207,-1.,shade(OCHRE,.521))):
        p=np.stack((x,.698+np.cos(a)*r,np.sin(a)*r),2)
        m.patch(p,mat,normals=normal*sign)
    for end in (-.41,-.095):
        pts=np.stack((x[0]*.0+end,.698+.211*np.cos(a[0]),.211*np.sin(a[0])),1)
        m.tube(pts,.0095,shade(OCHRE,.913),8,False)
    m.box((-.253,.19,.0),(.111,.044,.917),UNDER,.003)
    for side in (-1,1):
        m.box((-.253,.564,.211*side),(.324,.27,.008),OCHRE,.002)
        m.box((-.253,.429,.227*side),(.341,.024,.061),OCHRE,.003)
        m.box((-.253,.312,.219*side),(.069,.213,.064),UNDER,.004)
        for x in (-.372,-.134):
            m.bolt((x,.441,.241*side),Y,.009,IRON,.011,slot=False)
        with m.detail(1):
            louvres(m,(-.253,.555,.215*side),.224,4,.041,OCHRE,ry(90.-90.*side))


def motor(m):
    skid(m)
    volute(m)
    drive(m)
    guard(m)
def handwheel(m,c,r=.118,rot=None):
    """Five-spoke cast stop valve. +Z points towards the operator."""
    with m.at(c,rot):
        m.cyl((.0,.0,-.013),Z,.182*r,.073,STEEL,10)
        m.ring((.0,.0,.0),Z,.94*r,r*.097,WINE,26,8)
        m.cyl((.0,.0,.0),Z,.233*r,.312*r,WINE,14,.004)
        m.cyl((.0,.0,.21*r),Z,.147*r,.151*r,DULL,6)
        for i in range(5):
            a=2*pi*(i+.22)/5.
            x,y=arc(a,r*.94)
            m.rod((.0,.0,-.06*r),(x,y,.0),r*.066,WINE,9)


def vessel(m):
    # The internal dome, welded head seam, two belly bands, and four saddled feet.
    profile=[(.187,.117),(.194,.247),(.214,.363),(.252,.451),(.296,.513),(.34,.544),
             (.408,.554),(.49,.557),(.744,.557),(1.003,.557),(1.314,.557),
             (1.636,.557),(1.928,.557),(2.041,.553),(2.099,.538),(2.146,.499),
             (2.189,.433),(2.226,.347),(2.247,.228),(2.257,.122)]
    m.turn((.0,.0,.0),Y,profile,DUST,56,smooth=True)
    for y,r in ((.389,.552),(1.212,.556),(2.041,.552)):
        m.ring((.0,y,.0),Y,r,.0077,shade(DUST,.821),48,6)
    for y in (.525,1.947):
        m.turn((.0,y,.0),Y,[(-.051,.555),(-.044,.573),(-.031,.578),
                (.029,.578),(.043,.573),(.052,.555)],HULL,48,False)
        for side in (-1,1):
            m.ring((.0,y+.031*side,.0),Y,.578,.0045,DULL,48,6)
        with m.at((.0,y,.0),ry(-22.)):
            for side in (-1,1):
                m.box((.028*side,.0,.6),(.019,.079,.063),HULL,.003)
            m.cyl((.0,.0,.61),X,.0092,.134,IRON,9)
            for x in (-.049,.049):
                m.cyl((x,.0,.61),X,.016,.021,DULL,6)
    for i in range(4):
        with m.at((.0,.0,.0),ry(i*90.+45.)):
            m.box((.0,.019,.461),(.213,.038,.197),UNDER,.006)
            m.box((.0,.201,.461),(.126,.339,.146),HULL,.011)
            m.bar((.0,.061,.41),(.0,.229,.253),(.097,.058),HULL,.006)
            for side in (-1,1):
                m.bolt((.083*side,.039,.517),Y,.0124,DULL,.021,slot=False)
    m.cyl((.0,2.273,.0),Y,.111,.117,CAST,26,caps=False)
    flange(m,(0.,2.394,.0),Y,.158,CAST,8)
def ladder(m):
    # Return the two handrails over the welded shoulder of the vessel.
    with m.at((.0,.0,.0),ry(68)):
        for side in (-1,1):
            x=.201*side
            path=[(x,.197,.688),(x,2.284,.688),(x,2.284,.39),(x,2.091,.39)]
            m.tube(fillet(path,.132,7),.021,OCHRE,12)
            for y in (.525,1.947):
                m.bar((x,y,.51),(x,y,.689),(.042,.068),UNDER,.005)
                m.box((x,y,.692),(.069,.085,.042),HULL,.007)
                m.bolt((x,y,.714),Z,.012,DULL,.012,slot=False)
            m.cyl((x,.212,.688),Y,.026,.046,DULL,12,.003)
        for i in range(7):
            y=.238+i*.291
            m.cyl((.0,y,.683),X,.0175,.403,OCHRE,12,b=.002)
            m.cyl((.0,y,.683),X,.0189,.269,DULL,12)


def level_indicator(m):
    """External sight column with soft-copper feeds and a protected gauge strip."""
    with m.at((.0,.0,.0),ry(-42)):
        m.box((.0,1.193,.568),(.091,.923,.037),INK,.005)
        m.box((-.019,1.193,.588),(.042,.899,.005),CHALK,.002)
        for i in range(25):
            width=.024 if i%4==0 else .014
            y=.787+i*.033
            m.box((-.001-width*.5,y,.592),(width,.0047,.002),WINE if i>21 else IRON)
        for y in (.741,1.638):
            m.cyl((.0,y,.583),Z,.037,.129,BRONZE,8)
            m.cyl((.0,y,.645),Z,.033,.026,GOLD,14,.004)
            m.cyl((.0,y,.621),Y,.029,.099,BRONZE,8)
            m.cyl((.0,y,.677),Z,.019,.041,STEEL,8)
            m.box((.0,y,.696),(.068,.015,.013),WINE,.003,rz(22.))
        m.cyl((.0,1.193,.622),Y,.017,.823,(GLAZE,'a0ad9b'),16)
        m.cyl((.0,1.088,.622),Y,.0178,.613,(GLAZE,'3b5758'),16)
        for side in (-1,1):
            m.cyl((.021*side,1.19,.641),Y,.0041,.894,DULL,8)


def service_cover(m):
    m.turn((.0,1.046,.0),Z,[(.406,.253),(.523,.263),(.561,.27),
           (.583,.278),(.626,.278),(.633,.264)],CAST,42)
    m.cyl((.0,1.046,.634),Z,.264,.017,TYRE,40)
    m.turn((.0,1.046,.0),Z,[(.639,.263),(.644,.272),(.67,.272),(.676,.267),
             (.676,.202),(.687,.191),(.693,.142),(.694,.081)],HULL,42)
    for i in range(12):
        dx,dy=arc((i+.5)*pi/6.,.237)
        m.bolt((dx,1.046+dy,.677),Z,.0157,DULL,.021,slot=False)
    m.cyl((.0,1.046,.708),Z,.053,.05,IRON,8)
    handwheel(m,(.0,1.046,.749),.162)
    for y in (.948,1.144):
        m.box((.267,y,.634),(.094,.067,.137),CAST,.006)
        m.cyl((.305,y,.657),Y,.019,.088,DULL,12)
        m.cyl((.305,y,.657),Y,.021,.041,STEEL,12)
def tank_connections(m):
    # Side inlet, rear connection, and a compact pressure line under the gauge.
    for angle,y,r,d in ((-84.,.893,.146,.707),(176.,1.617,.176,.663)):
        with m.at((.0,.0,.0),ry(angle)):
            m.cyl((.0,y,.561),Z,.696*r,.124,CAST,24,b=.005,caps=False)
            flange(m,(.0,y,d),Z,r,CAST)
    m.cyl((.0,1.688,.582),Z,.127,.106,INK,30,.008)
    gauge(m,(.0,1.688,.635),.251,'pressure',.69)
    m.cyl((.0,1.552,.599),Y,.026,.072,GOLD,6)
    m.tube(fillet([(.0,1.568,.598),(.0,1.489,.598),(.243,1.489,.598),
                   (.243,1.489,.46)],.048),.0132,COPPER,10)
    m.cyl((.243,1.489,.523),Z,.028,.064,BRONZE,6)
    with m.at((.0,.0,.0),ry(26.)):
        m.box((.0,1.741,.554),(.221,.092,.032),DULL,.007)
        plate(m,(.0,1.741,.569),(.215,.082),'hot')
    # Rear isolating cock with its own descending drain.
    with m.at((.0,.0,.0),ry(-136.)):
        path=[(.0,1.623,.501),(.0,1.623,.65),(.0,.189,.65),(.0,.189,.231)]
        m.tube(fillet(path,.099),.031,CAST,14)
        for y in (.525,.741,1.126):
            m.cyl((.0,y,.65),Y,.043,.039,STEEL,8)
        m.box((.0,.522,.599),(.083,.048,.161),HULL,.005)
        m.sphere((.0,.814,.65),.071,BRONZE,14,7)
        m.cyl((.0,.814,.737),Z,.03,.107,GOLD,8)
        handwheel(m,(.0,.814,.81),.099)
        plate(m,(.0,1.079,.685),(.159,.06),'gas',rim=IRON)
    for sign in (-1,1):
        m.cyl((.364*sign,2.211,.0),Y,.036,.087,IRON,9)
        m.ring((.364*sign,2.292,.0),Z,.056,.013,DULL,19,7)


def tank(m):
    vessel(m)
    ladder(m)
    level_indicator(m)
    service_cover(m)
    tank_connections(m)
