from fx import *
import bake, env
from env import Cam, paint, BY, W, H
from PIL import ImageFont
ft=lambda n,b=0:ImageFont.truetype("silk700.ttf" if b else "silk400.ttf",n)
def chase(p,yaw,dist=4.2,pitch=.17,ht=1.52):
    f=np.array([np.sin(yaw)*np.cos(pitch),np.cos(yaw)*np.cos(pitch),-np.sin(pitch)])
    return Cam(*(np.array([p[0],p[1],ht])-f*dist),pitch,yaw)
def view(cam,yaw,pos,z=0):
    d=np.array([pos[0],pos[1],z])-cam.c;hd=np.hypot(d[0],d[1])
    return np.degrees(np.arctan2(d[0],d[1])),np.degrees(np.arctan2(-d[2]-.95,hd))
def put(im,cam,cy,kind,pal,q,pos,head,t=0,mv=None,tick=0,alpha=1,tint=None,span=4.,snap=False):
    """head = world heading in degrees (0 = +Y, clockwise)"""
    b,tilt=view(cam,cy,pos,q.get("z",0));yaw=90-(head-b)
    x,y,_=cam.at((pos[0],pos[1],0));S=cam.at((pos[0],pos[1],.95))[2]
    if snap:yaw=round(yaw/45)*45
    s,J,sx,sy=fighter(kind,q,pal,yaw,S,t=t,tilt=tilt)
    if tint is not None:
        a=np.array(s).astype(float);l=a[...,:3].mean(2,keepdims=True)/255;a[...,:3]=np.array(tint)*(.35+.9*l);a[...,3]*=alpha;s=Image.fromarray(a.clip(0,255).astype(np.uint8))
    Bk=Fr=[]
    if mv:Bk,Fr=trail(kind,mv,tick,pal,yaw,S,tilt=tilt,span=span)
    poly(im,Bk,x,y);im.alpha_composite(s,(int(round(x-sx)),int(round(y-sy))));poly(im,Fr,x,y)
    th=(yaw+q.get("spin",0))*D;R=np.array([[np.sin(th),np.cos(th),0],[-np.cos(th),np.sin(th),0],[0,0,1]])
    def loc(a):
        bb=R@np.asarray(a);return x+bb[0]*S,y-(bb[1]*np.sin(tilt*D)+(bb[2]+q.get("z",0))*np.cos(tilt*D))*S
    return J,loc,S
def spark(im,x,y,r,cols=("#8a4a14","#f2b04a","#fff6d8"),seed=3):
    d=ImageDraw.Draw(im);rs=np.random.RandomState(seed)
    for c,k in zip(cols,(1,.72,.40)):
        p=[]
        n=11
        rr=np.random.RandomState(seed)
        for i in range(n*2):
            a=i/n*np.pi+.2;q=r*k*((rr.uniform(.75,1.25)) if i%2==0 else .30)
            p.append((round(x+np.cos(a)*q),round(y+np.sin(a)*q*.85)))
        d.polygon(p,fill=rgb(c))
    for i in range(16):
        a=rs.uniform(0,6.28);q=r*rs.uniform(1.1,2.2);l=r*rs.uniform(.12,.35);c=cols[rs.randint(1,3)]
        d.line([(x+np.cos(a)*q,y+np.sin(a)*q*.8),(x+np.cos(a)*(q+l),y+np.sin(a)*(q+l)*.8)],fill=rgb(c),width=1 if i%3 else 2)
def bar(d,x,y,w,name,hp,ar,st,flip,col):
    d.text((x+(w if flip else 0),y),name,font=ft(16,1),fill="#f0ebe0",anchor="ra" if flip else "la",stroke_width=1,stroke_fill="#0c0e13")
    for j,(v,h,c) in enumerate(((ar,4,"#8fb0c0"),(hp,9,col),(st,3,"#d8a24a"))):
        yy=y+21+(0,6,17)[j]
        d.rectangle([x-1,yy-1,x+w+1,yy+h],fill="#0c0e13");d.rectangle([x,yy,x+w,yy+h-1],fill="#262b35")
        ww=int(w*v)
        if ww:
            x0=x+w-ww if flip else x
            d.rectangle([x0,yy,x0+ww,yy+h-1],fill=c)
            if h>5:d.rectangle([x0,yy,x0+ww,yy+1],fill="#ffd9c4" if col=="#c8553c" else "#c8f0e4")
def hud(im,a,b,cd=(1,1,1,1),combo=None,note=None,cross=True):
    d=ImageDraw.Draw(im)
    bar(d,24,18,270,"VEX",*a,False,"#4a9c94");bar(d,W-294,18,270,"STRIKER",*b,True,"#c8553c")
    for i,(k,v) in enumerate(zip("QERF",cd)):
        x=W-184+i*40;y=H-58
        d.rectangle([x-1,y-1,x+35,y+35],fill="#0c0e13");d.rectangle([x,y,x+34,y+34],fill="#39424e");d.rectangle([x+1,y+1,x+33,y+33],fill="#1b2029")
        if v>=1:d.rectangle([x+1,y+30,x+33,y+33],fill="#f0a83c")
        else:d.rectangle([x+1,y+30,x+1+int(32*v),y+33],fill="#5d6673")
        d.text((x+18,y+15),k,font=ft(16,1),fill="#f0ebe0" if v>=1 else "#6d7682",anchor="mm")
    if cross:
        x,y=W//2,H//2-74
        for dx,dy in((1,0),(-1,0),(0,1),(0,-1)):
            d.line([(x+dx*5+1,y+dy*5+1),(x+dx*10+1,y+dy*10+1)],fill="#0c0e13");d.line([(x+dx*5,y+dy*5),(x+dx*10,y+dy*10)],fill="#f0ebe0")
    if combo:
        d.text((34,146),str(combo[0]),font=ft(48),fill="#fff0b8",stroke_width=2,stroke_fill="#0c0e13")
        d.text((34,204),"HITS",font=ft(16,1),fill="#f0a83c",stroke_width=1,stroke_fill="#0c0e13")
        d.text((34,224),f"{combo[1]} DMG",font=ft(16),fill="#f0ebe0",stroke_width=1,stroke_fill="#0c0e13")
    if note:d.text((W//2,96),note,font=ft(24,1),fill="#fff0b8",anchor="mm",stroke_width=2,stroke_fill="#0c0e13")
def rel(p,yaw,fwd,right):
    return p[0]+np.sin(yaw)*fwd+np.cos(yaw)*right,p[1]+np.cos(yaw)*fwd-np.sin(yaw)*right
def save(im,n):
    im.convert("RGB").resize((W*2,H*2),0).save(n)
