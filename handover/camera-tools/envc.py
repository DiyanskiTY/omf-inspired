import numpy as np,ctypes,os
import env as E
from env import Cam,W,H,F
_l=ctypes.CDLL(os.path.join(os.path.dirname(os.path.abspath(__file__)),"envpaint.so"))
def towers():
    out=[];s=1
    for dist in(62,46,34,26):
        for side in range(4):
            x=-dist-8.
            lim=dist+(8 if side%2 else -2)
            if side%2==0:x=-dist+2.
            while x<lim:
                s+=1;w=4+E.hs(s,1)*5;h=(3.5+E.hs(s,5)*9)*(1.45 if dist>40 else .75)
                if E.hs(s,9)>.18:out.append((x,w,dist+E.hs(s,2)*4,h,s,dist,side))
                x+=w+E.hs(s,3)*4
    return np.array(out,np.float32)
TW=towers()
def paint(cam,shadows=(),lights=()):
    f=lambda a:np.ascontiguousarray(np.asarray(a,np.float32))
    sh=f(np.array(shadows,np.float32).reshape(-1,4));li=f(np.array([(a,b,c,*d,e) for a,b,c,d,e in lights],np.float32).reshape(-1,7))
    o=np.zeros((H,W,4),np.uint8);p=lambda a:a.ctypes.data_as(ctypes.c_void_p)
    A=[f(cam.c),f(cam.f),f(cam.r),f(cam.u)]
    _l.paint(*[p(a) for a in A],ctypes.c_float(F),p(sh),len(sh),p(li),len(li),p(TW),len(TW),p(o))
    return o
