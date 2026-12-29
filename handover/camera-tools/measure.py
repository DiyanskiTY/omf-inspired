import numpy as np
rng=np.random.default_rng(1);A=15-.5
CAM={"close behind 4.2m/10deg/45":(4.2,10,45,1.52),"old plan 6.5m/11deg/45":(6.5,11.5,45,1.4),"raised 6.5m/20deg/55":(6.5,20,55,1.3),"raised 8m/25deg/55":(8,25,55,1.2),"raised 9.5m/28deg/55":(9.5,28,55,1.1),"high 12m/40deg/50":(12,40,50,.9)}
def proj(P,cam,f,r,u):
    d=P-cam;z=d@f;return d@r/z,d@u/z,z
def run(n_en,N=40000):
    out={}
    pl=rng.uniform(-A,A,(N,2));en=rng.uniform(-A,A,(N,n_en,2))
    # one enemy is the target, 1.5-5 m away; one more is closing in from a random side, 2-5 m
    for j,(lo,hi) in enumerate(((1.5,5),(2,5))):
        if j>=n_en:break
        a=rng.uniform(0,2*np.pi,N);d=rng.uniform(lo,hi,N);en[:,j]=np.clip(pl+np.stack([np.sin(a),np.cos(a)],1)*d[:,None],-A,A)
    aim=np.arctan2(en[:,0,0]-pl[:,0],en[:,0,1]-pl[:,1])
    for name,(D,p,fov,ht) in CAM.items():
        p=np.radians(p);tv=np.tan(np.radians(fov/2));th=tv*16/9
        f=np.stack([np.sin(aim)*np.cos(p),np.cos(aim)*np.cos(p),-np.sin(p)*np.ones(N)],1);r=np.stack([np.cos(aim),-np.sin(aim),0*aim],1);u=np.cross(r,f)
        c=np.concatenate([pl,np.full((N,1),ht)],1)-f*D
        def seen(E):
            ok=np.ones(len(E),bool)
            for z in(.5,1.5):
                d=np.concatenate([E,np.full((N,1),z)],1)-c;dz=(d*f).sum(1);x=(d*r).sum(1)/dz;y=(d*u).sum(1)/dz;ok&=(dz>.3)&(abs(x)<th)&(abs(y)<tv)
            return ok
        v=np.stack([seen(en[:,j]) for j in range(n_en)],1)
        # target cover: share of the target's body hidden behind your own, both as 0.55 x 1.75 m boards, target straight ahead
        cov=[]
        for dist in(1.5,2.5,4):
            cx=D*np.cos(p);h=ht+D*np.sin(p)
            ys=np.linspace(.05,1.75,60);t=[(np.arctan2(y-h,cx+dist)) for y in ys];me=(np.arctan2(0-h,cx),np.arctan2(1.75-h,cx))
            wv=min(1,(.55/cx)/(.55/(cx+dist)));cov.append(np.mean([(me[0]<=q<=me[1]) for q in t])*wv)
        h=ht+D*np.sin(p);be=p+np.radians(fov/2);back=D*np.cos(p)-h/np.tan(be)
        size=1.75*np.cos(p)/(2*tv*D)
        out[name]=(v[:,1].mean() if n_en>1 else None,v.mean(),np.mean(cov),cov[0],back,size)
    return out
for n in(1,3,5):
    print(f"\n{n}v{n}:  second attacker seen | all enemies seen | target hidden avg | at 1.5m | floor seen behind you | your height on screen")
    for k,v in run(n).items():print(f"  {k:28s}",*(("   -  " if x is None else f"{x*100:5.0f}%") for x in v[:4]),f"{v[4]:5.1f} m",f"{v[5]*100:4.0f}%")
