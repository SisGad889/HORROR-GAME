"""A narrow transfer trolley and a free-standing ceramic wash station."""
from hardware import *
from stores import wheel


def bolster(m,c,w,d,h,mat,rot=None,pillow=False):
    """Flexible mattress with an inset binding, soft sides and compressed centre."""
    u,v=np.meshgrid(np.linspace(-1.,1.,23),np.linspace(-1.,1.,38 if not pillow else 22))
    s=np.maximum(abs(u),abs(v))
    x=w*.5*u*(1.-.136*abs(v)**13)
    z=d*.5*v*(1.-.069*abs(u)**10)
    tuck=.0041*np.sin(u*19.+v*29.)*s**7+.00282*np.cos(17.*u+11.*v)*s**4
    if pillow:
        y=h*(.332+.53*np.sqrt(np.maximum(.0,1.-u*u))*np.sqrt(np.maximum(.0,1.-v*v)))
        y+=tuck-.025*np.exp(-4.3*(u*u+v*v))+.0091*np.sin(u*7.+v*5.)*s**3
    else:
        y=h*(1.-.254*s**10-.174*np.exp(-3.2*(u*u+v*v)))+tuck
    p=np.stack((x,y,z),-1)
    with m.at(c, rot):
        m.patch(p,mat,flip=True)
        q=np.vstack((p[0],p[1:,-1],p[-1,-2::-1],p[-2::-1,0]))
        bottom=q*[.97,.0,.974]+[.0,.008,.0]
        middle=q*[1.016,.587,1.016]
        m.patch([q,middle,bottom],shade(mat,.936))
        m.tube(q,.0031,shade(mat,.811),8,False)
        if pillow:
            m.tube(middle,.0024,shade(mat,.79),6,False)
        else:
            m.tube(bottom,.003,shade(mat,.777),6,False)


def sheet(m):
    # The long left flap folds over the rolled mattress edge. Material
    # coordinates are measured on the flat pattern, before the turn.
    us=np.linspace(-.641,.409,52)
    vs=np.array(sorted(set(np.round(np.r_[np.linspace(-.537,.601,43),.624,.644,.661,.672,.69,.721,.752,.781,.794],5))))
    u,v=np.meshgrid(us,vs)
    side=abs(u)
    theta=np.clip((side-.293)/.057,.0,pi*.5)
    drop=np.maximum(.0,side-.293-.057*pi*.5)
    w1=.016*np.sin(10.27*v+6.*u+.6*np.sin(v*10.56))
    w2=.0079*np.sin(v*29.31+u*5.407+2.108*np.sin(u*7.))
    w3=.0039*np.cos(v*43.62-u*18.36+.63*np.sin(v*8.01))
    wrinkles=w1+w2+w3
    corner=1.-ease(-.135,.19,v-.07*u)
    deep=ease(.0,.207,drop)
    y=.89-.057*(1.-np.cos(theta))-drop-.026*np.exp(-4.13*(u*u+v*v))
    y+=np.cos(theta)*wrinkles*(.83-.48*ease(.24,.34,side))+deep*(.049*corner+.017*np.sin(11.*v+3.*u))
    y+=.0051*np.sin(24.*u+3.46*v)*np.sin(17.*v+u)
    y+=.013*np.sin(u*24.3+3.*v)*ease(.659,.794,v)
    # Keep the cloth against the mattress and outside the enamel frame.
    # Once clear of the lower edge the folds can fall back underneath it.
    edge=.016*ease(.84,.775,y)*ease(.628,.681,y)
    loose=ease(.686,.623,y)
    x=np.sign(u)*(np.minimum(side,.293)+.057*np.sin(theta)+edge)
    x+=np.sin(theta)*wrinkles*(.139+.77*loose)+loose*.009*np.cos(v*19.)
    z=v+.024*np.sin(u*8.6+2.7*v)+.023*u-.037*deep*corner
    p=np.stack((x,y,z),-1)
    dv,du=np.gradient(p,axis=(0,1))
    n=unit(np.cross(dv,du))
    st=np.stack((u,v),-1)
    # Continuous normals across both old blue laundry stripes.
    cuts=[0,int(np.searchsorted(vs,.624)),int(np.searchsorted(vs,.644)),
          int(np.searchsorted(vs,.661)),int(np.searchsorted(vs,.672)),len(vs)-1]
    stripe=(CLOTH,'596d6a')
    for a,b,mat in zip(cuts,cuts[1:],[LINEN,stripe,LINEN,stripe,LINEN]):
        section=slice(a,b+1)
        m.patch(p[section],mat,normals=n[section],uv=st[section],seed=(.0,.0))
    inside=p-.0026*n
    m.patch(inside,shade(LINEN,.692),normals=-n,uv=st)
    for hem in (p[0],p[-1],p[:,0],p[:,-1]):
        m.tube(hem,.0023,shade(LINEN,.726),6,False)


def gurney(m):
    frame_white=(PAINT,'a2aaa0')
    # Castors, side rails and crossed connecting rods. Fold one safety
    # guard below the draped side and leave the other upright.
    for sign in (-1,1):
        for sd in (-1,1):
            wheel(m,(.306*sign,0.,.832*sd),-27.*sign+16.*sd,.069,frame_white)
            m.box((.306*sign,.214,.832*sd),(.062,.075,.119),frame_white,.007)
            m.box((.331*sign,.716,.854*sd),(.063,.081,.099),frame_white,.007)
        m.box((.306*sign,.234,.0),(.055,.058,1.824),frame_white,.007)
        m.box((.335*sign,.722,.0),(.044,.067,1.871),frame_white,.0051)
        for sd in (-1,1):
            x=.267*sign+sd*.016
            m.bar((x,.252,.708*sd),(x,.692,-.697*sd),(.056,.026),frame_white,.004,X)
            for y,z in ((.259,.684*sd),(.688,-.687*sd)):
                m.cyl((x,y,z),X,.046,.054,shade(frame_white,.899),18,b=.003)
                m.bolt((x+.028*sign,y,z),X*sign,.012,DULL,slot=False)
        m.cyl((.269*sign,.475,.0),X,.053,.085,STEEL,18,b=.004)
        m.bolt((.315*sign,.475,.0),X*sign,.017,IRON,.011,slot=False)
        m.rod((-.303,.23,.77*sign),(.303,.23,.77*sign),.0245,GREEN)
        m.rod((-.329,.703,.77*sign),(.329,.703,.77*sign),.019,STEEL)
        # One loop at the foot is lower, giving a clear view over the mattress.
        end_z=.982*sign
        top=1.052 if sign<0 else .981
        path=[(-.331,.697,sign*.877),(-.331,.74,end_z),(-.331,top,end_z),
              (.331,top,end_z),(.331,.74,end_z),(.331,.697,sign*.877)]
        m.tube(fillet(path,.07,6),.0175,CHROME,14)
        m.cyl((.0,top,end_z),X,.02,.307,frame_white,16,.003)
        for side in (-1,1):
            m.box((side*.337,.712,sign*.954),(.068,.063,.126),TYRE,.014)
            m.bolt((side*.371,.709,sign*.941),X*side,.0074)
        m.rod((-.31,.788,end_z),(.31,.788,end_z),.0118,DULL)
        m.bolt((.0,.679,sign*.84),Z*sign,.0099,DULL,slot=False)
    m.box((0.,.742,.0),(.659,.028,1.824),GREEN_DARK,.008)
    for x in (-.189,.189):
        m.rod((x,.233,-.776),(x,.233,.776),.012,STEEL)
    # Lift cylinder, linkage, brake lever and a loop of its black hydraulic line.
    m.rod((.0,.251,.562),(.0,.413,-.019),.044,GREEN,18,.0031)
    m.rod((.0,.413,-.019),(.0,.492,-.322),.021,CHROME,14)
    m.cyl((0.,.481,-.315),X,.023,.55,STEEL,12)
    m.rod((-.212,.251,.581),(-.229,.137,.897),.011,DULL)
    m.box((-.229,.137,.89),(.13,.027,.077),TYRE,.006,rx(16))
    m.tube(spline([(-.03,.256,.571),(-.14,.186,.611),(-.254,.166,.516),
                   (-.272,.22,.346),(-.292,.298,.188),(-.293,.422,.06)],23),.0067,CORD,8)
    for side in (-1,1):
        x=side*.371
        low=.71 if side==1 else .27
        high=.998 if side==1 else .46
        z1,z2=-.534,.494
        m.tube(fillet([(x,low,z1),(x,high,z1),(x,high,z2),(x,low,z2)],.071,5),.0129,CHROME,12)
        m.rod((x,.5*(low+high),z1),(x,.5*(low+high),z2),.0095,STEEL)
        for z in (z1,z2):
            m.bar((side*(.33 if side==1 else .308),low,z),(x,low,z),(.047,.036),GREEN,.004)
            m.bolt((.377*side,low,z),X*side,.009,DULL,slot=False)
    bolster(m,(.0,.752,0.),.669,1.844,.095,BOTTLE)
    bolster(m,(.015,.843,-.674),.556,.392,.161,LINEN,ry(-5.3),pillow=True)
    sheet(m)
    plate(m,(.0,.84,.985),(.191,.069),'cross',rim=STEEL)
    for sign in (-1,1):
        m.box((.078*sign,.824,.98),(.015,.083,.012),STEEL,.0017)


def tap(m,c,red):
    with m.at(c):
        m.turn((0.,0.,0.),Y,[(0.,.028),(.009,.028),(.014,.019),(.046,.016),
                            (.05,.023),(.059,.023),(.062,.014),(.079,.014)],CHROME,18)
        m.cyl((.0,.075,.0),Y,.017,.024,DULL,6)
        for ang in (18,108):
            axis=ry(ang)@X
            m.cyl((.0,.095,.0),axis,.0076,.083,CHROME,12,b=.002)
            for side in (-1,1):
                m.sphere([0.,.095,0.]+axis*.045*side,.011,STEEL,10,5)
        m.cyl((0.,.103,0.),Y,.018,.02,CHROME,16,.004)
        m.cyl((0.,.113,0.),Y,.013,.003,STOP if red else (RESIN,'406087'),14)


def bowl(m):
    # Rounded rectangular slab flows into an oval basin, then curves back
    # underneath the rim. The central strainer stays genuinely recessed.
    n=64
    angle=np.linspace(.0,2.*pi,n+1)
    rows=[]
    for w,d,y,z,k in [
            (.036,.036,.666,.038,1.),(.064,.046,.671,.038,1.),
            (.172,.101,.686,.04,.875),(.227,.129,.711,.044,.871),
            (.261,.153,.755,.046,.831),(.279,.171,.806,.036,.777),
            (.286,.177,.849,.026,.713),(.291,.182,.864,.026,.691),
            (.304,.193,.872,.026,.644),(.321,.207,.873,.024,.549),
            (.352,.266,.87,.0,.351),(.366,.273,.866,.0,.277),
            (.37,.275,.855,.0,.233),(.368,.271,.813,.0,.25),
            (.36,.264,.794,.0,.326),(.334,.251,.789,.0,.426),
            (.318,.214,.785,.0,.466),(.295,.204,.746,.019,.648),
            (.251,.165,.687,.027,.812),(.19,.132,.649,.037,.877),
            (.086,.067,.626,.04,.977),(.037,.037,.622,.038,1.)]:
        cx=np.sign(np.cos(angle))*abs(np.cos(angle))**k
        cz=np.sign(np.sin(angle))*abs(np.sin(angle))**k
        cx[np.abs(np.cos(angle))<1e-8]=0.
        cz[np.abs(np.sin(angle))<1e-8]=0.
        rows.append(np.stack((cx*w,np.full_like(angle,y),cz*d+z),1))
    p=np.array(rows)
    dv=np.gradient(p,axis=0)
    du=np.roll(p,-1,axis=1)-np.roll(p,1,axis=1)
    du[:,0]=du[:,-1]=p[:,1]-p[:,-2]
    # At the drain a positive Z ring tangent crossed with the outward
    # radial derivative gives the top-facing normal.
    normals=unit(np.cross(du,dv))
    m.patch(p,PORCELAIN,normals=normals)
    m.cyl((0.,.665,.038),Y,.039,.006,STEEL,28,b=.0015)
    m.ring((0.,.667,.038),Y,.032,.0023,CHROME,20,6)
    m.cyl((0.,.669,.038),Y,.028,.002,IRON,22)
    for i in range(8):
        x,z=arc(2*pi*i/8,.0174)
        m.cyl((x,.671,.038+z),Y,.0046,.0023,HOLE,10)
    m.bolt((0.,.671,.038),Y,.0066,DULL,.002,washer=False)


def sink(m):
    bowl(m)
    # Legs and rear angle anchors transfer load to the concrete.
    for sign in (-1,1):
        x=.297*sign
        feet(m,x,.162,radius=.027,height=.025)
        m.cyl((x,.413,.162),Y,.017,.752,CREAM,14)
        m.cyl((x,.785,.162),Y,.028,.043,GREEN_DARK,14,b=.003)
        m.bar((x,.747,.161),(x,.747,-.227),(.041,.032),DULL,.003)
        m.bar((x,.758,.082),(x,.496,-.189),(.031,.024),GREEN_DARK,.003,X)
        m.bar((x,.747,-.219),(x,.472,-.219),(.044,.025),GREEN,.002)
        for y in (.491,.68):
            m.bolt((x,y,-.204),Z,.0092,STEEL,slot=False)
        m.rod((x,.471,-.217),(x,.471,.162),.012,STEEL)
        # Old copper feeds rise behind the bowl.
        m.tube(fillet([(.151*sign,.097,-.266),(.151*sign,.097,-.194),
                       (.151*sign,.839,-.194)],.035),.0097,COPPER,10)
        m.cyl((.151*sign,.102,-.26),Z,.028,.014,STEEL,14)
        m.cyl((.151*sign,.557,-.194),Y,.018,.035,BRONZE,6)
        m.cyl((.151*sign,.553,-.164),Z,.019,.031,STEEL,12)
        m.cyl((.151*sign,.553,-.144),Z,.024,.01,CHAR,14,b=.002)
        tap(m,(.151*sign,.865,-.196),sign<0)
    m.box((0.,.924,-.254),(.714,.195,.031),PORCELAIN,.012)
    m.cyl((0.,.889,-.197),Y,.031,.053,CHROME,22,.0024)
    spout=[(0.,.896,-.197),(0.,1.053,-.197),(0.,1.106,-.173),
           (0.,1.106,-.078),(0.,1.09,-.028),(0.,1.026,-.012)]
    m.tube(spline(spout,27),.0141,CHROME,16)
    m.cyl((0.,1.026,-.012),Y,.019,.027,DULL,14,b=.003)
    m.cyl((0.,1.012,-.012),Y,.014,.003,HOLE,14)
    m.cyl((.0,.815,-.142),Z,.023,.009,DULL,16)
    m.cyl((.0,.815,-.136),Z,.0165,.0029,HOLE,14)
    # Bottle trap and removable nut below the bowl.
    m.cyl((0.,.568,.038),Y,.024,.135,DULL,18)
    m.turn((0.,.443,.038),Y,[(-.052,.035),(-.047,.042),(.038,.042),(.061,.035),(.064,.028)],STEEL,20)
    m.cyl((0.,.506,.038),Y,.033,.024,BRONZE,8)
    m.cyl((0.,.618,.038),Y,.039,.026,STEEL,10)
    m.cyl((0.,.461,-.119),Z,.022,.277,DULL,16)
    m.cyl((0.,.461,-.258),Z,.054,.021,DULL,20,b=.003)
    m.box((-.257,.879,-.181),(.111,.022,.072),shade(PORCELAIN,.853),.007)
    m.box((-.257,.899,-.182),(.091,.027,.056),(RESIN,'ad9160'),.011,ry(-5))
    # A stained cotton hand towel lies across the edge of the side support.
    with m.at((.31,.0,.0),ry(90)):
        bedding(m,.478,.014,.222,.284,shade(LINEN,.913))
def curtain(m,positions,slide,seed):
    """Hang a damp cotton screen from uneven clip positions along a level rail."""
    end=len(positions)-1
    t=np.linspace(.0,end,8*end+1)
    rows=np.r_[.0,.009,.017,np.linspace(.034,.798,17),
               .824,.841,.849,.855,.863,.887,.914,.941,.958,.972,.985,.99,1.]
    u,v=np.meshgrid(t,rows)
    along=u/end
    r=along if slide<0. else 1.-along
    shift=slide*v**1.83*(.18+.82*r**3)
    x=np.interp(u,np.arange(end+1),positions)+shift
    x+=.011*np.sin(5.1*v+.96*u+seed)*v+.007*np.sin(9.*v+3.1*along+seed)*np.sin(pi*v)
    z=.036*np.sin(2*pi*u+.72*np.sin(v*4.6+.95*u)*v)
    z+=.011*np.sin(3.43*pi*u+seed+v*9.)*v
    z*=.74+.32*np.cos(along*6.13+seed)+.16*v
    z+=.031*np.sin(6.7*along+v*4.47+seed)*v+.011*(1.-np.cos(2*pi*u))
    hem=.205+.091*r**6+.027*np.sin(12.05*along+seed)+.012*np.cos(17.3*along)
    y=(1.735-.013*np.sin(pi*u)**2)*(1.-v)+hem*v
    y+=.016*np.sin(3.*along+v*8.)*np.sin(pi*v)
    p=np.stack((x,y,z),-1)
    dv,du=np.gradient(p,axis=(0,1))
    n=unit(np.cross(dv,du))
    st=np.stack((u*.129,-v*1.561),-1)
    grit=.081*np.cos(3.2*u+seed)+.038*np.sin(13.*u+4.4*v)+.053*np.cos(9.*v+1.55*u)
    muddy=ease(.53+grit,.219+grit,y)
    tide=np.exp(-((y-.314-grit)/.037)**2)
    bands=.426*ease(.841,.849,v)*ease(.863,.855,v)
    hemline=.167*ease(.98,.992,v)+.153*ease(.018,.006,v)
    tint=np.ones_like(p)-muddy[...,None]*[.197,.248,.291]-tide[...,None]*[.116,.162,.178]
    tint-=bands[...,None]*[1.07,.59,.56]+hemline[...,None]*[.99,.92,.78]
    tint*=1.-.093*(.5+.5*np.cos(3.7*along[...,None]+seed))
    # A coarse triangle cutting across a pleat can face away from all three
    # of its smooth normals. Decimate along the drop and keep each fold intact.
    grid=np.arange(u.size).reshape(u.shape)
    lods=[grid_index(grid[keep]) for keep in (
        [0,2,4,7,10,13,16,19,21,23,24,26,28,30,32],
        [0,5,11,17,21,23,24,28,32])]
    for side in (-1,1):
        m.patch(p+n*.00096*side,(CLOTH,'b6b49e'),normals=n*side,uv=st,
                seed=(seed,seed),tint=tint,damp=1.-.152*tide-.214*muddy,lods=lods)
    for hem in (p[0],p[-1],p[:,0],p[:,-1]):
        m.tube(hem,.0023,CANVAS,6,False)
    for i,x in enumerate(positions):
        m.ring((x,1.774,.0),X,.036,.0037,DULL,16,6)
        m.box((x,1.731,.0),(.022,.035,.005),CANVAS,.001)
        with m.detail(1):
            m.cyl((x,1.72,.0037),Z,.0068,.004,BRONZE,10)
            m.cyl((x,1.72,.0056),Z,.0032,.002,HOLE,8)
def screen(m):
    frame_white=(PAINT,'a8afa1')
    for s in (-1,1):
        x=.782*s
        for sign in (-1,1):
            z=.183*sign
            wheel(m,(x,.0,z),s*32.+sign*41.,.047,frame_white)
            m.bar((x,.123,.143*sign),(x,.308,.0),(.018,.021),DULL,.002,X)
        m.cyl((x,.126,.0),Z,.022,.442,frame_white,16,.0036)
        for z in (-.216,.216):
            m.cyl((x,.126,z),Z,.024,.021,TYRE,12,.003)
        m.cyl((x,.204,.0),Y,.026,.153,frame_white,14,.002)
        m.cyl((x,1.609,.0),Y,.021,.036,STEEL,14,.003)
        m.cyl((x,.281,.0),Y,.028,.026,STEEL,14,.003)
        m.bolt((x,.217,.024),Z,.008,IRON,.007)
    guide=[(-.782,.216,.0),(-.782,1.798,.0),(.782,1.798,.0),(.782,.216,.0)]
    m.tube(fillet(guide,.065,7),.0158,frame_white,14)
    m.tube(fillet([(-.782,.339,.0),(-.782,.339,-.112),(.782,.339,-.112),(.782,.339,.0)],.048),
           .0111,STEEL,12)
    curtain(m,[-.718,-.627,-.516,-.396,-.274,-.16,-.052,.049,.142,.216],-.076,1.7)
    curtain(m,[.357,.428,.504,.558,.623,.668,.723],.062,3.8)
def infusion_bottle(m,x):
    glass=(GLASS,'ffffff')
    saline=(GLAZE,'aead86')
    # Inverted, partly drained bottle. A narrow wire cage supports its shoulder.
    with m.at((x,1.635,.0)):
        profile=[(.0,.017),(.016,.017),(.019,.013),(.033,.014),(.044,.018),
                 (.054,.032),(.062,.04),(.073,.043),(.179,.043),(.188,.041),
                 (.194,.036),(.196,.031),(.192,.024),(.191,.011)]
        m.turn((.0,.0,.0),Y,profile,glass,24,smooth=True)
        m.turn((.0,.0,.0),Y,[(.008,.011),(.034,.011),(.046,.016),(.057,.031),
               (.065,.037),(.076,.039),(.125,.039),(.128,.037),(.126,.03)],
               saline,22,smooth=True)
        m.cyl((.0,.007,.0),Y,.0182,.018,DULL,18,.002)
        m.cyl((.0,-.002,.0),Y,.011,.008,TYRE,14)
        for y in (.072,.168):
            m.ring((.0,y,.0),Y,.044,.0021,STEEL,22,6)
        for side in (-1,1):
            m.rod((side*.044,.069,.0),(side*.044,.171,.0),.0022,DULL,7)
        sling=[(-.044,.166,.0),(-.044,.203,.0),(.0,.255,.0),(.044,.203,.0),(.044,.166,.0)]
        m.tube(fillet(sling,.016),.0025,STEEL,8,False)
        u,v,w,h=m.regions['tonic']
        a=np.linspace(-.371*pi,.337*pi,16)
        p=np.array([np.stack((np.sin(a)*.0438,a*.0+y,np.cos(a)*.0438),1) for y in (.086,.145)])
        m.patch(p,(PLATE,'ffffff'),uv=np.stack(np.meshgrid(np.linspace(u,u+w,len(a)),[v+h,v]),-1))
        m.cyl((.0,-.018,.0),Y,.0041,.029,STEEL,10)
        m.cyl((.0,-.034,.0),Y,.0096,.017,CREAM,12,.002)
        m.turn((.0,-.104,.0),Y,[(.0,.0045),(.011,.011),(.016,.012),(.065,.012),(.075,.008)],
               glass,14,smooth=True)
        m.turn((.0,-.102,.0),Y,[(.0,.004),(.012,.0095),(.026,.01)],saline,14)
        m.sphere((.0,-.055,.0),.0042,saline,10,5)
        m.cyl((.0,-.109,.0),Y,.007,.017,(RESIN,'c1ae81'),12,.0014)


def iv(m):
    frame_white=(PAINT,'a7afa6')
    for i in range(5):
        with m.at((.0,.0,.0),ry(i*72.+18.)):
            wheel(m,(.0,.0,.207),14.+13.*i,.032,frame_white)
            m.bar((.0,.126,.024),(.0,.096,.206),(.039,.024),frame_white,.005)
            m.cyl((.0,.093,.207),Y,.018,.024,DULL,12,.003)
            m.bolt((.0,.108,.207),Y,.006,DULL,.005)
    m.turn((.0,.087,.0),Y,[(.0,.044),(.009,.058),(.046,.054),(.071,.032),
            (.097,.028),(.105,.022)],GREEN_DARK,20)
    m.cyl((.0,.548,.0),Y,.018,.786,frame_white,16)
    m.cyl((.0,.214,.0),Y,.0198,.042,DULL,14,.002)
    m.cyl((.0,1.436,.0),Y,.0098,1.062,CHROME,14)
    m.turn((.0,.902,.0),Y,[(.0,.019),(.007,.026),(.056,.026),(.077,.021),
             (.089,.017)],GREEN_DARK,16)
    for y in (.916,.953):
        m.cyl((.0,y,.0),Y,.0268,.004,DULL,14)
    m.cyl((.0,.935,.032),Z,.0068,.035,STEEL,10)
    dial(m,(.0,.935,.044),.015,36)
    m.cyl((.0,1.952,.0),Y,.018,.058,GREEN_DARK,14,.004)
    # Returned pair of hooks. The free hook exposes the bent steel stock.
    for sign in (-1,1):
        p=[(.0,1.946,.0),(.116*sign,1.946,.0),(.128*sign,1.883,.0),
           (.18*sign,1.883,.0),(.19*sign,1.943,.0)]
        m.tube(fillet(p,.023,5),.0048,CHROME,10)
        m.sphere(p[-1],.008,STEEL,10,6)
    infusion_bottle(m,-.151)
    # A thin, aged silicone return descends under gravity and clips to the pole.
    tube=[(-.151,1.523,.0),(-.153,1.394,.0),(-.129,1.229,.029),(-.151,.948,.047),
          (-.148,.613,.063),(-.084,.421,.104),(.049,.357,.087),(.147,.542,.065),
          (.138,.747,.048),(.057,.851,.014),(.034,.852,.0)]
    m.tube(spline(tube,76),.0037,(RESIN,'afaa8c'),8)
    m.cyl((.021,.852,.0),X,.009,.056,GREEN_DARK,10)
    m.box((.0,.852,.0),(.043,.029,.039),TYRE,.005)
    with m.at((-.13,1.214,.03),rz(-4.)):
        m.box((.0,.0,.0),(.016,.051,.014),(RESIN,'ada588'),.0026)
        m.cyl((.0,.008,.009),Z,.006,.008,BLUE,10)
