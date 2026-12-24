"""Print original industrial signage and the surveyed plant plan.
Run from the root with the project's asset Python environment."""
from functools import lru_cache
import json
from pathlib import Path
import numpy as np
from PIL import Image, ImageDraw, ImageFont
from scipy import ndimage

STAGE=Path('.work/ward')
STAGE.mkdir(exist_ok=True,parents=True)
rng=np.random.default_rng(55018)
OCHRE='#d9ad54'
WARM='#dfdbc4'
RED='#9e342b'
TEAL='#204942'
INK='#1d2829'
GOLD='#dfbb62'
PAINT='#e8e2c9'
items={}


@lru_cache(maxsize=64)
def font(height,weight=630):
    face=ImageFont.truetype('ui/fonts/Rubik.ttf',height)
    face.set_variation_by_axes([weight])
    return face


def text(im,xy,content,height,color=WARM,weight=630,anchor='lm',fit=None):
    f=font(height,weight)
    if fit is not None and f.getlength(content)>fit:
        f=font(int(height*fit/f.getlength(content)),weight)
    ImageDraw.Draw(im).text(xy,content,fill=color,font=f,anchor=anchor)


def pictogram(d,p,kind,r,color):
    x,y=p
    if kind=='cross':
        d.rectangle((x-r,y-r*.31,x+r,y+r*.31),fill=color)
        d.rectangle((x-r*.31,y-r,x+r*.31,y+r),fill=color)
    elif kind=='bolt':
        d.polygon([(x-.32*r,y-r),(x+.46*r,y-r),(x-.075*r,y-.14*r),
            (x+.578*r,y-.14*r),(x-.42*r,y+1.11*r),(x-.102*r,y+.132*r),
            (x-.72*r,y+.132*r)],fill=color)
    elif kind=='lift':
        d.rectangle((x-r,y-r,x+r,y+r),outline=color,width=max(1,int(r*.134)))
        for s in [-1,1]:
            q=x+r*s*.37
            d.line((q,y-r*.617,q,y+r*.617),fill=color,width=int(r*.12))
            d.line([(q-.23*r,y+s*.212*r),(q,y+s*.607*r),(q+.23*r,y+s*.212*r)],fill=color,width=int(r*.113))
    else:
        dx,dy={'left':(-1,0),'right':(1,0),'up':(0,-1),'down':(0,1)}[kind]
        d.polygon([(x+r*(dx*u-dy*v),y+r*(dy*u+dx*v)) for u,v in
            [(-1,-.169),(.23,-.169),(-.172,-.557),(.091,-.823),(1.,0.),
             (.091,.823),(-.172,.557),(.23,.169),(-1,.169)]],fill=color)


def plate(key,num,copy,bg=TEAL,sheet=OCHRE,mark='',hint=''):
    w,h=768,164
    im=Image.new('RGB',(w,h),bg)
    d=ImageDraw.Draw(im)
    d.rounded_rectangle((7,7,w-8,h-8),6,outline=WARM,width=3)
    d.rectangle((14,14,144,h-15),fill=sheet)
    if num:
        text(im,(79,78),num,86,INK,720,'mm',117)
    else:pictogram(d,(79,82),mark,44,RED if mark=='cross' else INK)
    if num and mark:
        pictogram(d,(690,82),mark,47,WARM)
        available=461
    else:available=540
    text(im,(175,61 if hint else 80),copy,61,WARM,670,'lm',available)
    if hint:text(im,(177,118),hint,22,GOLD if bg==TEAL else PAINT,550,'lm',available)
    for x in [20,w-19]:
        for y in [22,h-23]:
            d.ellipse((x-5,y-5,x+5,y+5),fill='#77746b')
            d.line((x-3,y+1,x+2,y-2),fill=INK,width=2)
    items[key]=im


def sheet(key,heading,code,lines,stamp):
    w,h=512,716
    im=Image.new('RGB',(w,h),'#d0c3a0')
    d=ImageDraw.Draw(im)
    d.rectangle((14,15,w-15,h-15),outline=RED,width=5)
    text(im,(39,55),code,21,INK,520)
    text(im,(39,108),heading,49,RED,740,'lm',432)
    d.line((38,147,474,147),fill=INK,width=2)
    y=188
    for i,group in enumerate(lines):
        text(im,(40,y),'%02d'%(i+1),31,RED,680)
        for line in group:
            text(im,(91,y),line,25,INK,510,'lm',390)
            y+=34
        y+=29
    d.line((38,606,472,606),fill=INK,width=2)
    text(im,(39,643),stamp,21,INK,590,'lm',436)
    d.ellipse((348,580,476,698),outline='#545668',width=4)
    d.ellipse((357,589,467,689),outline='#545668',width=2)
    text(im,(412,628),'Б–2',26,'#545668',620,'mm')
    text(im,(412,653),'ПРОВЕРЕНО',11,'#545668',680,'mm')
    items[key]=im


def map_plan():
    w,h=1312,952
    im=Image.new('RGB',(w,h),'#d4ceb4')
    d=ImageDraw.Draw(im)
    d.rectangle((16,16,w-17,h-17),outline=INK,width=5)
    d.rectangle((32,32,1279,127),fill=TEAL)
    text(im,(64,76),'СХЕМА ВОДООТЛИВА',65,PAINT,640)
    text(im,(1243,81),'БЛОК Б-2',43,PAINT,600,'rm')
    def coord(x,z):
        return round(479+x*26.5),round(551+z*26.5)
    for x in range(-16,26,2):
        a,b=coord(x,-14.5),coord(x,9.43)
        d.line((a,b),fill='#bcb79f',width=1)
    def room(x,z,X,Z,num='',copy=''):
        p=coord(x,z)
        q=coord(X,Z)
        d.rectangle((p,q),fill='#ded7bd',outline=INK,width=7)
        if num:
            x,y=coord((x+X)/2,(Z+z)/2)
            text(im,(x,y-8),num,36,TEAL,730,'mm')
            if copy:text(im,(x,y+24),copy,17,INK,520,'mm',q[0]-p[0]-10)
    room(-16,-5.24,-9.5,.94,'02','ПОСТ')
    room(-9.5,-5.24,-1.96,.94,'04','МЕДПУНКТ')
    room(-16,.94,-1.96,4.1)
    room(-16,4.1,-10.55,9.36,'01','РАЗДЕВАЛКА')
    room(-10.55,4.1,-1.96,9.36,'03','КЛАДОВАЯ')
    room(-1.96,-14.4,1.96,9.36)
    room(1.96,-14.4,9.4,-9.46,'07','КОЛЛЕКТОР')
    room(9.4,-14.4,15.10,-9.46,'08','ДИСПЕТЧЕР')
    room(15.10,-14.4,22.,-9.46,'09','ЭЛЕКТРОЦЕХ')
    room(1.96,-9.46,22.,5.54,'06','НАСОСНЫЙ ЗАЛ')
    room(1.96,5.54,22.,9.36)
    room(22.,5.54,25.64,9.36,'10','ЛИФТ')
    text(im,coord(0.,-.56),'05',34,TEAL,740,'mm')
    d.line((coord(-1.39,-6.),coord(1.49,-6.)),fill=RED,width=7)
    for x in [7.11,14.13]:
        for y in [-4.88,1.14]:
            a,b=coord(x,y)
            d.rounded_rectangle((a-31,b-18,a+31,b+18),5,outline=TEAL,width=5)
            d.ellipse((a-10,b-10,a+10,b+10),fill=TEAL)
    for x,z,X,Z in [(-14.14,.32,-14.14,1.61),(-12.1,3.8,-12.1,4.45),(-7.81,.51,-7.81,1.31),
                      (-6.91,3.8,-6.91,4.45),(12.48,-9.82,12.48,-9.21),(20.17,-9.86,20.17,-9.08),
                      (4.68,-9.86,4.68,-9.08),(14.6,-12.94,15.4,-12.94)]:
        d.line((coord(x,z),coord(X,Z)),fill='#ded7bd',width=25)
    d.line([coord(-6.48,2.52),coord(.0,2.52),coord(.0,7.53),coord(22.716,7.53)],fill=TEAL,width=10,joint='curve')
    d.line([coord(.0,2.52),coord(4.1,3.611),coord(19.51,3.611),coord(19.51,7.53)],fill=TEAL,width=7,joint='curve')
    d.line([coord(4.,3.611),coord(4.,-7.5),coord(20.17,-7.5),coord(20.17,-11.43)],fill=RED,width=7)
    pictogram(d,coord(21.3,7.53),'right',21,TEAL)
    pictogram(d,coord(19.51,5.72),'down',18,TEAL)
    pictogram(d,coord(20.17,-11.43),'up',17,RED)
    d.line([coord(20.17,-7.5),coord(20.17,-1.77),coord(21.66,-1.77)],fill=RED,width=6)
    pictogram(d,coord(21.66,-1.77),"bolt",17,RED)
    d.ellipse((coord(-7.13,1.84),coord(-5.83,3.2)),fill=RED,outline=WARM,width=5)
    text(im,(67,238),'Б-2',56,INK,740)
    text(im,(67,297),'ВЫ НАХОДИТЕСЬ ЗДЕСЬ',25,RED,670)
    d.line([(72,334),(221,334),coord(-6.48,2.52)],fill=RED,width=3)
    d.rectangle((53,844,103,869),fill=TEAL)
    text(im,(126,854),'ВЫХОД НА ПОВЕРХНОСТЬ',27,TEAL,620)
    d.rectangle((662,844,712,869),fill=RED)
    text(im,(735,854),'ПИТАНИЕ ЛИФТА',27,RED,620)
    items['plan']=im


def signset():
    for key,number,copy in [('lockers','01','РАЗДЕВАЛКА'),('duty','02','ПОСТ ДЕЖУРНОГО'),
            ('stores','03','КЛАДОВАЯ'),('sump','06','НАСОСНАЯ'),('collector','07','КОЛЛЕКТОР'),
            ('watch','08','ДИСПЕТЧЕРСКАЯ'),('repair','09','ЭЛЕКТРОЦЕХ'),('car','10','ГРУЗОВОЙ ЛИФТ')]:
        plate(key,number,copy)
    plate('clinic','','МЕДПУНКТ',TEAL,PAINT,'cross')
    plate('entry','05','ПЕРЕХОД',INK,OCHRE,'','ТОЛЬКО ПО ПРОПУСКАМ')
    plate('exitref','02','ДЕЖУРНЫЙ',TEAL,OCHRE,'left')
    plate('sumpref','06','НАСОСНАЯ',TEAL,OCHRE,'right')
    plate('fuse','09','ЭЛЕКТРОЦЕХ',RED,PAINT,'left')
    plate('power','','ПИТАНИЕ ЛИФТА',INK,OCHRE,'bolt','ПЛАВКАЯ ВСТАВКА   32 А')
    plate('up','','ПОДЪЁМ',TEAL,OCHRE,'lift','ГРУЗОПОДЪЁМНОСТЬ   1200 КГ')
    plate('tunnel','10','К ЛИФТУ',TEAL,PAINT,'right')
    plate('return','05','ПЕРЕХОД',TEAL,PAINT)
    plate('south','10','ВЫХОД',TEAL,PAINT,'left')
    plate('stock','','ВСТАВКИ  32 А',INK,OCHRE,'bolt')
    plate('fuseR','09','ЭЛЕКТРОЦЕХ',RED,PAINT,'right')
    plate('alert','','ОПАСНО',RED,OCHRE,'bolt','ВЫСОКОЕ НАПРЯЖЕНИЕ')
    sheet('schedule','ГРУЗОВОЙ ЛИФТ','СЛУЖЕБНАЯ ИНСТРУКЦИЯ   •   10-41',
          [['При отсутствии питания','проверить щит у восточной','стены насосного зала.'],
           ['Запасные вставки 32 А','хранить в электроцехе № 09.'],
           ['При подаче питания кабина','вызывается автоматически.'],
           ['Не удерживать створки!']],'СТАРШИЙ МЕХАНИК')
    sheet('quarantine','КАРАНТИН','РАСПОРЯЖЕНИЕ   •   № 17',
          [['Помещение коллектора 07','опечатать. Ключи сдать на','пост дежурного.'],
           ['Смене в составе двух лиц','работать без громкой связи.'],
           ['При звуках из-за кладки','работы прекратить.'],
           ['Людей вывести наверх.']],'НАЧАЛЬНИК УЧАСТКА')
    sheet('shift','ПЕРЕДАЧА СМЕНЫ','УЧАСТОК ВОДООТЛИВА   •   Б-2',
          [['Пропуск дежурного № 042','оставлять на столе поста.'],
           ['Персонал выводить через','грузовую площадку 10.'],
           ['Воду из напорной линии','не использовать.'],
           ['О травмах доложить врачу.']],'ОТДЕЛ ОХРАНЫ')
    map_plan()



def turbulence(h,w,scale,stretch=1.):
    y,x=max(3,round(h/scale/stretch)),max(3,round(w/scale))
    arr=rng.standard_normal((y,x),dtype=np.float32)
    return ndimage.zoom(arr,(h/y,w/x),order=1)


def age(im,paper):
    w,h=im.size
    y,x=np.ogrid[:h,:w]
    edge=np.minimum(np.minimum(x,w-x-1),np.minimum(y,h-y-1))
    base=np.array(im,dtype=np.float32)
    pores=turbulence(h,w,1.3)
    scale=turbulence(h,w,6)
    patch=turbulence(h,w,25)
    stain=turbulence(h,w,56)
    run=turbulence(h,w,3.8,13.)
    tone=.922+.038*pores+.034*patch+.077*stain
    tone-=np.maximum(.0,run+stain-.65)*.153
    tone-=.163*np.exp(-edge/15)
    if paper:
        fold=abs(x-w*.5+2.75*np.cos(y*.008))
        tone*=1.-.118*np.exp(-fold/4.)
        tone-=.125*np.exp(-abs(y-h*.563-2.9*np.sin(x*.021))/2.1)
        tone-=.192*np.clip(2.-edge*.101+scale,.0,1.)
        base+=np.minimum(0.,stain[:,:,None])*(1.9,8.6,13.4)
    else:
        rot=scale*.622+pores*.49+patch*.47+stain*.203+np.exp(-edge/6.7)*1.989
        rust=np.clip((rot-1.42)*2.1,.0,1.)[:,:,None]
        chipped=np.clip((rot-1.74)*5.7,.0,1.)[:,:,None]
        under=(1.-chipped)*(124.,72.,36.)+chipped*(55.,46.,34.)
        base=base*(1.-rust)+under*rust
    return Image.fromarray((base*np.clip(tone,.34,1.16)[:,:,None]).clip(0,255).astype('uint8'))


def stencil(key,symbol):
    raw=Image.new('L',(448,412),0)
    d=ImageDraw.Draw(raw)
    if symbol in ('left','right'):
        pictogram(d,(224,206),symbol,172,255)
    else:
        d.text((218,198),symbol,font=font(260,840),anchor='mm',fill=255)
        d.line((58,337,390,337),fill=255,width=14)
        for t in (116,302):d.rectangle((t,0,t+8,302),fill=0)
    h,w=412,448
    chips=turbulence(h,w,2)*.49+turbulence(h,w,7)*.53+turbulence(h,w,29)*.59
    raw=np.array(raw,dtype=np.float32)*np.clip(.967+chips*.635,.0,1.)
    im=Image.new('RGBA',(w,h),(186,172,142,255))
    im.putalpha(Image.fromarray(raw.astype('uint8')))
    items[key]=im


def main():
    signset()
    for key,symbol in [('left','left'),('right','right'),('six','06'),('b2','Б2')]:stencil(key,symbol)
    uv={}
    atlas=Image.new('RGBA',(2992,2336),(26,26,21,255))
    strips=sheets=prints=0
    for key,value in items.items():
        w,h=value.size
        if key=='plan':
            x,y=16,1360
        elif w==512:
            x,y=2424,20+sheets*764
            sheets+=1
        elif w==448:
            x,y=1392+492*(prints%2),1392+462*(prints//2)
            prints+=1
        else:
            x,y=16+800*(strips%3),14+192*(strips//3)
            strips+=1
        if value.mode!='RGBA':value=age(value,w!=768).convert('RGBA')
        # Bleed the outer row through the gutter so oblique mip filtering
        # never borrows a different plate's border.
        pixels=Image.fromarray(np.pad(np.array(value),((11,11),(11,11),(0,0)),mode='edge'))
        assert 11<=x<atlas.width-w-11 and 11<=y<atlas.height-h-11,(key,x,y)
        atlas.paste(pixels,(x-11,y-11))
        uv[key]=[x,y,w,h]
    assert strips==21 and prints==4 and sheets==3
    atlas.save(STAGE/'lettering.png')
    (STAGE/'layout.json').write_text(json.dumps(uv,indent=2))
    print(len(items),'plates',atlas.size)


if __name__=='__main__':main()
