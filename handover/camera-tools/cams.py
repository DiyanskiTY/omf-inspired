import os,ctypes
import rig;rig.lib=ctypes.CDLL(os.path.join(rig._HERE,"painter2.so"))
from shot import *
import envc,env
from film import clip,spark as _sp
from bake import states
from poses import run
SV,SS=states("V"),states("S")
def cam_for(p,yaw,D,pitch,fov,ht):
    F=(H/2)/np.tan(np.radians(fov/2));env.F=F;envc.F=F
    c=chase(p,yaw,D,np.radians(pitch),ht);return c
P=(-.9,-3.1)
T_E=(.35,-1.0)
YAW=np.degrees(np.arctan2(T_E[0]-P[0],T_E[1]-P[1]))-13
face=lambda a,b:np.degrees(np.arctan2(b[0]-a[0],b[1]-a[1]))
runS=run(.30,"S") ;runV=run(.10,"V");runV2=run(.62,"V")
m=MV
F_=[ # kind, palette, pose, pos, heading, team, move, tick
 ("vex","vA",at(m["v_kick"],8),P,face(P,T_E),0,"v_kick",8),
 ("striker","sB",SS["hit_stun"]["f"][1][0],T_E,face(T_E,P),1,None,0),
 ("vex","vB",runV,(-4.1,-2.0),face((-4.1,-2.0),P),1,None,0),
 ("striker","sB",runS,(.7,-5.9),face((.7,-5.9),P),1,None,0),
 ("striker","sA",at(m["spinning_cut"],10),(2.9,1.0),face((2.9,1.0),(4.0,1.9)),0,"spinning_cut",10),
 ("vex","vB",V_guard,(4.05,1.9),face((4.05,1.9),(2.9,1.0)),1,None,0),
 ("vex","vA",runV2,(-2.5,2.4),face((-2.5,2.4),(-1.6,5.0)),0,None,0),
 ("striker","sB",S_guard,(-1.5,5.2),face((-1.5,5.2),(-2.5,2.4)),1,None,0),
 ("striker","sA",runS,(4.6,-3.3),face((4.6,-3.3),(1,-1)),0,None,0),
 ("vex","vA",V_guard,(-5.2,4.4),face((-5.2,4.4),(-1.5,5.2)),0,None,0),
]
TC=("#58c8bc","#e2503c")
HZ=(4.6,3.6,8.6,5.4) # electrified floor strip
def decal(im,cam,pts,fill=None,line=None,w=1):
    q=[]
    for i in range(len(pts)):
        a,b=np.array([*pts[i],0.]),np.array([*pts[(i+1)%len(pts)],0.]);za,zb=(a-cam.c)@cam.f,(b-cam.c)@cam.f
        if za>.3:q.append(cam.at(a)[:2])
        if (za>.3)!=(zb>.3):k=(.3-za)/(zb-za);q.append(cam.at(a+(b-a)*k)[:2])
    if len(q)<3:return
    l=Image.new("RGBA",im.size,(0,0,0,0));d=ImageDraw.Draw(l)
    if fill:d.polygon(q,fill=fill)
    if line:d.line(q+[q[0]],fill=line,width=w)
    im.alpha_composite(l)
def ringp(c,r,n=40,a0=0,a1=2*np.pi):return [(c[0]+np.cos(a)*r,c[1]+np.sin(a)*r) for a in np.linspace(a0,a1,n,endpoint=a1-a0<6.2)]
def shot(D,pitch,fov,ht):
    cy=np.radians(YAW);cam=cam_for(P,cy,D,pitch,fov,ht)
    hx_,hy_=(HZ[0]+HZ[2])/2,(HZ[1]+HZ[3])/2
    L=[(HZ[0]+(HZ[2]-HZ[0])*k,hy_,1.5,(255,120,60),.55) for k in(.12,.5,.88)]+[(T_E[0],T_E[1],1.6,(255,176,80),.4)]
    im=Image.fromarray(envc.paint(cam,[(f[3][0],f[3][1],.52,1.4) for f in F_],L))
    # capture point: 62 percent ours
    n=60;sect=[(0,0)]+ringp((0,0),2.93,n,np.pi/2-2*np.pi*.62,np.pi/2);decal(im,cam,sect,rgb(TC[0],46))
    for r in(3.0,3.09):decal(im,cam,ringp((0,0),r,64),None,rgb(TC[0],235),1)
    # hazard strip: warning border, glowing bars, arcs
    x0,y0,x1,y1=HZ
    decal(im,cam,[(x0-.22,y0-.22),(x1+.22,y0-.22),(x1+.22,y1+.22),(x0-.22,y1+.22)],rgb("#d8a02c",255))
    s=.34;k=x0-.22
    while k<x1+.2:
        for a,b in((y0-.22,y0),(y1,y1+.22)):decal(im,cam,[(k,a),(min(k+s/2,x1+.22),a),(min(k+s/2,x1+.22),b),(k,b)],rgb("#17181d"))
        k+=s
    decal(im,cam,[(x0,y0),(x1,y0),(x1,y1),(x0,y1)],rgb("#1b1214"))
    for i in range(10):
        y=y0+.09+i*(y1-y0)/10;decal(im,cam,[(x0+.08,y),(x1-.08,y),(x1-.08,y+.09),(x0+.08,y+.09)],rgb(("#ff7a32","#ffb45a","#e0501e")[i%3]))
    # team rings
    for f in F_:
        decal(im,cam,ringp(f[3],.56,26),rgb(TC[f[5]],54),rgb(TC[f[5]],255),1)
    rs=np.random.RandomState(5)
    items=sorted(range(len(F_)),key=lambda i:-((np.array([*F_[i][3],0])-cam.c)@cam.f));vis=[]
    def arcs():
        d=ImageDraw.Draw(im,"RGBA")
        for j in range(7):
            x=rs.uniform(x0+.3,x1-.3);y=rs.uniform(y0+.2,y1-.2);p=[(x+rs.uniform(-.2,.2)*k_,y,k_*.12) for k_ in range(6)]
            if min((np.array(q)-cam.c)@cam.f for q in p)<.5:continue
            q=[cam.at(a)[:2] for a in p];d.line(q,fill=rgb("#ff8a3a",150),width=3);d.line(q,fill=rgb("#fff0c8"),width=1)
    done=False
    for i in items:
        kind,pal,q,pos,hd,tm,mv,tk=F_[i];d=np.array([*pos,1.])-cam.c;z=d@cam.f
        if not done and z<(np.array([hx_,hy_,0])-cam.c)@cam.f:arcs();done=True
        if z<.7:vis.append((i,False));continue
        X,Y,S=cam.at((*pos,1.));on=0<X<W and 0<Y<H;vis.append((i,on))
        if X<-S*1.2 or X>W+S*1.2 or Y<-S*1.5 or Y>H+S*1.5:continue
        b,tilt=view(cam,cy,pos);yaw=90-(hd-b);x,y,_=cam.at((*pos,0));q=dict(q);S=cam.at((*pos,.95))[2]
        s,J,sx,sy=fighter(kind,q,pal,yaw,S,t=.2+.13*i,tilt=tilt);B,Fr=trail(kind,m[mv],tk,pal,yaw,S,tilt=tilt,span=4.) if mv=="spinning_cut" else ([],[])
        poly(im,B,x,y);c=clip(s,int(round(x-sx)),int(round(y-sy)))
        if c:im.alpha_composite(*c)
        poly(im,Fr,x,y)
        if i==1:g=cam.at((T_E[0]-.12,T_E[1]-.2,1.12));spark(im,g[0],g[1],.27*g[2],seed=5)
    # small health bars over heads, edge arrows for enemies you cannot see
    d=ImageDraw.Draw(im,"RGBA");hidden=0
    for i,on in vis:
        kind,pal,q,pos,hd,tm,mv,tk=F_[i]
        if on:
            if i:
                X,Y,S=cam.at((*pos,1.98));w=max(16,int(.62*S));w=min(w,70);hp=(1,.45,.8,.95,.7,.6,.85,1,.9,.5)[i];X,Y=int(X),int(Y)
                if Y>4:d.rectangle([X-w//2-1,Y-1,X+w//2+1,Y+4],fill="#0c0e13");d.rectangle([X-w//2,Y,X-w//2+int(w*hp),Y+3],fill=TC[tm])
        elif tm==1:
            hidden+=1;v=np.array([*pos,1.])-cam.c;sx,sy=v@cam.r,v@cam.u;zz=v@cam.f
            rel_=np.array([pos[0]-P[0],pos[1]-P[1]]);a=np.arctan2(rel_[0],rel_[1])-cy;dx,dy=np.sin(a),-np.cos(a)
            k=min((W/2-34)/max(abs(dx),1e-6),(H/2-34)/max(abs(dy),1e-6));X,Y=W/2+dx*k,H/2+dy*k;n_=np.array([dx,dy]);t_=np.array([-dy,dx]);c=np.array([X,Y])
            for r_,col in((19,"#0c0e13"),(15,TC[1])):d.polygon([tuple(c+n_*r_),tuple(c-n_*r_*.6+t_*r_*.8),tuple(c-n_*r_*.2),tuple(c-n_*r_*.6-t_*r_*.8)],fill=col)
    seen=sum(1 for i,on in vis if on and F_[i][5]==1);return im,seen
V=[("CLOSE BEHIND",4.2,10,45,1.52,"4 m back"),("RAISED BEHIND (MY PICK)",8,25,55,1.2,"8 m back"),("HIGH ABOVE",12,40,50,.9,"12 m back")]
if __name__=="__main__":
    BH=44;o=Image.new("RGB",(W*2,(H*2+BH*2)*3),"#0c0e13")
    for k,(n,D,p,fv,ht,sub) in enumerate(V):
        im,seen=shot(D,p,fv,ht);b=Image.new("RGB",(W,BH),"#0c0e13");d=ImageDraw.Draw(b)
        d.text((16,8),n,font=ft(24,1),fill="#f0a83c" if k==1 else "#f0ebe0");d.text((W-16,14),f"{sub}  -  {seen} of 5 enemies visible",font=ft(16),fill="#c8ccd4",anchor="ra")
        y=(H*2+BH*2)*k;o.paste(b.resize((W*2,BH*2),0),(0,y));o.paste(im.convert("RGB").resize((W*2,H*2),0),(0,y+BH*2));print(n,seen)
    o.save("camera-comparison-5v5.png")
