#!/usr/bin/env python3
"""Bake font coverage, flaked stencils, relief and upholstery masks for house/finish.
No image editing or downloaded artwork. The original patterns are built in metres.
"""
from pathlib import Path
import math
import random

import numpy as np
from PIL import Image, ImageDraw, ImageFont
from scipy.ndimage import gaussian_filter, map_coordinates

ROOT = Path(__file__).resolve().parents[2] / "level/house"
TYPE = Path("/usr/share/fonts/TTF")
rnd = random.Random(33127)
rng = np.random.default_rng(26)
P = math.pi
TAU = math.tau


def field(size, sigmas):
    result = np.zeros((size, size), np.float32)
    for sigma, power in sigmas:
        alias = max(1, int(sigma / 1.8))
        n = math.ceil(size / alias)
        f = gaussian_filter(rng.standard_normal((n,n),dtype=np.float32), sigma/alias, mode="wrap")
        y, x = np.indices(result.shape,dtype=np.float32) * (n/size)
        f = map_coordinates(f, [y,x], order=1, mode="grid-wrap")
        result += f * (power / np.std(f))
    return result


def plane(x):
    return Image.fromarray((np.clip(x,0,1)*255+.5).astype("uint8"))


def glyph(text, size, face="Roboto-Black.ttf"):
    font = ImageFont.truetype(str(TYPE/face), int(size[1]*1.8))
    l,t,r,b = font.getbbox(text)
    im = Image.new("L",(r-l,b-t))
    ImageDraw.Draw(im).text((-l,-t),text,font=font,fill=255)
    return im.resize(size,Image.Resampling.LANCZOS)


# Index is the texture cell used by the etched letters and notices.
LABELS=[
    "ПОДЪЕЗД № 3","ВЫХОД ВО ДВОР","ПРАЧЕЧНАЯ","ТЕПЛОВОЙ УЗЕЛ",
    "СУШИЛКА","ОБР. 3","СЛЕСАРНАЯ","НАПРЯЖЕНИЕ",
    "КЛАДОВАЯ","ПОСТ № 2","ПРОХОД","ОСТОРОЖНО",
    "ОБРАТКА","НЕ ВКЛЮЧАТЬ","№ 27","ЗАКРЫТЬ",
    "КОЛЛЕКТОР","НАПОР","ВХОД","НЕ СТУЧАТЬ",
    "ДЕЖУРНЫЙ","ЧЕРЕЗ ДВОР","МУСОР","СПУСК",
    "М-04","СЛИВ","НАСОСНАЯ","ОТКР.",
    "ПАР","К ВЕНТИЛЮ","1967","ДОМ № 12",
    "ПРИОТКРОЙ","ОБЩАЯ","СЕТЬ","КОНТОРА",
    "ОТКЛ.","НЕ ЗВОНИТЬ","РЕМОНТ","ДВОР",
    "СЧ. 00418","ИНСТРУМЕНТ","ЯЩИК","ГОСТ 74",
    "ПОЛОТЕНЦА","ПОЖАРНЫЙ","ЗАСОВ","ВЫХОД",
    "ДЕРНИ","ЗВОНОК","ВНИМАНИЕ","ЛИНИЯ 3",
    "ЗАЩЁЛКА","ОСТОРОЖНО • ПАР","ЗАПОРНЫЙ ВЕНТИЛЬ","УЗЕЛ  3-А",
    "СТОП","ЗДЕСЬ","ВХОД ЗАПРЕЩЁН","В РЕМОНТЕ",
    "БЕЛЬЕВАЯ","ГОРЯЧАЯ ВОДА","СЫРО","ЧЕРЕЗ СУШИЛКУ"]
SQUARE=["3","25","26","27","28","29","30","31","32"]


def hand():
    im=Image.new("L",(512,512))
    d=ImageDraw.Draw(im)
    d.polygon([(157,282),(141,237),(113,183),(127,167),(166,197),(188,157),(218,190),(239,134),
               (267,166),(285,116),(297,182),(345,118),(329,196),(309,239),(292,288),(261,315),(184,331)],220)
    for x,y,tx,ty,w in [(160,246,61,163,28),(178,202,165,73,23),(224,187,230,33,23),(267,181,300,42,21),(304,205,381,95,19)]:
        ux,uy=tx-x,ty-y
        for t in np.linspace(0,1,71):
            cx=x+t*ux+math.sin(t*5)*4
            cy=y+t*uy
            a=w*(1-.23*t+.07*math.sin(13*t))
            d.ellipse((cx-a,cy-a*1.14,cx+a,cy+a*1.14),int(215+32*math.cos(17*t)))
    for x,y,depth in [(166,280,191),(192,300,119),(231,306,95),(263,266,233),(282,281,93),(324,189,115),
                      (155,224,127),(176,258,64),(84,187,53),(314,147,197),(216,263,211),(142,243,156)]:
        width=rnd.uniform(1.34,6.6)
        for t in range(depth):
            k=x+math.sin(.039*t+depth)*1.14+math.sin(.083*t)*.46
            a=width*(.32+.68*math.exp(-t/34.))
            d.ellipse((k-a,y+t-1,k+a,y+t+1),rnd.randint(196,244))
        d.ellipse((k-width*.63,y+depth-3,k+width*.63,y+depth+4),253)
    for _ in range(280):
        x,y=rnd.gauss(228,92),rnd.gauss(216,88)
        a=rnd.random()**3*5
        d.ellipse((x-a,y-a,x+a,y+a),rnd.randint(104,245))
    return im


def notice(header,lines):
    im=Image.new("L",(512,512))
    d=ImageDraw.Draw(im)
    d.rectangle((19,15,493,494),outline=230,width=3)
    im.paste(glyph(header,(394,45)),(53,42))
    d.line((54,104,453,104),fill=201,width=4)
    for j,line in enumerate(lines):
        if line:
            im.paste(glyph(line,(min(390,15*len(line)),27),"DejaVuSerif.ttf"),(53,132+43*j))
    return im


def lettering():
    atlas=Image.new("L",(2048,4096))
    for i,word in enumerate(LABELS):
        tile=glyph(word,(488,102))
        atlas.paste(tile,(512*(i%4)+12,128*(i//4)+12))
    squares=[]
    for i,label in enumerate(SQUARE):
        stamp=Image.new("L",(512,512))
        s=(305,458) if i==0 else (421,359)
        stamp.paste(glyph(label,s),((512-s[0])//2,(512-s[1])//2))
        if i==0:
            pen=ImageDraw.Draw(stamp)
            for y in (142,352):pen.line((0,y,512,y),fill=0,width=11)
        squares.append(stamp)
    squares.append(hand())
    g=Image.new("L",(512,512))
    d=ImageDraw.Draw(g)
    d.polygon([(23,218),(321,218),(223,108),(302,103),(492,256),(302,409),(223,404),(321,294),(23,294)],254)
    squares.append(g)
    g=Image.new("L",(512,512))
    d=ImageDraw.Draw(g)
    for i in range(5):
        cx=115+i*74
        length=rnd.randint(257,403)
        y1=27+rnd.randrange(80)
        for j in range(length):
            f=j/length
            x=cx+22*math.sin(4*f+.48)-34*f+3*math.sin(22*f+i)
            w=(rnd.uniform(3.2,8.2)+i)*math.sin(P*f)**.46
            d.line((x-w,y1+j,x+w,y1+j),fill=rnd.randrange(165,256),width=1)
    squares.append(g)
    g=Image.new("L",(512,512))
    d=ImageDraw.Draw(g)
    for j in range(51):
        t=P*.72+P*1.56*j/50
        c,s=math.cos(t),math.sin(t)
        r=162 if j%5==0 else 189
        d.line((256+c*r,256+s*r,256+c*208,256+s*208),fill=255,width=6 if j%5==0 else 3)
        if j%5==0:
            im=glyph(str(j//5),(24,30))
            g.paste(im,(int(244+133*c),int(241+133*s)))
    g.paste(glyph("кгс/см²",(105,24)),(203,326))
    squares.append(g)
    squares.append(notice("ОБЪЯВЛЕНИЕ",["Жильцам третьего подъезда", "Горячая вода отключена.", "Авария в тепловом узле.", "", "Вентиль обратной линии", "за квартирой № 27.", "", "     Домоуправление"]))
    squares.append(notice("РАСПИСАНИЕ",["Прачечная открыта", "с 8 до 19 часов.", "Понедельник • 25 — 27","Вторник • 28 — 30","Среда • 31 — 32","","Посторонним не входить!","               ЖЭК № 8"]))
    squares.append(notice("ТОВАРИЩИ!",["Уходя, проверьте газ.", "Закрывайте дверь тихо.", "Осторожно с паром.", "", "Потяните за цепь,", "чтобы поднять решётку.", "", "      Мастер участка"]))
    for i,im in enumerate(squares):
        atlas.paste(im,(i%4*512,2048+i//4*512))
    atlas.save(ROOT/"Lettering.png",optimize=True)


def fabric():
    n=1024
    y,x=np.indices((n,n),dtype=np.float32)/n
    noise=field(n,[(.75,.11),(4,.12),(22,.16),(54,.12)])
    red,green=np.zeros_like(x),np.zeros_like(x)
    for i in range(3):
        for j in range(3):
            cx=(i+.52)/3+.021*math.sin(j*4.8)
            cy=(j+.45)/3+.027*math.cos(i*4.1)
            u,v=x-cx,y-cy
            for k in range(7):
                angle=TAU*k/7+.36*noise+math.sin(.8*i+j)*1.3
                r=.084+.037*math.cos(k*11)
                h=u*np.cos(angle)+v*np.sin(angle)-r
                l=v*np.cos(angle)-u*np.sin(angle)
                leaf=np.maximum(0,1-(h/.053)**2-(l/.027)**2)
                green=np.maximum(green,(leaf>.0)*(.62+.21*leaf+.14*np.cos(890*(h+abs(l)))+.18*noise))
            for k in range(3):
                u=x-cx-.073*math.sin(k*2.7)*k*.62
                v=y-cy-.053*math.cos(k*3.1)*k*.72
                a=np.arctan2(v,u)
                r=np.hypot(u,v)*(.92+.045*np.sin(7*a)+.08*noise)*(1+1.23*k)
                petals=.62+.43*np.sin(301*r+3*a+1.8*np.sin(7*a+85*r))+.23*noise
                red=np.maximum(red,(r<.078)*petals*np.minimum(1.,1.24-4*r))
    # Woven carpet and dark skirting. The last channel stores macro height
    # of the padded diamond door, for both normal and colour variation.
    u,v=x-.5,y-.5
    rim=np.maximum(abs(u),abs(v))
    center=abs(u)+abs(v)
    star=np.sin(TAU*8*np.arctan2(v,u)/P+8*np.sin(44*center))
    carpet=.13+.63*(np.abs(np.cos(8*P*center))>.82)+.12*star
    carpet=np.where(rim>.358,.25+.46*(np.cos(rim*P*80)>.0)+.16*np.cos((u+v)*178),carpet)
    diamond=np.abs(np.sin(TAU*(x+y))*np.sin(TAU*(x-y)))**.35
    mask=np.stack((red,green,np.clip(carpet+.134*noise,0,1),diamond),axis=-1)
    plane(mask).save(ROOT/"Weave.png")


if __name__=="__main__":
    ROOT.mkdir(exist_ok=True,parents=True)
    lettering()
    fabric()

