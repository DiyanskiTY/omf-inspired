"""Films the recorded fight from behind Vex. python film.py <first> <last+1> <out.mp4>  |  python film.py still <n> ..."""
import sys,json,os,subprocess,ctypes
os.environ.setdefault("OMP_NUM_THREADS","1")
import rig
rig.lib=ctypes.CDLL(os.path.join(rig._HERE,"painter2.so"))
from shot import *
import envc
from bake import states,MVS,STEP
LOG=json.load(open(os.environ.get("FIGHT","rec/fight2.json")));N=len(LOG)
ST={"vex":states("V"),"striker":states("S")};PALS={"vex":"vA","striker":"sA"};KIND=("vex","striker")
wrap=lambda a:(a+np.pi)%(2*np.pi)-np.pi
def clip_pose(c,x,loop):
    f=c["f"];n=len(f);x=x/c["step"]
    if loop:i=int(x)%n;a,b=f[i],f[(i+1)%n];k=x%1;t=(a[1]+((b[1]-a[1])%1)*k)%1
    else:
        x=min(max(x,0),n-1);i=int(x);a,b=f[i],f[min(i+1,n-1)];k=x-i;t=a[1]+(b[1]-a[1])*k
    return lerpq(a[0],b[0],k),t
# ---- walk through the log once: poses, headings, camera
def track():
    out=[];prev=[None,None];st=[dict(key=None,n=0,blend=9,from_=None,yaw=None,wind=None,fall=0.,hits=0,flash=0) for _ in range(2)]
    cam=None
    for i,r in enumerate(LOG):
        P=[np.array([-f["pos"][0],f["pos"][2],f["pos"][1]]) for f in r["f"]]
        for e in r["e"]:
            if e[0]=="hit":
                j=1-e[2];st[j]["flash"]=4;d=P[1-j]-P[j];st[j]["fall"]=np.arctan2(d[0],d[1])
        row=[]
        for j,f in enumerate(r["f"]):
            s=st[j];kind=KIND[j];C=ST[kind];vel=np.array([-f["vel"][0],f["vel"][2]]);sp=np.hypot(*vel);yaw=wrap(-f["facing"]);mv=None;tick=0
            state=f["state"]
            if state=="attack":clip="move/"+f["move"]
            elif state=="free":clip="jump" if not f["grounded"] else "run" if sp>.8 else "idle"
            else:clip="knockdown" if state=="knocked_out" else state
            key=(clip,f["ch"] if state=="hit_stun" else 0)
            if key!=s["key"]:
                s["key"]=key;s["n"]=0;s["blend"]=0;s["from_"]=s.get("shown")
            elif not f["frozen"]:s["n"]+=1;s["blend"]+=1
            n=s["n"]
            if state=="attack":
                mv=f["move"];tick=max(f["frame"],1);m=MVS[kind][mv];q=dict(at(m,tick));t=(tick/60)%1
                if mv=="v_phase" and sp>1:yaw=wrap(np.arctan2(vel[0],vel[1]))*1.0
            elif clip=="run":
                sg=-1 if vel@np.array([np.sin(yaw),np.cos(yaw)])<-.3*sp else 1;q,t=clip_pose(C["run"],sg*n%36,True)
            else:q,t=clip_pose(C[clip],n,C[clip]["loop"])
            if state in("launched","knockdown","get_up","knocked_out"):yaw=wrap(s["fall"])
            q=dict(q);bl=5 if state!="attack" else 3
            if s["blend"]<bl and s["from_"] is not None:
                a=dict(s["from_"]);a["spin"]=(a.get("spin",0)+180)%360-180
                q=lerpq(a,q,(s["blend"]+1)/(bl+1))
            w=np.array(q.get("wind",(0,-.5,-.05)),float)
            s["wind"]=w if s["wind"] is None else s["wind"]+(w-s["wind"])*(.16 if not f["frozen"] else .03)
            q["wind"]=tuple(s["wind"])
            s["yaw"]=yaw if s["yaw"] is None else s["yaw"]+wrap(yaw-s["yaw"])*(.38 if state!="launched" else 1)
            s["shown"]=q
            row.append(dict(kind=kind,q=q,t=(i/64)%1 if clip in("idle","run","launched") else t,yaw=s["yaw"],pos=P[j],mv=mv,tick=tick,state=state,flash=s["flash"]))
            if s["flash"]>0:s["flash"]-=1
        me,foe=row
        d=foe["pos"]-me["pos"];dist=np.hypot(d[0],d[1]);near=np.clip((5-dist)/3.2,0,1)
        want=np.arctan2(d[0],d[1])-np.radians(11+17*near)
        D_=4.25+.35*near;ht=1.42+.22*min(foe["pos"][2],1.5)
        if cam is None:cam=dict(p=me["pos"][:2].copy(),yaw=want,d=D_,ht=ht,tr=0.)
        cam["p"]+=(me["pos"][:2]-cam["p"])*.15;cam["yaw"]+=wrap(want-cam["yaw"])*(.055+.05*near*(dist>1.0));cam["d"]+=(D_-cam["d"])*.05;cam["ht"]+=(ht-cam["ht"])*.07
        for e in r["e"]:
            if e[0]=="hit":cam["tr"]=min(1,cam["tr"]+(.75 if e[7] else .4))
        cam["tr"]*=.90;a=cam["tr"]**1.5
        sh=np.array([np.sin(i*2.1)+.5*np.sin(i*3.7),np.cos(i*2.6)+.5*np.sin(i*4.3)])*a*.045
        out.append(dict(f=row,cam=(cam["p"][0],cam["p"][1],cam["yaw"],cam["d"],cam["ht"],sh)))
    return out
TK=track()
EV=[(i,e) for i,r in enumerate(LOG) for e in r["e"]]
G=lambda e:np.array([-e[3],e[5],e[4]])
def camera(i):
    x,y,yaw,d,ht,sh=TK[i]["cam"];c=chase((x+np.cos(yaw)*sh[0],y-np.sin(yaw)*sh[0]),yaw,d,.17,ht+sh[1]);lim=14.4
    c.c[0]=np.clip(c.c[0],-lim,lim);c.c[1]=np.clip(c.c[1],-lim,lim);return c,yaw
CDT=(300,480,600,2700)
CACHE={}
def sprite_at(i,j,cam,cy):
    f=TK[i]["f"][j];pos=f["pos"];q=dict(f["q"]);z=q.get("z",0)+pos[2];q["z"]=z
    b,_=view(cam,cy,pos[:2]);d=np.array([pos[0],pos[1],0])-cam.c;hd=np.hypot(d[0],d[1])
    tilt=np.degrees(np.arctan2(cam.c[2]-(.2 if f['state']=='knockdown' else .95)-z,hd));yaw=90-(np.degrees(f["yaw"])-b)
    S=cam.at((pos[0],pos[1],.95+z))[2];x,y,_=cam.at((pos[0],pos[1],z));q["z"]=0
    s,J,sx,sy=fighter(f["kind"],q,PALS[f["kind"]],yaw,S,t=f["t"],tilt=tilt)
    return dict(im=s,sx=sx,sy=sy,x=x,y=y,S=S,yaw=yaw,tilt=tilt,f=f)
def tint(s,col,al):
    a=np.array(s).astype(np.float32);l=a[...,:3].mean(2,keepdims=True)/255;a[...,:3]=np.array(col)*(.35+.9*l);a[...,3]*=al;return Image.fromarray(a.clip(0,255).astype(np.uint8))
def paste(im,s,x,y):im.alpha_composite(*clip(s,int(round(x)),int(round(y)))) if clip(s,int(round(x)),int(round(y))) else None
def clip(s,x,y):
    a,b=max(0,-x),max(0,-y);c,d=min(s.width,W-x),min(s.height,H-y)
    if c<=a or d<=b:return None
    return s.crop((a,b,c,d)),(x+a,y+b)
def wave(im,cam,c,k,al):
    d=np.array([*c])-cam.c
    if d@cam.f<.9:return
    X,Y,Sc=cam.at(c);fade=np.clip((d@cam.f-.9)/1.4,0,1);al=int(al*fade)
    l=Image.new("RGBA",im.size,(0,0,0,0));dr=ImageDraw.Draw(l)
    for w,col in ((.30,TR["sA"][0]),(.19,TR["sA"][1]),(.08,TR["sA"][2])):
        A=[];B_=[];r=.95*k*Sc;cx,cy=X-np.cos(-.62)*r*.75,Y-np.sin(-.62)*r*.75
        for i in range(25):
            u=i/24*2-1;a=u*1.15-.62;tk_=(1-u*u)**.7*w*k*Sc
            A.append((round(cx+np.cos(a)*r),round(cy+np.sin(a)*r)));B_.append((round(cx+np.cos(a)*(r-tk_)),round(cy+np.sin(a)*(r-tk_))))
        dr.polygon(A+B_[::-1],fill=rgb(col,al if w>.2 else min(255,int(al*1.3))))
    im.alpha_composite(l)
# dust: thrown up at dashes, landings and hard hits
DUST=[]
def add_dust(i,p,n,sp,seed):
    r=np.random.RandomState(seed)
    for _ in range(n):a=r.uniform(0,6.28);v_=sp*r.uniform(.3,1);DUST.append((i,p[0]+np.cos(a)*.2,p[1]+np.sin(a)*.2,np.cos(a)*v_,np.sin(a)*v_,r.uniform(.2,1.1)*sp*.35,r.randint(16,34),r.uniform(.018,.05),r.randint(0,3)))
for i in range(1,N):
    for j in range(2):
        a,b=TK[i-1]["f"][j],TK[i]["f"][j]
        if b["mv"]=="v_phase" and a["mv"]!="v_phase":add_dust(i,b["pos"],26,2.6,i)
        if b["state"]=="knockdown" and a["state"]!="knockdown":add_dust(i,b["pos"],34,2.4,i)
        if b["state"]=="launched" and a["state"]!="launched":add_dust(i,b["pos"],14,1.6,i)
def dust(im,cam,i,far,lo,hi):
    d=ImageDraw.Draw(im,"RGBA")
    for t0,x,y,vx,vy,vz,life,r,c in DUST:
        k=i-t0
        if not 0<=k<life:continue
        s=k/60;e=1-np.exp(-4*s);p=np.array([x+vx*e/4*2,y+vy*e/4*2,max(.02,vz*s-3.2*s*s*.5+.05)]);z=(p-cam.c)@cam.f
        if z<.8 or not lo<=z<hi:continue
        X,Y,S=cam.at(p);R=max(1,r*S*(1+s));d.rectangle([X-R/2,Y-R/2,X+R/2,Y+R/2],fill=rgb(("#7a8189","#5d646d","#8d8a84")[c],int(190*(1-k/life))))
COMBO=[]
def frame(i):
    cam,cy=camera(i);r=LOG[i];T=TK[i]
    shadows=[];lights=[]
    for f in T["f"]:
        h=f["pos"][2];lie=f["state"] in("knockdown","get_up");shadows.append((f["pos"][0],f["pos"][1],(.52 if not lie else .95)*(1+.12*h),1.5*np.exp(-h*.55)))
    pr=[np.array([-p[0],p[2],p[1]]) for p in r["p"]];pv=[np.array([-p[3],p[5],0]) for p in r["p"]]
    for p in pr:lights.append((p[0],p[1],1.8,(110,205,235),.5))
    for t0,e in EV:
        k=i-t0
        if e[0]=="hit" and 0<=k<12:g=G(e);lights.append((g[0],g[1],1.9 if e[7] else 1.5,(255,176,80),(.55 if e[7] else .36)*(1-k/12)))
    im=Image.fromarray(envc.paint(cam,shadows,lights))
    items=[]
    for j in (0,1):
        s=sprite_at(i,j,cam,cy);items.append(((np.array([*T["f"][j]["pos"][:2],0])-cam.c)@cam.f,"f",j,s))
    for p,v_ in zip(pr,pv):items.append(((p-cam.c)@cam.f,"p",p,v_))
    items.sort(key=lambda a:-a[0]);far=1e9
    for z,k,a,b in items:
        dust(im,cam,i,0,z,far);far=z
        if k=="p":
            for n,al in((3,36),(2,70),(1,115)):wave(im,cam,a-b/60*n*1.7,.86,al)
            wave(im,cam,a,.92,215);continue
        f=b["f"];mv=f["mv"];kind=f["kind"]
        if a==0:   # Phase Step ghosts
            for n in range(1,5):
                g=i-n*4
                if g>=0 and TK[g]["f"][0]["mv"]=="v_phase" and np.linalg.norm(TK[g]["f"][0]["pos"]-f["pos"])>.25:
                    if g not in CACHE:
                        c2,y2=camera(g);CACHE[g]=sprite_at(g,0,c2,y2)
                    s=CACHE[g];p=s["f"]["pos"];X,Y,S=cam.at((p[0],p[1],0));S=cam.at((p[0],p[1],.95))[2];kk=S/s["S"];gi=tint(s["im"].resize((max(1,int(s["im"].width*kk)),max(1,int(s["im"].height*kk))),0),(120,214,204),.50-.10*n)
                    paste(im,gi,X-s["sx"]*kk,Y-s["sy"]*kk)
        Bk=Fr=[]
        if mv and(kind=="striker" or MVS[kind][mv].get("trail")) and mv!="v_phase":Bk,Fr=trail(kind,MVS[kind][mv],f["tick"],PALS[kind],b["yaw"],b["S"],tilt=b["tilt"],span=5.)
        poly(im,Bk,b["x"],b["y"]);s=b["im"]
        if f["flash"]>1:A=np.array(s).astype(np.float32);A[...,:3]=A[...,:3]*1.28+22;s=Image.fromarray(A.clip(0,255).astype(np.uint8))
        shx=(2 if (i//2)%2 else -2) if r["f"][a]["frozen"] and f["state"] in("hit_stun","launched") else 0
        paste(im,s,b["x"]-b["sx"]+shx,b["y"]-b["sy"]);poly(im,Fr,b["x"],b["y"])
        if a==1:
            for t0,e in EV:
                k=i-t0
                if e[0]=="hit" and e[2]==0 and 0<=k<9:
                    g=G(e)*.35+(f["pos"]+np.array([0,0,1.25]))*.65 if not e[7] else G(e)*.5+(f["pos"]+np.array([0,0,1.2]))*.5
                    X,Y,S=cam.at(g);R=(.34 if e[7] else .24)*S*(.6+.55*min(1,k/3))*(1-max(0,k-4)/7);spark(im,X,Y,R,seed=t0%50)
    dust(im,cam,i,0,.8,far)
    a,b=r["f"];cd=[max(0,1-c/t) for c,t in zip(a["cd"],CDT)]
    combo=None
    for k in range(i,max(-1,i-50),-1):
        if LOG[k]["f"][1]["ch"]>=2:combo=(LOG[k]["f"][1]["ch"],LOG[k]["f"][1]["cdmg"]);break
    note=None
    for t0,e in EV:
        if e[0]=="note" and 0<=i-t0<45 and e[2]==0:note=e[1].upper()
    hud(im,(a["hp"],a["ar"],a["st"]),(b["hp"],b["ar"],b["st"]),cd,combo,note,cross=False)
    return im
FR=list(range(0,N-1,2))
if __name__=="__main__":
    if sys.argv[1]=="still":
        for n in sys.argv[2:]:frame(int(n)).convert("RGB").save(f"frame-{n}.png")
    else:
        a,b,o=int(sys.argv[1]),int(sys.argv[2]),sys.argv[3]
        p=subprocess.Popen(["ffmpeg","-y","-loglevel","error","-f","rawvideo","-pix_fmt","rgb24","-s",f"{W}x{H}","-r","30","-i","-","-vf",f"scale={W*2}:{H*2}:flags=neighbor,format=yuv420p","-c:v","libx264","-crf","15","-preset","medium","-g","30","-pix_fmt","yuv420p",o+".tmp.mp4"],stdin=subprocess.PIPE)
        for i in FR[a:b]:p.stdin.write(frame(i).convert("RGB").tobytes())
        p.stdin.close()
        if p.wait()==0:os.replace(o+".tmp.mp4",o)
