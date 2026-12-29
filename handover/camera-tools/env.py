"""Practice Bay seen in perspective from a chase camera, painted per pixel with the 2D version's palette."""
import numpy as np
W,H=960,540
F=(H/2)/np.tan(np.radians(45/2))
hx=lambda h:np.array([int(h[i:i+2],16) for i in(1,3,5)],float)
R=lambda l:np.array([hx(x) for x in l])
FA=R(["#1d2026","#2d3138","#3c4149","#4a5059","#5d646d","#7a8189"]);FB=R(["#1a1c22","#282b32","#353941","#434850","#555b64","#70767e"])
WL=R(["#16181d","#24272e","#353941","#4b5059","#666c74","#8a9096"]);ST=R(["#6e3a18","#c47a34","#eec07a"]);RG=R(["#20455e","#4a8fae","#b0d8e4"])
OUT=R(["#0e1016","#171a22","#20242e","#2b303c","#3a404d","#4f5664"]);WIN=R(["#c99a58","#6f9fb4"]);GR=hx("#241c16")
BY=np.array([0,8,2,10,12,4,14,6,3,11,1,9,15,7,13,5]).reshape(4,4)/16-.47
yy,xx=np.mgrid[0:H,0:W]
BAY=BY[yy&3,xx&3]
def hs(x,y,s=0):
    n=(np.int64(1)*np.asarray(x).astype(np.int64)*374761393+np.asarray(y).astype(np.int64)*668265263+np.int64(s)*1274126177)&0xffffffff
    n=((n^(n>>13))*1274126177)&0xffffffff
    return ((n^(n>>16))&0xffffffff)/4294967296
def vn(x,y,s=0):
    i,j=np.floor(x),np.floor(y);f,g=x-i,y-j;u=f*f*(3-2*f);w=g*g*(3-2*g)
    L=lambda a,b,k:a+(b-a)*k
    return L(L(hs(i,j,s),hs(i+1,j,s),u),L(hs(i,j+1,s),hs(i+1,j+1,s),u),w)
fb=lambda x,y,s:vn(x,y,s)*.55+vn(x*2.1,y*2.1,s+1)*.3+vn(x*4.3,y*4.3,s+2)*.15
def tone(rp,t,d):
    return rp[np.clip(np.round(t+BAY*d),0,len(rp)-1).astype(int)]
def line(dist,w,px):  # how much of a pixel a line of half-width w covers
    return np.clip((w+px*.5-dist)/px,0,1)*np.clip(2*w/px,0,1)**.6
class Cam:
    def __init__(s,x,y,z,pitch,yaw=0):
        s.c=np.array([x,y,z],float);p,a=pitch,yaw
        s.f=np.array([np.sin(a)*np.cos(p),np.cos(a)*np.cos(p),-np.sin(p)]);s.r=np.array([np.cos(a),-np.sin(a),0]);s.u=np.cross(s.r,s.f)
    def at(s,p):
        d=np.asarray(p,float)-s.c;z=d@s.f
        return W/2+d@s.r*F/z,H/2-d@s.u*F/z,F/z
def paint(cam,shadows=(),lights=()):
    d=cam.f*F+cam.r*(xx[...,None]+.5-W/2)+cam.u*(H/2-yy[...,None]-.5)
    dn=np.linalg.norm(d,axis=2)
    C=cam.c;dx,dy,dz=d[...,0],d[...,1],d[...,2]
    out=np.zeros((H,W,3));T=np.full((H,W),1e9)
    with np.errstate(all='ignore'):
        # sky: dusk haze over the yard
        el=np.degrees(np.arcsin(dz/dn));az=np.degrees(np.arctan2(dx,dy))
        k=np.clip(el/15,0,1);kk=np.round((1-k+BAY*.13+(fb(az*.10,el*.42,5)-.5)*.55)*7)/7
        a,b=hx("#20252f"),hx("#6d625c")
        out[:]=a+(b-a)*np.clip(kk,0,1)[...,None]**1.4
        # yard ground outside
        t=-(C[2]+1.0)/dz;X=C[0]+t*dx;Y=C[1]+t*dy;m=(dz<0)&(np.hypot(X,Y)<400)
        g=tone(OUT,.9+(fb(X*.5,Y*.5,71)-.5)*1.6,.7);g=g+(hx('#4b474a')-g)*np.clip(np.hypot(X,Y)/90,0,.8)[...,None];out[m]=g[m]
        # towers in rows, far to near
        tw=[];s=1
        for dist,side in((62,0),(62,1),(46,0),(46,1),(34,0),(34,1),(26,0),(26,1)):
            x=-70. if side==0 else -24.
            while x<(24 if side==0 else 70):
                s+=1;w=4+hs(s,1)*5;h=(3.5+hs(s,5)*9)*(1.45 if dist>40 else .75)
                if hs(s,9)>.18:tw.append((x,w,dist+hs(s,2)*4,h,s,dist,side))
                x+=w+hs(s,3)*4
        for x0,w,Y0,h,s,dist,side in tw:
            t=(Y0-C[1])/dy if side==0 else (Y0-C[0])/dx;X=(C[0]+t*dx) if side==0 else -(C[1]+t*dy);Z=C[2]+t*dz
            m=(t>0)&(X>x0)&(X<x0+w)&(Z<h)&(Z>-2)
            if not m.any():continue
            px=t*1.0;lx=X-x0
            q=1.9-(lx>w*.74)*.9+(h-Z<px*1.3)*2.2+(vn(X*.8,Z*.8,s)-.5)*.6
            col=tone(OUT,q,.5)
            fl=.95;fy=(Z/fl)%1;cx=(lx/.55)%1;ci=np.floor(lx/.55);fi=np.floor(Z/fl)
            wn=(fy>.35)&(fy<.72)&(cx>.18)&(cx<.8)&(lx>.5)&(lx<w-.6)&(Z<h-.7)
            on=hs(ci+s*31,fi,3)>.80
            col=np.where((wn&on)[...,None],WIN[(hs(fi,s,7)>.72).astype(int)]*(.42+.38*hs(ci,fi,s))[...,None],np.where(wn[...,None],OUT[0],col))
            fz={62:.74,46:.60,34:.44,26:.28}[dist]
            col=col+(hx("#4b474a")-col)*fz
            out[m]=col[m]
        # corner pylons
        for qx in(-16.05,16.05):
            for qy in(-15.55,15.55):
                r=.62;ox,oy=C[0]-qx,C[1]-qy
                A=dx*dx+dy*dy;B=ox*dx+oy*dy;D=B*B-A*(ox*ox+oy*oy-r*r)
                t=(-B-np.sqrt(np.maximum(D,0)))/A;Z=C[2]+t*dz
                m=(D>0)&(t>0)&(Z<4.6)&(Z>-1)
                if not m.any():continue
                u=((C[0]+t*dx-qx)*cam.r[0]+(C[1]+t*dy-qy)*cam.r[1])/r;px=t
                q=3.6-(u+.35)**2*3.1+(u>.82)*.8;z1=Z%1.15
                q=q-3*line(np.abs(z1-.03),.02,px)+line(np.abs(z1-.09),.03,px)-(np.abs(u+.1)<.16)*(Z>.5)*(Z<3)*1.1
                col=tone(WL,q,.5);col=np.where(((Z>3.2)&(Z<3.62))[...,None],ST[np.where(np.abs(u+.2)<.35,2,np.where(np.abs(u)<.8,1,0))],col)
                out[m]=col[m]
        # floor
        t=-C[2]/dz;X=C[0]+t*dx;Y=C[1]+t*dy;fm=(dz<0)&(np.abs(X)<=15)&(np.abs(Y)<=15)
        px=t;py=t*dn/F/np.maximum(-dz/dn,1e-3)*1.0;py=np.maximum(px,py*1.0)
        tx,ty=np.floor(X/2),np.floor(Y/2);u,w=X-tx*2,Y-ty*2;h9=hs(tx,ty,9)
        lod=np.clip(1.35-px/.035,0,1);l2=np.clip(1.2-px/.022,0,1)
        q=3+(fb(X*1.3,Y*1.3,4)-.5)*1.5+(vn(X*9,Y*9,2)-.5)*.55*lod+(hs(np.floor(X*55),np.floor(Y*55),2)-.5)*.5*l2
        eu,ew=np.minimum(u,2-u),np.minimum(w,2-w)
        q=q-2.6*np.maximum(line(eu,.012,px),line(ew,.012,py))
        q=q+1.2*lod*np.maximum(line(np.abs(u-.03),.012,px),line(np.abs(w-1.97),.012,py))
        iu,iw=np.abs(u-1),np.abs(w-1);inn=(eu>.08)&(ew>.08)
        # tread plate: small raised diamonds
        g=9.;a1,b1=(u+w)*g,(u-w)*g;ck=((np.floor(a1)+np.floor(b1))%2==0)
        dm=(np.abs(a1%1-.5)<.17)&(np.abs(b1%1-.5)<.40)&ck|(np.abs(b1%1-.5)<.17)&(np.abs(a1%1-.5)<.40)&~ck
        tr=inn&(h9<.26);q=q+np.where(tr&dm,1.0*np.clip(1.5-px/.012,0,1),0)
        ve=(h9>=.26)&(h9<.36)&(iu<.62)&(iw<.62);sl=(w*12)%1
        q=np.where(ve,np.where(py<.05,np.where(sl<.45,.4,np.where(sl<.7,3.6,2.2)),1.4),q)
        fr=(h9>=.26)&(h9<.36)&(np.maximum(iu,iw)<.66)&(np.maximum(iu,iw)>=.62);q=np.where(fr,4.3,q)
        pl=(h9>=.36)&(h9<.58);q=q-pl*1.3*line(np.abs(np.maximum(iu,iw)-.70),.008,np.sqrt(px*py));q=q+pl*.6*lod*line(np.abs(np.maximum(iu,iw)-.68),.008,np.sqrt(px*py))
        q=q-((h9>=.58)&(h9<.68))*1.3*line(iu,.008,px)
        rr=np.hypot(eu-.17,ew-.17);q=np.where((rr<.032)&(px<.03),np.where((u-1)*(eu-.17)+(eu-.17)-(ew-.17)<0,4.8,1.0),q)
        sc=vn(X*.8+Y*2.6,Y*.7-X*.4,7);q=q+(sc>.79)*(hs(np.floor(X*22),np.floor(Y*60),5)>.45)*.8*lod
        chd=((tx+ty)%2)[...,None]
        q=q+((np.minimum(15-np.abs(X),15-np.abs(Y))<1.1)*-(1.1-np.minimum(15-np.abs(X),15-np.abs(Y)))*1.6)
        for sx,sy,sr,sk in shadows:
            e=np.hypot(X-sx,Y-sy)/sr;q=q-np.where(e<1,sk,np.where(e<1.25,sk*.45,0))
        col=np.where(chd>0,tone(FB,q,.5),tone(FA,q,.5))
        st=fb(X*.55+3,Y*.55,21);kk=np.where(st>.56,np.minimum(.45,(st-.56)*3)*np.where(hs(np.floor(X*40),np.floor(Y*40),31)>.3,1,.6),0)[...,None];col=col+(GR-col)*kk
        wd=np.minimum(15-np.abs(X),15-np.abs(Y));al=np.where(15-np.abs(Y)<15-np.abs(X),X,Y)
        hz=(wd>.34)&(wd<.72);qh=((al+wd*.8)/.55)%1;yb=hx("#ecb234")
        col=np.where((hz&(hs(np.floor(al*30),np.floor(wd*30),41)>.10))[...,None],np.where((qh<.5)[...,None],yb*.78,col*.42),col)
        r=np.hypot(X,Y);rp=np.sqrt(px*py)
        dr=np.abs(r-3);rl=line(dr,.030,rp)[...,None];rc=np.where((dr<.012)[...,None],RG[2],RG[1])
        gl=np.clip(.55-dr,0,1)[...,None]*.55;col=col+(RG[1]-col)*gl;col=col+(rc-col)*np.clip(rl*1.3,0,1)
        an=np.arctan2(Y,X);em=(np.abs(r-1.05)<.07)|((r<.85)&(r>.34)&(((an/(2*np.pi)*6)%1)<.62))|(r<.2)
        col=col+(RG[1]-col)*(em*.5)[...,None]
        gw=np.clip(.9-wd,0,1)[...,None]*.42;col=col+ST[1]*gw*.6
        for lx_,ly_,lr,lc,ls in lights:
            e=np.clip(1-np.hypot(X-lx_,Y-ly_)/lr,0,1);e=np.floor((e**1.6+BAY*.10)*7)/7;col=col+np.array(lc)*(np.clip(e,0,1)*ls)[...,None]
        out[fm]=col[fm];T[fm]=(t*F)[fm]
        # walls: inner faces then tops
        for ax,sg in((1,1),(0,1),(0,-1),(1,-1)):
            t=(sg*15-C[ax])/d[...,ax];A=C[1-ax]+t*d[...,1-ax];Z=C[2]+t*dz
            m=(t>0)&(np.abs(A)<=15)&(Z>=0)&(Z<.95)
            if m.any():
                z=Z/.95;l=(A/2)%1;px=t
                q=2.6-z*.2+(vn(A*4,z*3,91)-.5)*.8-2.4*line(np.minimum(l,1-l)*2,.012,px)
                pn=(l>.2)&(l<.8)&(z>.24)&(z<.62);q=q-pn*1.2+pn*(z<.27)*1.6-pn*((A*9)%1<.5)*.6*(px<.05)
                q=np.where((np.minimum(np.abs(l-.1),np.abs(l-.9))<.018)&((np.abs(z-.2)<.05)|(np.abs(z-.66)<.05)),4.6,q)
                col=tone(WL,q,.4);col=np.where((z>.78)[...,None],ST[np.where(z>.90,2,np.where(z>.82,1,0))],np.where((z>.5)[...,None],col+ST[1]*((z-.5)*.5)[...,None],col))
                out[m]=col[m];T[m]=(t*F)[m]
            t=(.95-C[2])/dz;P=[C[0]+t*dx,C[1]+t*dy];q1=sg*P[ax]-15
            m=(t>0)&(q1>0)&(q1<.42)&(np.abs(P[1-ax])<15.42)
            q=4.1-2*line(np.abs((P[1-ax]/2)%1-.0)*2,.012,t)+(q1>.36)*.9;out[m]=tone(WL,q,.3)[m]
    return out.clip(0,255)
