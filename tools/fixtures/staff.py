"""Steel changing cabinets and worn office furniture. Front of every item faces +Z."""
from hardware import *


def lockers(m):
    # Three folded channels share a back plate. The last leaf swings forward,
    # leaving a 16 cm opening inside the collision envelope.
    m.box((.0,1.005,-.257),(1.136,1.85,.016),GREEN_DARK,.003)
    for x in (-.559,-.189,.189,.559):
        m.box((x,1.004,-.074),(.02,1.842,.38),GREEN,.0024)
        m.box((x,.997,.109),(.025,1.838,.023),shade(GREEN,.86),.0025)
    for y,h,mat in [(.106,.037,GREEN_DARK),(.155,.045,GREEN),(1.896,.051,MINT),(1.93,.02,GREEN)]:
        m.box((0.,y,-.069),(1.14,h,.392),mat,.004)
    for x in (-.539,-.183,.183,.539):
        for z in (-.222,.087):
            m.box((x,.054,z),(.049,.098,.048),IRON,.003,rz(1.3*x))
            m.box((x,.007,z),(.051,.014,.052),TYRE,.003)
    for i,colour in enumerate([GREEN,shade(GREEN,1.106),shade(MINT,.813)]):
        x=(i-1)*.371
        # The closed doors have a recessed plinth visible in the reveals.
        if i<2:
            m.box((x,1.011,.019),(.348,1.687,.019),shade(GREEN_DARK,.671),.002)
        if i==2:
            for y in (.402,1.471):
                m.box((x,y,-.066),(.349,.018,.349),GREEN_DARK,.003)
                m.box((x,y-.009,.108),(.35,.028,.011),GREEN,.0019)
            m.rod((x-.179,1.38,-.046),(x+.179,1.38,-.046),.011,STEEL)
            with m.at((x+.036,0.,0.)):
                bedding(m,1.476,.082,.201,.431,CANVAS)
                m.box((.0,1.49,-.007),(.222,.043,.194),CANVAS,.017)
                m.box((.0,.47,-.014),(.213,.118,.181),CARD,.008,ry(-9.))
        hx=x-.169
        theta = [-.12,.093,-28.75][i]
        with m.at((hx,1.022,.119),ry(theta)):
            m.box((.169,.0,.0),(.337,1.674,.018),colour,.0035)
            for sx in (.015,.324):
                m.box((sx,.0,.0098),(.014,1.671,.0054),shade(colour,.962),.0014)
            for y in (-.814,.814):
                m.box((.169,y,.0094),(.301,.027,.005),colour,.0014)
            for y in (-.66,.606):
                louvres(m,(.168,y,.0096),.206,6,.026,colour)
            plate(m,(.169,.751,.0096),(.094,.042),str(17+i),rim=BRONZE)
            if i==1:
                plate(m,(.121,.348,.0097),(.144,.049),'locker',rot=rz(-3.2),rim=IRON)
            # Inset folded pocket with a split bail and a brass cylinder.
            m.box((.283,.072,.012),(.073,.193,.007),shade(colour,.745),.0024)
            m.box((.282,.069,.016),(.052,.15,.003),BLACK,.0012)
            grip(m,(.282,.073,.018),.137,.025,.0066,STEEL,True)
            keyhole(m,(.282,-.065,.01),.033)
            for y in (-.691,.016,.694):
                hinge(m,(-.001,y,.011),.101,.0064)
                m.box((.011,y,.012),(.024,.043,.004),DULL,.001)
            if i==0:
                m.box((.282,-.136,.016),(.039,.038,.019),BRONZE,.003,rz(-6))
                m.tube(fillet([(.27,-.128,.017),(.27,-.091,.012),(.294,-.089,.012),(.294,-.128,.018)],.011),.003,CHROME,8)
        m.box((x,.128,.13),(.33,.018,.006),shade(GREEN_DARK,.62),.0015)


def bench(m):
    for i in range(4):
        z=-.1515+.101*i
        c=shade(ASH,[.923,1.06,.827,.998][i])
        m.box((.0,.427,z),(1.54,.046,.094),c,.006,grain=0)
        for x in (-.587,.587):
            with m.detail(1):
                m.cyl((x,.4499,z),Y,.009,.0022,BRONZE,10)
                m.bolt((x,.4504,z),Y,.006,DULL,.0019,washer=False)
    for sign in (-1,1):
        x=sign*.587
        m.box((x,.386,0.),(.052,.035,.388),INK,.004)
        for side in (-1,1):
            p=(x,.345,.116*side)
            q=(x+.023*sign,.025,.171*side)
            m.bar(p,q,(.039,.042),GREEN_DARK,.004,X)
            m.box((q[0],.017,q[2]),(.055,.033,.053),TYRE,.004)
            m.bar((x,.383,.082*side),(x+.005*sign,.282,.122*side),(.027,.039),INK,.002,X)
            m.bolt((x+sign*.0264,.387,.146*side),X*sign,.0061,STEEL,slot=False)
        m.bar((x+.014*sign,.133,-.145),(x+.014*sign,.133,.145),(.027,.027),GREEN_DARK)
    for side in (-1,1):
        m.box((.0,.362,.105*side),(1.23,.045,.028),INK,.003)
    m.box((.0,.139,.0),(1.22,.037,.036),GREEN_DARK,.003)


def desk(m):
    # A cantilevered metal lip and unoccupied linoleum worktop.
    m.box((.0,.775,.0),(1.48,.052,.72),GREEN_DARK,.008)
    m.box((.0,.803,.0),(1.463,.014,.704),BOTTLE,.0054)
    m.box((.0,.794,.352),(1.44,.009,.011),STEEL,.0017)
    for x in (-.694,.646):
        for z in (-.293,.282):
            feet(m,x,z,.0,.024,.021)
            m.box((x,.392,z),(.042,.717,.043),GREEN,.005)
        m.box((x,.118,-.005),(.045,.037,.619),GREEN_DARK,.003)
    m.box((.0,.579,-.295),(1.359,.339,.028),GREEN,.003)
    m.box((.0,.422,-.274),(1.351,.026,.014),GREEN_DARK,.002)
    m.box((-.197,.714,.276),(.968,.074,.051),GREEN_DARK,.004)
    m.box((-.209,.71,.302),(.88,.054,.018),GREEN,.003)
    grip(m,(-.192,.71,.311),.131,.024,.005,STEEL)
    # Right-hand pedestal. Folded seams surround the staggered drawer fronts.
    x=.458
    m.box((x,.447,-.014),(.437,.592,.58),GREEN_DARK,.008)
    m.box((x,.456,.276),(.411,.561,.023),INK,.004)
    for i,(y,h) in enumerate([(.278,.191),(.465,.166),(.64,.162)]):
        gap=.033 if i==1 else .012
        m.box((x,y,.283+gap*.5),(.389,h-.015,gap+.005),shade(GREEN_DARK,.683),.002)
        m.box((x,y,.289+gap),(.419,h,.021),shade(GREEN,1.-.051*i),.0042)
        grip(m,(x,y+.018,.301+gap),.157,.028,.0074,DULL)
        if i!=1:
            plate(m,(x,y-.034,.301+gap),(.084,.028),'desk' if i==0 else 'archive',rim=BRONZE)
        if i==2:keyhole(m,(x+.151,y+.012,.301+gap))
    for sign in (-1,1):
        m.box((x+sign*.214,.447,-.021),(.019,.592,.613),GREEN,.003)
    m.box((x,.148,-.037),(.435,.023,.55),GREEN_DARK,.003)
    for xx in (-.581,.172):
        for y in (.469,.707):
            m.bolt((xx,y,-.281),Z,.0068)


def chair(m):
    for side in (-1,1):
        x=side*.19
        front=[(x+.016*side,.026,.211),(x,.396,.161),(x,.396,-.169),
               (x+.014*side,.026,-.207)]
        m.tube(fillet(front,.056,6),.015,GREEN_DARK,14)
        for xx,y,z in (front[0],front[-1]):
            m.cyl((xx,.019,z),Y,.02,.038,TYRE,12,.003)
        m.tube(fillet([(x,.368,.053),(x,.368,-.15),(x,.706,-.211),(x,.794,-.208)],.033),
               .0137,GREEN,14)
        m.cyl((x,.794,-.208),Y,.0142,.019,TYRE,10,.0022)
    for z in (-.132,.142):
        m.rod((-.19,.356,z),(.19,.356,z),.012,INK)
    m.rod((-.192,.2,-.192),(.192,.2,-.192),.012,INK)
    m.box((.0,.409,.022),(.458,.021,.461),OAK,.007)
    # Upholstery shrinks at the binding and sags towards the centre.
    u,v=np.meshgrid(np.linspace(-1,1,29),np.linspace(-1,1,27))
    s = np.maximum(abs(u),abs(v))
    x=.236*u*(1.-.082*abs(v)**10)
    z=.025+.238*v*(1.-.068*abs(u)**10)
    y=.461-.018*np.exp(-3.1*(u*u+v*v))-.018*s**11
    y+=.0032*np.sin(u*19.+v*7.)*s**7
    p=np.stack((x,y,z),-1)
    m.patch(p,HIDE,flip=True)
    boundary = np.vstack([p[0],p[1:,-1],p[-1,-2::-1],p[-2::-1,0]])
    low=boundary*[.977,0.,.977]+[0.,.417,0.]
    m.patch([boundary,low],shade(HIDE,.914))
    m.tube(boundary,.0032,shade(HIDE,.651),7,False)
    with m.at((.0,.744,-.177),rx(-8)):
        m.box((0.,.0,-.013),(.48,.221,.038),shade(HIDE,.74),.017)
        m.box((0.,.0,.009),(.47,.218,.048),HIDE,.021)
        rolled_edge(m,(0.,0.,.028),(.452,.201),.0031,shade(HIDE,.658))
        for x in (-.19,.19):
            for y in (-.053,.052):
                m.bolt((x,y,-.032),-Z,.0057)
                m.cyl((x,y,.0327),Z,.008,.004,shade(HIDE,.742),10)
