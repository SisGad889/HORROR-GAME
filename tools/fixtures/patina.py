"""Procedural oxide, timber, textile and printed instrument sheets. No photographs."""
from pathlib import Path
from math import cos,sin,pi
import json
import cv2
import numpy as np
from PIL import Image,ImageDraw,ImageFont
from scipy.ndimage import gaussian_filter, map_coordinates
from forms import WORK

N = 1024
rng = np.random.default_rng(74631)
y,x = np.indices((N,N),dtype='f')


def normalize(a):
    return (a-a.mean())/max(1e-8,a.std())


def tile(w, h=None):
    """Cubic interpolation on a torus, including the first derivative at the seam."""
    h = w if h is None else h
    grid = rng.normal(size=(h,w)).astype('f')
    return normalize(map_coordinates(grid,[y*h/N,x*w/N],order=3,mode='grid-wrap'))


def fbm(w, h=None, rate=.59, octaves=6):
    h = w if h is None else h
    return normalize(sum(tile(w*2**i,h*2**i)*rate**i for i in range(octaves)))


def smooth(t, r):
    return gaussian_filter(t,r,mode='wrap')


def save(name, *channels):
    data = np.uint8(np.round(np.clip(np.stack(channels,-1),0.,1.)*255))
    Image.fromarray(data).save(WORK/(name+'.png'))


def wear():
    cloud = fbm(4,4,.63)
    pit = fbm(33,38,.68,5)
    flake = fbm(17,21,.78,6)
    grain = tile(571)
    runoff = fbm(109,5,.65,4)
    salt = fbm(6,5,.72)
    scratches = np.zeros((N,N),np.float32)
    # Clusters of short parallel scrapes with chipped, interrupted edges.
    for i in range(430):
        u,v = rng.uniform(-35,N+35,2)
        angle = rng.uniform(-pi,pi)
        dx,dy = cos(angle),sin(angle)
        for j in range(rng.integers(1,6)):
            u += dy*rng.uniform(-9,6)
            v -= dx*rng.uniform(-9,6)
            length = rng.lognormal(2.84,.85)
            points = np.column_stack((u+dx*np.linspace(0,length,6),v+dy*np.linspace(0,length,6)))
            points += rng.normal(0,.63,(6,2))
            cv2.polylines(scratches,[np.int32(points)],False,float(rng.uniform(.25,1.)),thickness=1 if i%7 else 2)
    scratches = smooth(scratches,.42)*np.clip(.76+.28*cloud+.34*grain,.0,1.)
    damage = .426+.096*cloud+.113*flake+.058*pit+.051*grain+.421*scratches
    bloom = .53+.132*salt+.074*runoff+.059*grain+.048*pit
    grime = .413+.113*runoff+.114*tile(49,4)+.065*pit+.077*cloud
    oxide = .47+.179*pit+.079*salt+.073*flake+.058*grain
    save('oxide',damage,bloom,grime,oxide)
    texture = grain*.058+pit*.077+flake*.087+cloud*.114
    height = texture - np.clip((damage-.651)*6.,0.,1.)*.358 - .48*scratches
    dx = (np.roll(height,1,1)-np.roll(height,-1,1))*.42
    dy = (np.roll(height,-1,0)-np.roll(height,1,0))*.42
    # Long grain, fibres and annual rings in the plank's own longitudinal direction.
    kink = fbm(8,12,.54)
    band = tile(5,55)
    drift = .042*tile(3)+.014*kink+.009*band
    long = y/N+drift
    ring = np.sin(2*pi*(long*34.+.114*band))
    grain_wood = .5+.119*band+.087*ring+.088*tile(12,338)+.085*tile(19,497)+grain*.039
    weave = .5+.19*np.sin(x*pi/2)*np.cos(y*pi/2)+.087*tile(372)+.069*grain
    save('relief',.5+dx,.5+dy,grain_wood,weave)


FONTS = Path('/usr/share/fonts/TTF')
ATLAS = Image.new('RGB',(1536,1536),'#635f50')
boxes = {}
cursor = [8,8,0]


def face(px, narrow=True):
    path = 'DejaVuSansCondensed-Bold.ttf' if narrow else 'DejaVuSansMono-Bold.ttf'
    return ImageFont.truetype(str(FONTS/path),max(6,int(px)))


def store(key, image):
    w,h = image.size
    if cursor[0]+w+8>ATLAS.width:
        cursor[0]=8
        cursor[1]+=cursor[2]+12
        cursor[2]=0
    u,v = cursor[:2]
    assert v+h+8<ATLAS.height, (key, cursor)
    data = np.asarray(image).astype('f')
    age = rng.normal(0.,3.8,(h,w)) + cv2.resize(rng.normal(0.,6.,(6,12)),(w,h))
    salt = rng.uniform(0.,1.,(h,w))>.993
    data = np.clip(data+age[...,None],0.,255.)
    data[salt] *= .58
    out = Image.fromarray(np.uint8(data))
    ATLAS.paste(out,(u,v))
    boxes[key] = [(u+1)/ATLAS.width,(v+1)/ATLAS.height,(w-2)/ATLAS.width,(h-2)/ATLAS.height]
    cursor[0]+=w+12
    cursor[2]=max(cursor[2],h)


def meter(key,unit,maxval,red=.81):
    size = 252
    image=Image.new('RGB',(size,size),'#d0c8ab')
    d = ImageDraw.Draw(image)
    def xy(angle,r):
        angle = angle*pi/180
        return (126+cos(angle)*r,126+sin(angle)*r)
    d.ellipse((6,6,246,246),outline='#605a46',width=2)
    d.arc((25,25,227,227),138,402,fill='#554637',width=2)
    d.arc((21,21,231,231),138+264*red,402,fill='#832b1e',width=7)
    for i in range(51):
        a = 138.+264.*i/50.
        d.line((xy(a,98),xy(a,83 if i%5==0 else 90)),fill='#332f29',width=3 if not i%5 else 1)
        if i%10==0:
            s = format(maxval*i/50,'g').replace('.',',')
            d.text(xy(a,68),s,anchor='mm',font=face(17,False),fill='#352c20')
    d.text((126,96),unit,anchor='mm',font=face(24),fill='#432d23')
    d.text((126,174),'класс 1,5',anchor='mm',font=face(12),fill='#463e2f')
    d.text((126,195),'ВМЗ • 74',anchor='mm',font=face(10),fill='#4f4a3c')
    for u in (90,162):
        d.ellipse((u-5,145,u+5,155),fill='#776c59',outline='#393329')
        d.line((u-3,153,u+3,147),fill='#392e20',width=2)
    store(key,image)


def plaque(key,title,subtitle='',fg='#ddd2b1',bg='#3a423b',size=(228,79),stripe=False):
    w,h = size
    image = Image.new('RGB',size,bg)
    d=ImageDraw.Draw(image)
    d.rounded_rectangle((4,4,w-5,h-5),radius=6,outline=fg,width=2)
    if stripe:
        for i in range(18,w-19,25):
            d.polygon([(i,10),(i+11,10),(i+4,21),(i-7,21)],fill=fg)
    rows = (title,subtitle) if subtitle else (title,)
    for j,row in enumerate(rows):
        limit = h*(.51 if not subtitle else (.39 if j==0 else .222))
        s = min(limit,(w-24)/max(1.,face(40).getlength(row)/40.))
        y_ = (h*.5 if not subtitle else h*(.362 if not j else .75)) + (8 if stripe and j==0 else 0)
        d.text((w*.5,y_),row,font=face(s),anchor='mm',fill=fg)
    store(key,image)


def record(key, header):
    image = Image.new('RGB',(240,324),'#bdb499')
    d = ImageDraw.Draw(image)
    d.text((120,26),header,font=face(18),anchor='mm',fill='#363630')
    d.text((120,45),'ЛИСТ  07       2-я смена',font=face(11,False),anchor='mm',fill='#49392c')
    d.rectangle((15,65,224,274),outline='#57574c',width=2)
    for x_ in (42,132,174):
        d.line((x_,65,x_,274),fill='#686859')
    for i in range(13):
        y_=65+16*i
        d.line((15,y_,224,y_),fill='#565957')
        d.text((19,y_+3),str(i+1).zfill(2),font=face(10,False),fill='#383632')
        for s,e in ((47,123),(137,168),(181,215)):
            if rng.random()<.23:continue
            u=np.linspace(s,rng.uniform(s+12,e),rng.integers(9,24))
            v=y_+10+np.clip(rng.normal(0,2.1,len(u)),-7.,6.)
            d.line(list(zip(u,v)),fill='#384446',width=1)
    d.ellipse((153,248,213,308),outline='#744535',width=2)
    d.ellipse((160,255,206,301),outline='#744535')
    d.text((183,279),'ОТК',font=face(15),anchor='mm',fill='#73402c')
    store(key,image)


def tuning_scale():
    image = Image.new('RGB',(456,89),'#38372e')
    d=ImageDraw.Draw(image)
    d.rounded_rectangle((4,4,451,84),radius=6,outline='#b8aa85',width=2)
    d.line((19,51,437,51),fill='#c1b292',width=2)
    for i in range(81):
        x=25+i*5.075
        d.line((x,51,x,34 if i%5==0 else 44),fill='#d5ccab',width=2 if i%5==0 else 1)
        if i%10==0:
            d.text((x,22),str(i//10+1),font=face(18,False),anchor='mm',fill='#dbd9bc')
    d.text((227,66),'К А Н А Л',font=face(15),anchor='mm',fill='#c89d6a')
    store('tuning',image)


def lettering():
    meter('pressure','МПа',2.5)
    meter('volt','В',500)
    meter('amp','А',150,.76)
    meter('water','м',10,.67)
    meter('temp','°С',100,.83)
    for i in [17,18,19,23,24,25]:
        plaque(str(i),f'{i:03d}',fg='#2d3130',bg='#c3b9a2',size=(144,66))
    for a,b,c in [
        ('pump','НАСОС ЦН-3','№ 02248   •   1984'),
        ('electric','АД-72','380 В    50 Гц    22 кВт'),
        ('vent','ПРОВЕТРИТЬ','ПОСЛЕ СМЕНЫ'),
        ('gas','СБРОС ДАВЛЕНИЯ','ПРИ ОСТАНОВКЕ'),
        ('console','ОТЛИВНАЯ','ПУЛЬТ   Д-2'),
        ('radio','ЛИНИЯ  02','ДИСПЕТЧЕР'),
        ('archive','ТЕХНИЧЕСКИЙ','АРХИВ   № 6'),
        ('log','ЖУРНАЛ  № 3','ПРИЁМ СМЕН'),
        ('locker','СМЕНА Б','МЕХАНИК'),
        ('desk','ИНВ. 0364','ЦЕХ  2'),
        ('supply','ЗАПАСНЫЕ','ПРОКЛАДКИ'),
        ('toolkit','ТЕХОСМОТР','ОТДЕЛ  2'),
    ]: plaque(a,b,c)
    for a,b in [('off','СТОП'),('auto','АВТ.'),('light','СВЕТ'),('a1','НАСОС  1'),('a2','НАСОС  2'),
                ('a3','НАСОС  3'),('a4','РЕЗЕРВ'),('freq','ЧАСТОТА'),('volume','ГРОМК.')]:
        plaque(a,b,fg='#322d23',bg='#bcb79f',size=(153,51))
    plaque('danger','380 В','НЕ ВКЛЮЧАТЬ',bg='#783328',stripe=True)
    plaque('stop','СТОП',bg='#733228',size=(154,62))
    plaque('cross','МЕДЧАСТЬ','САН. ОБРАБОТКА',fg='#7d2821',bg='#bab8a1')
    plaque('hot','ОСТОРОЖНО','ГОРЯЧАЯ ВОДА',bg='#7e3625',stripe=True)
    plaque('tonic','РАСТВОР','НАТРИЙ  0,9%',fg='#334436',bg='#b8b39c',size=(144,96))
    plaque('carbon','СМАЗКА','ЦИАТИМ',bg='#4f6158',size=(136,93))
    plaque('mask','ОЧИСТИТЕЛЬ','2 л',fg='#432e1f',bg='#b78650',size=(144,98))
    plaque('fragile','↑     ВЕРХ     ↑','НЕ БРОСАТЬ',fg='#2f2c23',bg='#a98658')
    plaque('shelf','ЗИП  04','БРИГАДА  2',fg='#cabd90',bg='#475143')
    record('list','ВЕДОМОСТЬ')
    record('order','НАРЯД-ДОПУСК')
    # Keep the existing corrosion maps unchanged when adding instrument plates.
    wear_state=rng.bit_generator.state
    tuning_scale()
    for key,label in (('feed','ПОДАЧА'),('level','УРОВЕНЬ'),('mains','СЕТЬ'),('load','НАГРУЗКА')):
        plaque(key,label,fg='#322d23',bg='#bcb79f',size=(153,51))
    rng.bit_generator.state=wear_state
    ATLAS.save(WORK/'inscriptions.png')
    (WORK/'regions.json').write_text(json.dumps(boxes,indent=2)+'\n')


if __name__ == '__main__':
    lettering()
    wear()
