// Practice Bay in perspective, one ray per pixel (same look as env.py, fast enough for video)
#include <math.h>
#include <stdint.h>
#include <string.h>
#define W 960
#define H 540
typedef struct{float r,g,b;}C3;
#define HX(h) {(float)((h>>16)&255),(float)((h>>8)&255),(float)(h&255)}
static const C3 FA[6]={HX(0x1d2026),HX(0x2d3138),HX(0x3c4149),HX(0x4a5059),HX(0x5d646d),HX(0x7a8189)};
static const C3 FB[6]={HX(0x1a1c22),HX(0x282b32),HX(0x353941),HX(0x434850),HX(0x555b64),HX(0x70767e)};
static const C3 WL[6]={HX(0x16181d),HX(0x24272e),HX(0x353941),HX(0x4b5059),HX(0x666c74),HX(0x8a9096)};
static const C3 ST[3]={HX(0x6e3a18),HX(0xc47a34),HX(0xeec07a)},RG[3]={HX(0x20455e),HX(0x4a8fae),HX(0xb0d8e4)};
static const C3 OU[6]={HX(0x0e1016),HX(0x171a22),HX(0x20242e),HX(0x2b303c),HX(0x3a404d),HX(0x4f5664)};
static const C3 WN[2]={HX(0xc99a58),HX(0x6f9fb4)},GR=HX(0x241c16),HZ=HX(0x4b474a),YB=HX(0xecb234),S0=HX(0x20252f),S1=HX(0x6d625c);
static const int by[16]={0,8,2,10,12,4,14,6,3,11,1,9,15,7,13,5};
static inline float cl(float x,float a,float b){return x<a?a:x>b?b:x;}
static inline float fr(float x){return x-floorf(x);}
static inline C3 mix(C3 a,C3 b,float k){C3 c={a.r+(b.r-a.r)*k,a.g+(b.g-a.g)*k,a.b+(b.b-a.b)*k};return c;}
static inline C3 add(C3 a,C3 b,float k){C3 c={a.r+b.r*k,a.g+b.g*k,a.b+b.b*k};return c;}
static inline C3 mul(C3 a,float k){C3 c={a.r*k,a.g*k,a.b*k};return c;}
static inline float hs(float x,float y,int s){
    uint32_t n=(uint32_t)((int64_t)x*374761393LL+(int64_t)y*668265263LL+(int64_t)s*1274126177LL);
    n=(n^(n>>13))*1274126177u;return (n^(n>>16))*(1.f/4294967296.f);}
static inline float vn(float x,float y,int s){
    float i=floorf(x),j=floorf(y),f=x-i,g=y-j,u=f*f*(3-2*f),w=g*g*(3-2*g);
    float a=hs(i,j,s),b=hs(i+1,j,s),c=hs(i,j+1,s),d=hs(i+1,j+1,s);a+=(b-a)*u;c+=(d-c)*u;return a+(c-a)*w;}
static inline float fb(float x,float y,int s){return vn(x,y,s)*.55f+vn(x*2.1f,y*2.1f,s+1)*.3f+vn(x*4.3f,y*4.3f,s+2)*.15f;}
static inline float ln(float d,float w,float px){return cl((w+px*.5f-d)/px,0,1)*powf(cl(2*w/px,0,1),.6f);}
static inline C3 tone(const C3*r,int n,float t,float d,float B){int i=(int)lrintf(t+B*d);return r[i<0?0:i>=n?n-1:i];}
// tw: x,w,Y,h,s,dist,side ; sh: x,y,r,k ; li: x,y,r,cr,cg,cb,s
void paint(const float*C,const float*f,const float*r,const float*u,float F,const float*sh,int nS,const float*li,int nL,const float*tw,int nT,unsigned char*o){
#pragma omp parallel for schedule(dynamic,8)
for(int yy=0;yy<H;yy++)for(int xx=0;xx<W;xx++){
    float B=by[(yy&3)*4+(xx&3)]/16.f-.47f,sx=xx+.5f-W/2,sy=H/2-yy-.5f,d[3];
    for(int a=0;a<3;a++)d[a]=f[a]*F+r[a]*sx+u[a]*sy;
    float dx=d[0],dy=d[1],dz=d[2],dn=sqrtf(dx*dx+dy*dy+dz*dz);C3 c;
    int done=0;
    // walls (inner faces), nearest first by construction: a ray leaves a box through one face
    float tf=dz<0?-C[2]/dz:1e9f,Xf=C[0]+tf*dx,Yf=C[1]+tf*dy;
    if(dz<0&&fabsf(Xf)<=15&&fabsf(Yf)<=15){
        float X=Xf,Y=Yf,px=tf,py=tf*dn/F/fmaxf(-dz/dn,1e-3f);if(py<px)py=px;float pq=sqrtf(px*py);
        float tx=floorf(X/2),ty=floorf(Y/2),U_=X-tx*2,w=Y-ty*2,h9=hs(tx,ty,9);
        float lod=cl(1.35f-px/.035f,0,1),l2=cl(1.2f-px/.022f,0,1);
        float q=3+(fb(X*1.3f,Y*1.3f,4)-.5f)*1.5f+(vn(X*9,Y*9,2)-.5f)*.55f*lod+(hs(floorf(X*55),floorf(Y*55),2)-.5f)*.5f*l2;
        float eu=fminf(U_,2-U_),ew=fminf(w,2-w);
        q-=2.6f*fmaxf(ln(eu,.012f,px),ln(ew,.012f,py));
        q+=1.2f*lod*fmaxf(ln(fabsf(U_-.03f),.012f,px),ln(fabsf(w-1.97f),.012f,py));
        float iu=fabsf(U_-1),iw=fabsf(w-1),mi=fmaxf(iu,iw);
        if(h9<.26f&&eu>.08f&&ew>.08f){
            float a1=(U_+w)*9,b1=(U_-w)*9;int ck=(((int)floorf(a1)+(int)floorf(b1))&1)==0;float fa=fabsf(fr(a1)-.5f),fc=fabsf(fr(b1)-.5f);
            if(ck?(fa<.17f&&fc<.40f):(fc<.17f&&fa<.40f))q+=cl(1.5f-px/.012f,0,1);
        }
        if(h9>=.26f&&h9<.36f){if(iu<.62f&&iw<.62f){float s=fr(w*12);q=py<.05f?(s<.45f?.4f:s<.7f?3.6f:2.2f):1.4f;}else if(mi<.66f)q=4.3f;}
        if(h9>=.36f&&h9<.58f)q+=-1.3f*ln(fabsf(mi-.70f),.008f,pq)+.6f*lod*ln(fabsf(mi-.68f),.008f,pq);
        if(h9>=.58f&&h9<.68f)q-=1.3f*ln(iu,.008f,px);
        float rr=hypotf(eu-.17f,ew-.17f);if(rr<.032f&&px<.03f)q=((U_-1)*(eu-.17f)+(eu-.17f)-(ew-.17f)<0)?4.8f:1.f;
        if(vn(X*.8f+Y*2.6f,Y*.7f-X*.4f,7)>.79f&&hs(floorf(X*22),floorf(Y*60),5)>.45f)q+=.8f*lod;
        float wx=15-fabsf(X),wy=15-fabsf(Y),wd=fminf(wx,wy);if(wd<1.1f)q-=(1.1f-wd)*1.6f;
        for(int i=0;i<nS;i++){const float*s=sh+i*4;float e=hypotf(X-s[0],Y-s[1])/s[2];q-=e<1?s[3]:e<1.25f?s[3]*.45f:0;}
        c=((int)(tx+ty)&1)?tone(FB,6,q,.5f,B):tone(FA,6,q,.5f,B);
        float st=fb(X*.55f+3,Y*.55f,21);if(st>.56f){float hh=hs(floorf(X*40),floorf(Y*40),31)>.3f?1:.6f;c=mix(c,GR,fminf(.45f,(st-.56f)*3)*(hh*lod+.88f*(1-lod)));}
        if(wd>.34f&&wd<.72f&&(hs(floorf((wy<wx?X:Y)*30),floorf(wd*30),41)>.10f*lod)){float qh=fr(((wy<wx?X:Y)+wd*.8f)/.55f);c=qh<.5f?mul(YB,.78f):mul(c,.42f);}
        float R=hypotf(X,Y),dr=fabsf(R-3);
        if(dr<.55f)c=mix(c,RG[1],(.55f-dr)*.55f);
        c=mix(c,dr<.012f?RG[2]:RG[1],cl(ln(dr,.030f,pq)*1.3f,0,1));
        if(R<1.2f){float an=atan2f(Y,X);if(fabsf(R-1.05f)<.07f||(R<.85f&&R>.34f&&fr(an/6.2831853f*6)<.62f)||R<.2f)c=mix(c,RG[1],.5f);}
        if(wd<.9f)c=add(c,ST[1],(.9f-wd)*.25f);
        for(int i=0;i<nL;i++){const float*l=li+i*7;float e=cl(1-hypotf(X-l[0],Y-l[1])/l[2],0,1);if(e>0){e=cl(floorf((powf(e,1.6f)+B*.10f)*7)/7,0,1);C3 k={l[3],l[4],l[5]};c=add(c,k,e*l[6]);}}
        done=1;
    } else {
        for(int ax=0;ax<2&&!done;ax++){
            float sg=d[ax]>0?1:-1,t=(sg*15-C[ax])/d[ax],A=C[1-ax]+t*d[1-ax],Z=C[2]+t*dz;
            if(t>0&&fabsf(A)<=15&&Z>=0&&Z<.95f){
                float z=Z/.95f,l=fr(A/2),px=t,q=2.6f-z*.2f+(vn(A*4,z*3,91)-.5f)*.8f-2.4f*ln(fminf(l,1-l)*2,.012f,px);
                if(l>.2f&&l<.8f&&z>.24f&&z<.62f){q-=1.2f;if(z<.27f)q+=1.6f;if(px<.05f&&fr(A*9)<.5f)q-=.6f;}
                if(fminf(fabsf(l-.1f),fabsf(l-.9f))<.018f&&(fabsf(z-.2f)<.05f||fabsf(z-.66f)<.05f))q=4.6f;
                c=tone(WL,6,q,.4f,B);
                if(z>.78f)c=ST[z>.90f?2:z>.82f?1:0];else if(z>.5f)c=add(c,ST[1],(z-.5f)*.5f);
                done=1;
            }
        }
        if(!done){float t=(.95f-C[2])/dz;if(t>0){float X=C[0]+t*dx,Y=C[1]+t*dy,ex=fabsf(X)-15,ey=fabsf(Y)-15,q1=fmaxf(ex,ey);
            if(q1>0&&q1<.42f){float al=ex>ey?Y:X;c=tone(WL,6,4.1f-2*ln(fr(al/2)*2,.012f,t)+(q1>.36f?.9f:0),.3f,B);done=1;}}}
        if(!done)for(int i=0;i<4;i++){ // corner pylons
            float qx=i&1?16.05f:-16.05f,qy=i&2?15.55f:-15.55f,ox=C[0]-qx,oy=C[1]-qy,A=dx*dx+dy*dy,b=ox*dx+oy*dy,D=b*b-A*(ox*ox+oy*oy-.62f*.62f);
            if(D<=0)continue;float t=(-b-sqrtf(D))/A,Z=C[2]+t*dz;if(t<=0||Z>=4.6f||Z<=-1)continue;
            float v=((C[0]+t*dx-qx)*r[0]+(C[1]+t*dy-qy)*r[1])/.62f,px=t,z1=Z-floorf(Z/1.15f)*1.15f;
            float q=3.6f-(v+.35f)*(v+.35f)*3.1f+(v>.82f?.8f:0)-3*ln(fabsf(z1-.03f),.02f,px)+ln(fabsf(z1-.09f),.03f,px);
            if(fabsf(v+.1f)<.16f&&Z>.5f&&Z<3)q-=1.1f;
            c=tone(WL,6,q,.5f,B);if(Z>3.2f&&Z<3.62f)c=ST[fabsf(v+.2f)<.35f?2:fabsf(v)<.8f?1:0];done=1;break;
        }
        if(!done){
            // near towers first
            for(int i=nT-1;i>=0&&!done;i--){const float*T=tw+i*7;float t=T[6]<.5f?(T[2]-C[1])/dy:T[6]<1.5f?(T[2]-C[0])/dx:T[6]<2.5f?(-T[2]-C[1])/dy:(-T[2]-C[0])/dx;
                if(t<=0)continue;float X=(T[6]<.5f)?C[0]+t*dx:T[6]<1.5f?-(C[1]+t*dy):T[6]<2.5f?-(C[0]+t*dx):(C[1]+t*dy),Z=C[2]+t*dz,lx=X-T[0],w=T[1],h=T[3];int s=(int)T[4];
                if(lx<=0||lx>=w||Z>=h||Z<=-2)continue;
                float q=1.9f-(lx>w*.74f?.9f:0)+(h-Z<t*1.3f?2.2f:0)+(vn(X*.8f,Z*.8f,s)-.5f)*.6f;c=tone(OU,6,q,.5f,B);
                float fy=fr(Z/.95f),cx=fr(lx/.55f),ci=floorf(lx/.55f),fi=floorf(Z/.95f);
                if(fy>.35f&&fy<.72f&&cx>.18f&&cx<.8f&&lx>.5f&&lx<w-.6f&&Z<h-.7f)c=hs(ci+s*31,fi,3)>.80f?mul(WN[hs(fi,s,7)>.72f],.42f+.38f*hs(ci,fi,s)):OU[0];
                float fz=T[5]>60?.74f:T[5]>40?.60f:T[5]>30?.44f:.28f;c=mix(c,HZ,fz);done=1;}
        }
        if(!done){float t=dz<0?-(C[2]+1)/dz:-1,X=C[0]+t*dx,Y=C[1]+t*dy,R=hypotf(X,Y);
            if(t>0&&R<400){c=tone(OU,6,.9f+(fb(X*.5f,Y*.5f,71)-.5f)*1.6f,.7f,B);c=mix(c,HZ,cl(R/90,0,.8f));done=1;}}
        if(!done){float el=asinf(dz/dn)*57.29578f,az=atan2f(dx,dy)*57.29578f,k=cl(el/15,0,1),kk=roundf((1-k+B*.13f+(fb(az*.10f,el*.42f,5)-.5f)*.55f)*7)/7;c=mix(S0,S1,powf(cl(kk,0,1),1.4f));}
    }
    unsigned char*p=o+(yy*W+xx)*4;p[0]=cl(c.r,0,255);p[1]=cl(c.g,0,255);p[2]=cl(c.b,0,255);p[3]=255;
}}
