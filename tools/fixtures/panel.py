"""A four-bank operator console and a wired dispatch radio."""
from hardware import *


def pedestal(m):
    m.box((.0,.049,-.059),(1.494,.098,.553),INK,.013)
    m.box((.0,.42,-.057),(1.554,.697,.589),GREEN_DARK,.014)
    m.box((.0,.081,-.057),(1.561,.027,.598),DULL,.005)
    m.box((.0,.421,.238),(1.502,.622,.019),BLACK,.003)
    for i,x in enumerate((-.492,0.,.492)):
        side=1 if i==2 else -1
        with m.at((x,.421,.262)):
            m.box((.0,.0,-.013),(.485,.609,.026),shade(GREEN,.932+.033*i),.007)
            for y in (-.211,.211):
                hinge(m,(side*.239,y,-.002),.097,.0077)
            grip(m,(-side*.177,.056,.0),.128,.031,.0078,STEEL,True)
            keyhole(m,(-side*.177,.172,.0),.033)
            if i==1:
                plate(m,(.0,.183,.0),(.227,.087),'danger')
            with m.detail(1):
                louvres(m,(-.025,-.194,.0),.301,4,.031,GREEN)
    # The upper wedge follows the control deck in cross section.
    for sign in (-1,1):
        m.box((sign*.788,.738,-.045),(.032,.067,.614),GREEN,.004)
        with m.detail(1):
            louvres(m,(sign*.777,.537,-.083),.301,6,.037,GREEN_DARK,ry(sign*90.))
    m.box((.0,.789,-.193),(1.612,.241,.331),GREEN,.009)
    m.box((.0,.781,.096),(1.583,.098,.245),GREEN_DARK,.007,rx(18))
    m.box((.0,.419,-.354),(1.427,.565,.016),shade(GREEN,.781),.006)
    for x in (-.682,-.231,.231,.682):
        for y in (.16,.681):
            m.bolt((x,y,-.362),-Z,.0094,DULL,.005)
    with m.detail(1):
        for x in (-.35,.35):
            louvres(m,(x,.535,-.362),.467,4,.033,GREEN_DARK,ry(180))
        for x in (-.537,-.446):
            m.cyl((x,.249,-.351),Z,.03,.038,IRON,8)
    # External braided earth lead fixed to the two service lugs.
    cord=[(.776,.276,.058),(.819,.268,.044),(.832,.191,-.055),(.801,.157,-.214),(.779,.214,-.226)]
    m.tube(spline(cord,24),.008,TYRE,9)
    for x,y,z in (cord[0],cord[-1]):
        m.cyl((x,y,z),X,.017,.041,BRONZE,8)
        m.ring((x+.017,y,z),X,.014,.0038,GOLD,14,6)


def instruments(m):
    with m.at((.0,1.161,-.057),rx(-6)):
        m.box((.0,.0,-.129),(1.628,.493,.256),GREEN_DARK,.024)
        m.box((.0,.0,.001),(1.587,.439,.018),IRON,.009)
        m.box((.0,.0,.011),(1.566,.418,.016),MINT,.005)
        m.box((.0,.221,-.08),(1.673,.044,.307),GREEN,.012)
        m.box((.0,.204,.069),(1.615,.021,.015),DULL,.003)
        for side in (-1,1):
            m.box((.804*side,.0,.01),(.043,.437,.071),GREEN,.009)
        for x in (-.752,-.123,.463,.752):
            for y in (-.181,.181):
                m.bolt((x,y,.019),Z,.0088)
        for i,(key,label,level) in enumerate((
                ('pressure','feed',.54),('water','level',.715),
                ('volt','mains',.762),('amp','load',.087))):
            x=-.611+.304*i
            gauge(m,(x,.035,.019),.247,key,level)
            plate(m,(x,-.135,.019),(.146,.047),label,screws=False)
        # Recessed annunciator bank, with an original stamped maker's plate.
        m.box((.609,.0,.026),(.236,.317,.019),GREEN_DARK,.006)
        plate(m,(.609,.102,.035),(.197,.068),'console')
        for i,tone in enumerate((AMBER,JADE,STOP,JADE,AMBER,STOP)):
            x=.609+(i%3-1)*.067
            y=.005-(i//3)*.094
            pushbutton(m,(x,y,.034),.0182,tone)
        with m.detail(1):
            for x in (-.536,0.,.536):
                louvres(m,(x,.018,-.257),.387,5,.033,GREEN_DARK,ry(180))
def deck(m):
    with m.at((.0,.853,.133),rx(-72)):
        m.box((.0,.0,-.041),(1.68,.481,.083),GREEN,.017)
        m.box((.0,-.225,-.011),(1.651,.034,.033),DULL,.007)
        m.box((.0,-.224,.008),(1.638,.026,.015),TYRE,.006)
        for i in range(4):
            x=-.611+.304*i
            with m.at((x,.0,.001)):
                m.box((.0,.0,.0),(.292,.363,.016),shade(BLUE,.98+i*.026),.005)
                plate(m,(.0,.134,.008),(.145,.044),f'a{i+1}',screws=False)
                toggle(m,(-.087,.039,.008),.013,22 if i!=1 else -29)
                toggle(m,(.004,.039,.008),.013,-27 if i==1 else 24)
                pushbutton(m,(.094,.039,.008),.017,AMBER if i%2 else JADE)
                dial(m,(-.083,-.093,.008),.034,-21.+39*i)
                pushbutton(m,(.002,-.093,.008),.021,JADE)
                pushbutton(m,(.093,-.093,.008),.021,STOP)
                for side in (-1,1):
                    m.bolt((.127*side,.161*side,.008),Z,.0054,DULL,.003,washer=False)
        m.box((.607,.0,.001),(.248,.363,.015),shade(MINT,.929),.006)
        plate(m,(.612,.118,.008),(.119,.047),'stop',screws=False)
        pushbutton(m,(.611,.013,.008),.043,STOP,True)
        for i,label in enumerate(('auto','light')):
            x=.549+i*.121
            plate(m,(x,-.082,.008),(.085,.028),label,screws=False)
            toggle(m,(x,-.137,.008),.014,-29 if i else 18)


def console(m):
    pedestal(m)
    instruments(m)
    deck(m)
def transceiver(m):
    # A two-part case with metal corner protectors and a vinyl carrying handle.
    casing=(PAINT,'495951')
    with m.at((.036,.0,-.021)):
        for side in (-1,1):
            for sd in (-1,1):
                m.cyl((.134*side,.011,.071*sd),Y,.014,.021,TYRE,12,b=.002)
            m.box((.0,.091,.083*side),(.338,.165,.025),INK,.0087)
        m.box((.0,.092,.0),(.332,.159,.178),casing,.011)
        m.box((.0,.149,.002),(.335,.004,.161),DULL,.001)
        m.box((.0,.091,.093),(.323,.151,.013),DULL,.005)
        m.box((.0,.091,.098),(.315,.143,.011),shade(casing,1.135),.004)
        for side in (-1,1):
            with m.detail(1):
                louvres(m,(.166*side,.112,.0),.089,4,.013,casing,ry(90*side))
                for sd in (-1,1):
                    m.bolt((.148*side,.091+.061*sd,.104),Z,.0046,STEEL,.00196,washer=False)
        # A half-covered speaker with an inset brass grille.
        m.box((-.088,.108,.104),(.113,.084,.006),CHAR,.003)
        for i in range(9):
            y=.074+.0086*i
            m.box((-.088,y,.108),(.113,.0032,.004),DULL,rot=rx(-12))
        for x in (-.143,-.034):
            m.box((x,.108,.108),(.004,.086,.005),STEEL,.0011)
        plate(m,(-.088,.044,.103),(.091,.031),'radio')
        m.box((.058,.132,.105),(.167,.041,.008),CHAR,.003)
        m.print((.058,.132,.1094),(.154,.031),'tuning',kind=DIAL)
        m.box((.023,.132,.1099),(.0014,.029,.0006),WINE)
        for i,label in enumerate(('volume','freq')):
            x=.024+i*.078
            r=.017+i*.006
            plate(m,(x,.089,.104),(.057,.017),label,screws=False)
            dial(m,(x,.05,.104),r,-93 if i else 18)
        pushbutton(m,(-.015,.071,.104),.0062,AMBER)
        toggle(m,(-.016,.036,.104),.0062,23)
        for side in (-1,1):
            m.box((.081*side,.177,.0),(.034,.009,.037),DULL,.0024)
            m.cyl((.081*side,.183,.0),Z,.0068,.039,STEEL,10)
            m.bolt((.09*side,.181,.0),Y,.0036,STEEL,.002,washer=False)
        p=[(-.081,.183,.0),(-.068,.193,.0),(-.043,.212,.0),(-.015,.214,.0),
           (.021,.217,.0),(.055,.21,.0),(.076,.191,.0),(.083,.183,.0)]
        p=spline(p,18)
        m.tube(p,.0062,CORD,10)
        m.tube(p+[0.,0.,.007],.0053,TYRE,10)
        m.tube(p-[0.,0.,.007],.0053,TYRE,10)
        m.box((.0,.09,-.097),(.277,.117,.011),casing,.003)
        plate(m,(-.071,.102,-.103),(.101,.033),'radio',ry(180))
        louvres(m,(.067,.109,-.103),.083,4,.013,casing,ry(180))
        for i in range(2):
            x=.087-.051*i
            m.cyl((x,.054,-.104),Z,.011,.011,STEEL,8)
            m.cyl((x,.054,-.111),Z,.007,.004,HOLE,10)
def microphone(m):
    # Heel catch and a fixed saddle on the left end of the chassis.
    m.box((-.146,.088,-.005),(.046,.089,.056),INK,.005)
    m.box((-.166,.116,.017),(.054,.027,.039),STEEL,.004)
    m.cyl((-.165,.137,.02),Z,.018,.036,BLACK,14)
    with m.at((-.166,.17,.061),rx(-14)):
        m.box((.0,-.013,.0),(.059,.121,.046),(RESIN,'514943'),.014)
        m.box((.0,.029,.004),(.073,.092,.057),(RESIN,'514943'),.016)
        m.box((.0,.028,.03),(.056,.067,.009),DULL,.004)
        m.box((.0,.028,.034),(.051,.061,.005),HOLE,.002)
        for i in range(7):
            m.box((0.,.004+.0081*i,.037),(.051,.003,.0038),CHROME,rot=rx(-11))
        for side in (-1,1):
            m.box((side*.0255,.028,.037),(.003,.059,.004),DULL)
        m.box((-.03,-.034,.0),(.008,.045,.027),STOP,.0035)
        for j in range(4):
            m.box((0.,-.027-j*.008,.023),(.041,.003,.003),shade(CHAR,1.31))
        m.cyl((0.,-.074,.0),Y,.012,.018,DULL,10)
        m.cyl((0.,-.091,.0),Y,.008,.024,CORD,10)
    # The return lead rests on the table and springs back up to its socket.
    m.cyl((.18,.06,.088),Z,.008,.019,DULL,8)
    m.cyl((.18,.06,.097),Z,.005,.015,CORD,9)
    t=np.linspace(0.,1.,211)
    a=2*pi*19.*t
    coil=np.stack((-.127+t*.201,.014+.01*np.cos(a)+.0023*np.sin(t*pi),
                   .105+.01*np.sin(a)+.003*np.cos(t*7.)),1)
    head=spline([(-.166,.072,.085),(-.172,.043,.114),(-.159,.022,.121),
                 (-.134,.024,.105),coil[0]],15)
    tail=spline([coil[-1],(.082,.025,.113),(.104,.012,.114),(.139,.007,.109),
                 (.173,.017,.117),(.188,.047,.118),(.18,.06,.101)],23)
    m.tube(np.vstack((head[:-1],coil,tail[1:])),.00342,CORD,7)


def radio(m):
    transceiver(m)
    microphone(m)
