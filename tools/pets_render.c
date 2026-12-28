// Pet sprite renderer: raymarches a smooth-blended SDF corgi (or cat) and bakes toon-shaded sprite sheets.
// A "cat_" prefix on the sheet name renders the same pose with the cat.
// Build: cc -O3 -march=native -ffast-math pets_render.c -o pets_render -lm -lz
// "hero_", "boxed" and "lion" sheets dress the same models up; the plain sheets never see those shapes.
// Usage: pets_render <anim> <out.png> [firstDir lastDir] [onlyFrame]
#include <math.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include "png_out.h"
#ifndef CELL
#define CELL 240
#endif
#ifndef SS
#define SS 3
#endif
#define N (CELL*SS)
#define SPAN 2.9f
#define PI 3.14159265f
typedef struct{float x,y,z;}V; typedef struct{V a,b,c;}M; // rows
static inline V v(float x,float y,float z){V r={x,y,z};return r;}
static inline V add(V a,V b){return v(a.x+b.x,a.y+b.y,a.z+b.z);}
static inline V sub(V a,V b){return v(a.x-b.x,a.y-b.y,a.z-b.z);}
static inline V mul(V a,float s){return v(a.x*s,a.y*s,a.z*s);}
static inline float dot(V a,V b){return a.x*b.x+a.y*b.y+a.z*b.z;}
static inline float len(V a){return sqrtf(dot(a,a));}
static inline V norm(V a){return mul(a,1/(len(a)+1e-9f));}
static inline float cl(float x,float a,float b){return x<a?a:x>b?b:x;}
static inline float ss(float a,float b,float x){float t=cl((x-a)/(b-a),0,1);return t*t*(3-2*t);}
static inline float mixf(float a,float b,float t){return a+(b-a)*t;}
static inline V mix(V a,V b,float t){return add(mul(a,1-t),mul(b,t));}
static inline V mv(M m,V p){return v(dot(m.a,p),dot(m.b,p),dot(m.c,p));}
static inline V mtv(M m,V p){return add(add(mul(m.a,p.x),mul(m.b,p.y)),mul(m.c,p.z));}
static M mm(M a,M b){M r;V*o=&r.a;V*ra=&a.a;for(int i=0;i<3;i++)o[i]=mtv(b,ra[i]);return r;}
// pitch>0: nose down, yaw>0: turn towards +x, roll>0: lean towards -x
static M rot(float pitch,float yaw,float roll){
  float c=cosf(pitch),s=sinf(pitch);M X={{1,0,0},{0,c,-s},{0,s,c}};
  c=cosf(yaw);s=sinf(yaw);M Y={{c,0,s},{0,1,0},{-s,0,c}};
  c=cosf(roll);s=sinf(roll);M Z={{c,-s,0},{s,c,0},{0,0,1}};
  return mm(Y,mm(X,Z));}
static inline float smin(float a,float b,float k){float h=cl(.5f+.5f*(b-a)/k,0,1);return b+(a-b)*h-k*h*(1-h);}
static inline float ell(V p,V r){V a=v(p.x/r.x,p.y/r.y,p.z/r.z),b=v(a.x/r.x,a.y/r.y,a.z/r.z);float k=len(a);return k*(k-1)/(len(b)+1e-6f);}
static inline float cap(V p,V a,V b,float ra,float rb){V pa=sub(p,a),ba=sub(b,a);float h=cl(dot(pa,ba)/(dot(ba,ba)+1e-6f),0,1);return len(sub(pa,mul(ba,h)))-mixf(ra,rb,h);}

typedef struct{
  V rootPos,rootRot;float pivot; V bodyPos,bodyRot;float squash;
  V headOff,headRot; float earBack[2],earOut[2]; float tongue,tongueX; int eyes; float mouth,spin;
  V foot[4]; // FL FR BL BR (left = +x)
  float bun,tail,shadow; float puff,capeUp,capeWave,ring,slash,side,ringZ,shake; float fat; // fat: 0 = normal, 1 = blown up like a balloon
}Pose;
static int CAT,HERO,BOXED,LION;
static Pose P; static M Rr,Rb,Rh; static V Hp; static V hip[4]; static M Re[2];
static void setup(void){
  Rr=rot(P.rootRot.x,P.rootRot.y,P.rootRot.z);Rb=rot(P.bodyRot.x,P.bodyRot.y,P.bodyRot.z);Rh=rot(P.headRot.x,P.headRot.y,P.headRot.z);
  Hp=add(add(P.bodyPos,mv(Rb,v(0,.50f,.50f))),P.headOff);
  V h[4]={{.23f,-.14f,.34f},{-.23f,-.14f,.34f},{.25f,-.12f,-.40f},{-.25f,-.12f,-.40f}};
  for(int i=0;i<4;i++){if(CAT)h[i].x*=.84f;hip[i]=add(P.bodyPos,mv(Rb,h[i]));}
  for(int i=0;i<2;i++)Re[i]=rot(-P.earBack[i],0,(i?1:-1)*P.earOut[i]);
}
typedef struct{float d;int id;V l;}Hit; // l = local coords for painting
static inline V toBody(V p){V q=mtv(Rb,sub(p,P.bodyPos));q.y/=P.squash;float w=2-P.squash;q.x/=w;return q;}
static float map(V w,Hit*o){
  V p=mtv(Rr,sub(w,add(P.rootPos,v(0,P.pivot,0))));p.y+=P.pivot;
  V q=toBody(p);
  float d=ell(q,CAT?v(.45f,.40f,.60f):v(.55f,.44f,.60f)),bx=CAT?.15f:.19f,br=CAT?.32f:.37f;
  d=smin(d,len(sub(q,v(0,.02f,.34f)))-(CAT?.36f:.42f),.12f);
  float b1=len(sub(q,v(bx+P.bun,.0f,-.42f)))-br,b2=len(sub(q,v(-bx+P.bun,.0f,-.42f)))-br;
  d=smin(d,smin(b1,b2,.04f),.10f);
  if(P.fat>0)d=smin(d,len(sub(q,v(0,.02f,-.02f)))-mixf(.30f,.80f,P.fat),.16f);
  float tail;V tl={0,0,0};
  if(CAT){ // long tail with a hook at the end
    V k[4]={{P.bun,.12f,-.62f},{P.bun+P.tail*1.5f,.36f,-.92f},{P.tail*3.5f,.72f,-.96f},{P.tail*5.5f+.10f,.98f,-.80f}};tail=9;
    for(int i=0;i<3;i++){float e=cap(q,k[i],k[i+1],.080f*(1+P.puff),.074f*(1+P.puff));if(e<tail){tail=e;V ba=sub(k[i+1],k[i]);tl.x=i+cl(dot(sub(q,k[i]),ba)/dot(ba,ba),0,1);}}
  }else tail=len(sub(q,v(P.tail+P.bun,.27f,-.70f)))-.105f;
  float best=d;int id=0;V l=q;if(CAT&&tail<best){best=tail;id=6;l=tl;}
  d=smin(d,tail,.05f);if(!CAT)best=d;
  // legs
  float dl=9;int li=0;
  for(int i=0;i<4;i++){float r=(i<2?.135f:.15f)*(CAT?.84f:1);float e=cap(p,hip[i],P.foot[i],r+.04f,r-.01f);
    V f=sub(p,add(P.foot[i],v(0,-.01f,.045f)));e=smin(e,ell(f,v(.145f,.105f,.18f)),.05f);
    if(e<dl){dl=e;li=i;}}
  if(dl<best){best=dl;id=3;l=v(dot(sub(p,P.foot[li]),norm(sub(hip[li],P.foot[li]))),0,0);}
  float all=smin(d,dl,.07f);
  // head
  V h=mtv(Rh,sub(p,Hp));
  float neck=cap(p,add(P.bodyPos,mv(Rb,v(0,.10f,.30f))),Hp,.33f,.26f);
  if(neck<best){best=neck;id=0;l=q;}
  all=smin(all,neck,.10f);
  float hd=1e3f;
  float rough=len(h)-.95f;
  if(rough>.35f)hd=rough;
  else{
    hd=ell(h,CAT?v(.50f,.40f,.38f):v(.49f,.39f,.39f));
    float hx=fabsf(h.x);
    hd=smin(hd,len(sub(v(hx,h.y,h.z),CAT?v(.24f,-.11f,.09f):v(.27f,-.12f,.10f)))-(CAT?.24f:.25f),.10f);
    float mz=CAT?ell(sub(h,v(0,-.115f,.33f)),v(.165f,.105f,.13f)):ell(sub(h,v(0,-.115f,.40f)),v(.185f,.135f,.19f));
    hd=smin(hd,mz,.07f);
    float ear=9;V el={0,0,0};
    for(int i=0;i<2;i++){float s=i?-1:1;V e=mtv(Re[i],sub(h,v(s*(CAT?.27f:.275f),CAT?.20f:.23f,-.02f)));V e2=v(e.x,e.y,e.z*1.9f);
      float r=(CAT?cap(e2,v(0,0,0),v(0,.31f,0),.205f,.022f):cap(e2,v(0,0,0),v(0,.34f,0),.19f,.075f))*.6f;if(r<ear){ear=r;el=e;}}
    if(hd<best){best=hd;id=1;l=h;}
    if(ear<best){best=ear;id=2;l=el;}
    hd=smin(hd,ear,.035f);
  }
  all=smin(all,hd,.05f);
  if(rough<.35f){
    float ns=CAT?ell(sub(h,v(0,-.062f,.455f)),v(.050f,.034f,.034f)):ell(sub(h,v(0,-.045f,.575f)),v(.078f,.056f,.05f));
    if(ns<best){best=ns;id=5;l=h;} if(ns<all)all=ns;
    if(P.tongue>.01f){
      float tz=CAT?.41f:.48f,tr=CAT?.7f:1;V t0=v(0,-.225f+.02f*CAT,tz-.01f),t1=v(P.tongueX,-.225f-P.tongue,tz+.02f);
      V hh=h;hh.z=(h.z-tz)*1.8f+tz;
      float t=cap(hh,t0,t1,.075f*tr,.085f*tr)*.6f;if(t<best){best=t;id=4;l=v(h.x-mixf(0,P.tongueX,cl((-.225f-h.y)/P.tongue,0,1)),h.y,h.z);}if(t<all)all=t;}
  }
  if(HERO){
    // cape: from the nape along the back
    float L=1.12f,u=cl((.20f-q.z)/L,0,1),yc=(CAT?.42f:.47f)+.10f*sinf(PI*u*.9f)+P.capeUp*u*u+.055f*u*sinf(2*PI*(P.capeWave-u*1.1f)+q.x*2.f);
    float w=.20f+.30f*u,dx=fmaxf(fabsf(q.x)-w,0),dz=fmaxf(fmaxf(q.z-.22f,(.20f-L)-q.z),0),dy=fmaxf(fabsf(q.y-yc-.22f*q.x*q.x)-.014f,0);
    float cape=(len(v(dx,dy,dz))-.014f)*.62f;if(cape<best){best=cape;id=7;l=v(q.x,u,q.y-yc);}if(cape<all)all=cape;
    // collar between body and head
    V a0=add(P.bodyPos,mv(Rb,v(0,.10f,.30f))),ax=norm(sub(Hp,a0)),cp=add(mix(a0,Hp,.42f),v(0,0,0)),pc=sub(p,cp);float al=dot(pc,ax);V rp=sub(pc,mul(ax,al));
    float col=len(v(len(rp)-(CAT?.285f:.335f),al,0))-.070f;if(col<best){best=col;id=7;l=v(9,0,0);}if(col<all)all=col;
    // half helmet with holes for the ears, and a crest
    if(rough<.45f){V hs=CAT?v(.535f,.435f,.415f):v(.525f,.425f,.425f);float sh=ell(h,hs),rim=(CAT?.175f:.185f)-.16f*cl(-h.z*2.2f,0,1)-h.y+.10f*cl(fabsf(h.x)-.10f,0,1);sh=fmaxf(sh,rim);
      if(sh<best){best=sh;id=9;l=v(h.x,rim,h.z);}if(sh<all)all=sh;
      float cr;if(CAT){V hh=v(fabsf(h.x),h.y,h.z);cr=cap(h,v(0,.58f,.16f),v(0,.25f,.375f),.026f,.022f);cr=fminf(cr,cap(hh,v(0,.55f,.18f),v(.115f,.67f,.12f),.030f,.020f));cr=fminf(cr,cap(hh,v(0,.44f,.265f),v(.105f,.475f,.225f),.024f,.016f));cr=fminf(cr,cap(hh,v(0,.345f,.33f),v(.090f,.375f,.30f),.022f,.014f));}
      else{V b0=v(.055f,.60f,.17f),b1=v(-.050f,.44f,.25f),b2=v(.050f,.42f,.27f),b3=v(-.035f,.25f,.37f);cr=fminf(cap(h,b0,b1,.012f,.040f),fminf(cap(h,b1,b2,.034f,.034f),cap(h,b2,b3,.040f,.018f)));}
      if(cr<best){best=cr;id=8;l=h;}if(cr<all)all=cr;}
    // chest badge
    {V b=sub(q,CAT?v(0,-.345f,.36f):v(0,-.385f,.39f));V n=v(0,-.857f,.515f),t2=v(0,.515f,.857f);float d1=dot(b,n);V r2=sub(b,mul(n,d1));float bd=fmaxf(len(r2)-.150f,fabsf(d1)-.050f)-.014f;if(bd<best){best=bd;id=10;l=v(b.x,dot(b,t2),d1);}if(bd<all)all=bd;}
    // cuffs
    for(int i=0;i<4;i++){V d0=norm(sub(hip[i],P.foot[i])),pc2=sub(p,add(P.foot[i],mul(d0,.135f)));float a1=dot(pc2,d0);float R=(i<2?.135f:.15f)*(CAT?.84f:1)+.035f;float cu=len(v(len(sub(pc2,mul(d0,a1)))-R,a1,0))-.034f;if(cu<best){best=cu;id=8;l=h;}if(cu<all)all=cu;}
    if(P.ring>.01f){V g=sub(p,v(0,.06f,P.ringZ));float rg=len(v(len(v(g.x,0,g.z))-.30f-.55f*P.ring,g.y*1.0f,0))-.045f*(1.2f-P.ring);if(rg<best){best=rg;id=11;l=h;}if(rg<all)all=rg;}
    if(P.slash>.01f)for(int k=0;k<3;k++){V c=v(0,.80f-.0f*k,.50f+.0f*k),g=sub(p,add(c,v(-.15f+.15f*k,0,.0f)));g.x-=P.side*(g.y-.1f)*.55f;float an=atan2f(g.y,g.z),R=.62f,t=cl((an+1.0f)/2.0f,0,1),th=.040f*sinf(PI*t)*P.slash+.002f;float sl=(an>-1.0f&&an<1.0f)?len(v(g.x,len(v(0,g.y,g.z))-R,0))-th:9.f;sl=fminf(sl,.5f);if(sl<best){best=sl;id=11;l=h;}if(sl<all)all=sl;}
  }
  if(BOXED){ // a cardboard box, open at the top, with four flaps
    V b=sub(p,v(P.shake,.30f,.0f));float X=.56f,Y=.285f,Z=.50f,T=.022f;
    V a=v(fabsf(b.x)-X,fabsf(b.y)-Y,fabsf(b.z)-Z);float outer=len(v(fmaxf(a.x,0),fmaxf(a.y,0),fmaxf(a.z,0)))+fminf(fmaxf(a.x,fmaxf(a.y,a.z)),0);
    V a2=v(fabsf(b.x)-X+T*2,fabsf(b.y-.08f)-Y-.04f,fabsf(b.z)-Z+T*2);float inner=len(v(fmaxf(a2.x,0),fmaxf(a2.y,0),fmaxf(a2.z,0)))+fminf(fmaxf(a2.x,fmaxf(a2.y,a2.z)),0);
    float bx=fmaxf(outer,-inner)-.006f;if(bx<best){best=bx;id=12;l=b;}if(bx<all)all=bx;
    for(int i=0;i<4;i++){float s=i&1?-1:1;V f=i<2?v(s*b.x-X,b.y-Y,b.z):v(s*b.z-Z,b.y-Y,b.x);float an=i<2?-.62f:-.95f,c=cosf(an),sn=sinf(an);V g=v(f.x*c-f.y*sn,f.x*sn+f.y*c,f.z);g.x-=.13f;
      V e=v(fabsf(g.x)-.13f,fabsf(g.y)-.010f,fabsf(g.z)-(i<2?Z-.03f:X-.03f));float fl=len(v(fmaxf(e.x,0),fmaxf(e.y,0),fmaxf(e.z,0)))+fminf(fmaxf(e.x,fmaxf(e.y,e.z)),0)-.008f;if(fl<best){best=fl;id=13;l=g;}if(fl<all)all=fl;}
  }
  if(LION){ // lion dance: a cloth over the back, a big smiling head with the corgi's face in its mouth
    V c=q;float sk=ell(v(c.x,c.y-.04f,c.z+.02f),v(.67f,.56f,.78f));float cut=-.20f-.035f*sinf(atan2f(c.z,c.x)*9.f)-c.y;sk=fmaxf(sk,cut);if(sk<best){best=sk;id=14;l=v(c.x,c.y-(-.20f),c.z);}if(sk<all)all=sk;
    for(int i=0;i<14;i++){float an=2*PI*i/14.f;V k=v(.655f*sinf(an),-.215f,-.02f+.76f*cosf(an));float fr=len(sub(c,k))-.078f;if(fr<best){best=fr;id=15;l=c;}all=smin(all,fr,.03f);}
    {V t=sub(q,v(P.tail*2.2f,.44f,-.80f));float tb=len(t)-.135f-.018f*sinf(t.x*42.f)*sinf(t.y*42.f)*sinf(t.z*42.f);if(tb<best){best=tb;id=15;l=c;}if(tb<all)all=tb;float st=cap(q,v(0,.30f,-.60f),v(P.tail*2.2f,.44f,-.80f),.06f,.05f);if(st<best){best=st;id=8;l=c;}if(st<all)all=st;}
    V g=v(h.x,h.y-.10f,h.z+.02f);float ax=fabsf(g.x);
    if(rough<.9f){
      float hd2=ell(g,v(.70f,.56f,.56f));float mouth=ell(v(h.x,h.y+.13f,h.z-.46f),v(.50f,.40f,.52f));float hood=fmaxf(hd2,-mouth);hood=fmaxf(hood,-.42f-h.y);if(hood<best){best=hood;id=16;l=v(h.x,h.y,h.z);}if(hood<all)all=hood;
      for(int i=0;i<11;i++){float an=-.35f*PI+(1.70f*PI)*i/10.f;V k=v(.50f*cosf(an),-.10f+.40f*sinf(an),.31f+.10f*fabsf(cosf(an)));float fr=len(sub(h,k))-.080f;if(fr<best){best=fr;id=15;l=h;}all=smin(all,fr,.02f);}
      V e=v(ax-.27f,g.y-.33f,g.z-.40f);float ey=len(e)-.135f;if(ey<best){best=ey;id=17;l=v(e.x*(h.x>0?1:-1),e.y,e.z);}if(ey<all)all=ey;
      float br=cap(v(ax,g.y,g.z),v(.13f,.475f,.42f),v(.43f,.52f,.30f),.055f,.045f);if(br<best){best=br;id=15;l=h;}all=smin(all,br,.015f);
      float nz2=ell(sub(g,v(0,.26f,.55f)),v(.105f,.075f,.075f));if(nz2<best){best=nz2;id=8;l=h;}if(nz2<all)all=nz2;
      float hn=cap(g,v(0,.50f,.20f),v(0,.80f,.10f),.085f,.035f);if(hn<best){best=hn;id=8;l=h;}if(hn<all)all=hn;
      V er=v(ax-.60f,g.y-.30f,g.z+.06f);float ea=ell(er,v(.14f,.17f,.07f));if(ea<best){best=ea;id=18;l=er;}if(ea<all)all=ea;
      for(int i=0;i<3;i++){float pp=len(sub(v(ax,g.y,g.z),v(.12f+.22f*i,.60f-.12f*i,-.16f)))-.095f;if(pp<best){best=pp;id=i&1?15:19;l=h;}if(pp<all)all=pp;}
    }
  }
  if(o){o->d=all;o->id=id;o->l=l;}
  return all;
}
static V ORANGE={.945f,.60f,.255f},DEEP={.80f,.43f,.16f}; // main and darker coat, replaced for the cat
static const V CREAM={1.f,.965f,.90f},PINK={1.f,.66f,.66f},DARK={.21f,.12f,.09f};
static V SUIT={.16f,.27f,.66f},GOLD={1.f,.80f,.26f},CAPE={.93f,.27f,.25f},GLOW={.62f,.95f,1.f};
static V paint(Hit h){
  V l=h.l;V c=ORANGE;
  if(h.id==7){c=CAPE;if(l.x<5){float e=ss(.905f,.925f,l.y)*ss(.975f,.955f,l.y);c=mix(c,GOLD,e);if(l.z<0)c=mul(c,.80f);}return c;}
  if(h.id==8)return GOLD;
  if(h.id==9){c=SUIT;if(l.y>-.045f)c=GOLD;return c;}
  if(h.id==11)return GLOW;
  if(h.id==12){c=v(.80f,.60f,.38f);if(l.z<.47f&&l.z>-.47f&&fabsf(l.x)<.53f)c=v(.60f,.43f,.26f);else if(fabsf(l.x)<.055f&&fabsf(l.y)>.06f)c=v(.92f,.80f,.58f);
    if(l.z>.48f){float hx=(l.x-.27f)/.13f,hy=(l.y+.05f)/.12f;float ea=len(v(hx*.95f,hy+.35f,0))-.52f;for(int i=0;i<4;i++)ea=fminf(ea,len(v(hx-(-.57f+.38f*i),hy-(i==0||i==3?.12f:.42f),0))-.21f);c=mix(c,v(.42f,.27f,.16f),ss(.05f,-.05f,ea));}return c;}
  if(h.id==13)return v(.88f,.69f,.46f);
  if(h.id==14){c=v(.90f,.16f,.18f);float row=l.y*7.f,off=fmodf(floorf(row)+40.f,2.f)*.5f,an=atan2f(l.x,l.z)*7.f/PI*2.f+off,u=an-floorf(an)-.5f,w=row-floorf(row);float arc=fabsf(len(v(u*1.1f,w-1.0f,0))-.62f);c=mix(c,GOLD,.85f*ss(.13f,.07f,arc)*(l.y>.06f));if(l.y<.055f)c=GOLD;return c;}
  if(h.id==15)return v(1.f,.97f,.90f);
  if(h.id==16){c=v(.91f,.17f,.19f);float ax=fabsf(l.x);if(len(v(ax-.52f,l.y+.02f,l.z-.18f))<.10f)c=GOLD;float an=fabsf(len(v(ax-.52f,l.y+.02f,l.z-.18f))-.145f);c=mix(c,v(1.f,.62f,.30f),ss(.022f,.012f,an));if(ax<.05f&&l.y>.30f)c=GOLD;return c;}
  if(h.id==17){c=v(1,1,1);float rr=len(v(l.x,l.y+.01f,0));if(l.z>0){c=mix(c,v(.10f,.45f,.75f),ss(.082f,.074f,rr));c=mix(c,v(.08f,.06f,.10f),ss(.056f,.048f,rr));if(len(v(l.x+.028f,l.y-.030f,0))<.020f)c=v(1,1,1);}return c;}
  if(h.id==18)return l.z>0&&len(v(l.x/.09f,l.y/.115f,0))<1?v(1.f,.62f,.60f):v(.91f,.17f,.19f);
  if(h.id==19)return v(.20f,.62f,.86f);
  if(h.id==10){float rr=len(v(l.x,l.y,0)),e;if(rr>.128f||l.z<.0f)return GOLD;c=mul(SUIT,.62f);
    if(CAT){float bx=l.x+.012f;e=ell(v(bx-.02f,l.y,0),v(.068f,.040f,1));float tl=fmaxf(fabsf(l.y)-.62f*(-(bx+.040f)),-(bx+.088f));tl=fmaxf(tl,bx+.040f);e=fminf(e,tl);if(len(v(bx-.052f,l.y-.010f,0))<.010f)e=1;}
    else{float ax=fabsf(l.x),ay=fabsf(l.y);e=fminf(fmaxf(ax-.060f,ay-.021f),len(v(ax-.066f,ay-.024f,0))-.031f);}
    return mix(c,v(1.f,.98f,.92f),ss(.005f,-.005f,e));}
  if(h.id==6){float s=ss(-.2f,.2f,sinf(l.x*11.f));c=mix(ORANGE,DEEP,.75f*s);if(l.x>2.72f)c=CREAM;}
  else if(h.id==0&&CAT){
    float w=ss(-.13f,-.17f,l.y);w=fmaxf(w,ss(.02f,-.02f,len(v(l.x*1.1f,(l.y+.02f)*.8f,0))-.24f)*ss(.36f,.42f,l.z));
    float s=ss(.35f,.65f,sinf(l.z*21.f+fabsf(l.x)*3.f))*ss(-.02f,.12f,l.y)*ss(.62f,.45f,fabsf(l.z));
    c=mix(mix(c,DEEP,.8f*s),CREAM,w);if(l.z<-.66f&&len(v(l.x-P.bun,l.y+.02f,0))<.032f)c=v(.90f,.62f,.62f);
  }else if(h.id==0){
    float w=ss(-.13f,-.17f,l.y);
    w=fmaxf(w,ss(.02f,-.02f,len(v(l.x*.95f,(l.y-.02f)*.8f,0))-.27f)*ss(.36f,.42f,l.z));
    float bx=fabsf(l.x-P.bun);float heart=len(v(bx-.16f,l.y+.02f,0))-.235f;
    w=fmaxf(w,ss(.015f,-.015f,heart)*ss(-.50f,-.55f,l.z));
    c=mix(c,CREAM,w);
    float back=ss(.24f,.38f,l.y)*ss(.5f,.1f,fabsf(l.z+.05f));c=mix(c,DEEP,back*.35f);
    if(l.z<-.7f){float t=len(v(l.x-P.bun,l.y+.02f,0))-.0f; if(t<.036f)c=mix(c,v(.86f,.55f,.50f),.9f);}
  }else if(h.id==3){c=mix(ORANGE,CREAM,ss(.17f,.13f,l.x));if(HERO)c=mix(c,CAPE,ss(.17f,.13f,l.x));if(LION)c=l.x<.13f?mix(ORANGE,CREAM,1):l.x<.20f?GOLD:v(.90f,.16f,.18f);}
  else if(h.id==4){c=v(1,.47f,.52f);if(fabsf(l.x)<.011f)c=v(.86f,.32f,.40f);}
  else if(h.id==5&&CAT)c=v(1.f,.55f,.58f);
  else if(h.id==5){c=v(.17f,.12f,.12f);if(len(v(l.x+.022f,l.y+.022f,0))<.018f&&l.z>.55f)c=v(.75f,.7f,.72f);}
  else if(h.id==2){float in=l.z>0?ss(.015f,-.015f,fabsf(l.x)-(.125f-.22f*(l.y-.03f)))*ss(CAT?.26f:.33f,CAT?.22f:.29f,l.y):0;c=mix(ORANGE,PINK,in);if(l.z<0)c=mix(c,DEEP,.35f*ss(.1f,.4f,l.y));}
  else if(h.id==1){
    float ax=fabsf(l.x),w=0;
    if(l.z>0){
      w=ss(.012f,-.012f,ax-(.05f+.09f*ss(.16f,-.05f,l.y)));
      w*=ss(.34f,.28f,l.y);
      w=fmaxf(w,ss(.015f,-.015f,l.y+.10f-.35f*fmaxf(0,.24f-ax)));
    }else w=ss(-.2f,-.24f,l.y);
    w=fmaxf(w,ss(.012f,-.012f,l.y+.21f));
    if(CAT){ // white mask below the eyes, tabby stripes on the forehead, whiskers
      w=l.z>0?ss(.012f,-.012f,l.y+.045f-.30f*fmaxf(0,.20f-ax)):ss(-.2f,-.24f,l.y);
      float s=fmaxf(ss(.020f,.012f,ax),ss(.020f,.012f,fabsf(ax-.085f-.1f*(l.y-.2f))))*ss(.16f,.20f,l.y);
      s=fmaxf(s,ss(.020f,.012f,fabsf(l.y-.02f-.25f*(ax-.36f)))*ss(.33f,.37f,ax));c=mix(c,DEEP,.85f*s);
    }
    c=mix(c,CREAM,w);
    if(CAT&&l.z>.05f)for(int i=0;i<2;i++)c=mix(c,v(.45f,.42f,.50f),.8f*ss(.011f,.005f,fabsf(l.y+.105f+.05f*i-(ax-.24f)*(i?-.18f:.12f)))*ss(.23f,.25f,ax)*ss(.46f,.42f,ax));
    if(l.z>.12f){
      // blush
      float bl=len(v((ax-.31f)/.075f,(l.y+.075f)/.05f,0));c=mix(c,v(1.f,.55f,.50f),.65f*ss(1.1f,.7f,bl));
      // brows
      float br=len(v((ax-.165f)/.045f,(l.y-.215f)/.026f,0));if(P.eyes!=1&&!CAT&&!HERO)c=mix(c,CREAM,ss(1.1f,.9f,br));
      if(HERO){float up=.165f+.10f*ax,lo=-.045f+.10f*ax*ax-.05f*ss(.10f,.0f,ax);float m=ss(-.008f,.008f,l.y-lo)*ss(.008f,-.008f,l.y-up)*ss(.43f,.41f,ax);c=mix(c,SUIT,m);
        float exx=ax-.190f,eyy=l.y-.060f;if(P.eyes==4){float a=fabsf(exx-eyy),b=fabsf(exx+eyy);c=mix(c,v(1,1,1),fmaxf(ss(.030f,.020f,a)*ss(.125f,.112f,b),ss(.030f,.020f,b)*ss(.125f,.112f,a)));}
        else if(P.eyes!=1&&P.eyes!=2){float w=len(v(exx/.098f,eyy/.092f,0)),brow=.060f+.42f*exx;float vis=ss(1.03f,.95f,w)*ss(.008f,-.008f,eyy-brow);
          c=mix(c,v(1,1,1),vis);float sx=l.x-(l.x>0?.190f:-.190f);float pu=ss(1.08f,.92f,len(v((exx+.012f)/.046f,(eyy+.006f)/.060f,0)))*vis;c=mix(c,DARK,pu);c=mix(c,v(1,1,1),ss(1.1f,.9f,len(v((sx+.018f)/.018f,(eyy-.012f)/.018f,0)))*vis);
        }else{float cv=P.eyes==2?eyy-.03f+exx*exx*9.f:eyy+.015f-exx*exx*8.f;c=mix(c,v(1,1,1),ss(.022f,.014f,fabsf(cv))*ss(.088f,.078f,fabsf(exx)));}}
      float ex=ax-.195f,ey=l.y-.055f;float e=0,hi=0;
      if(HERO){}else
      if(CAT&&(P.eyes==0||P.eyes==3||P.eyes==6)){ // big round eyes that never look the same way
        int big=P.eyes==3,left=l.x>0;float sx=l.x-(left?.185f:-.185f),sy=l.y-.065f,k=big?1.14f:1.f,q=len(v(sx/(.112f*k),sy/(.118f*k),0));
        c=mix(c,DARK,ss(1.14f,1.06f,q));c=mix(c,v(.96f,.97f,.70f),ss(1.f,.93f,q));
        float px=sx-(left?-.040f:.034f),py=sy-(left?.018f:-.022f),pr=big?.028f:.056f;e=ss(pr+.006f,pr-.006f,len(v(px,py,0)))*ss(1.f,.93f,q);
        hi=big?0:ss(.017f,.009f,len(v(px+.018f,py-.020f,0)));
        if(P.eyes==6){float lid=ss(-.008f,.008f,sy-.030f-.55f*((left?sx:-sx)))*ss(1.14f,1.06f,q);c=mix(c,ORANGE,lid);e*=1-lid;hi*=1-lid;
          e=fmaxf(e,ss(.018f,.010f,fabsf(sy-.030f-.55f*((left?sx:-sx))))*ss(1.14f,1.06f,q));}
      }else if(P.eyes==6){ // angry: slanted brows over the usual eyes
        e=ss(1.05f,.95f,len(v(ex/.070f,(ey+.012f)/.076f,0)));float bl=.105f+.55f*ex;float cut=ss(-.01f,.01f,ey-bl+.045f);c=mix(c,ORANGE,cut*ss(1.6f,1.3f,len(v(ex/.074f,ey/.09f,0))));e*=1-cut;
        e=fmaxf(e,ss(.022f,.014f,fabsf(ey-bl+.030f))*ss(.100f,.088f,fabsf(ex)));
        float sx=l.x-(l.x>0?.195f:-.195f);hi=ss(1.1f,.9f,len(v((sx+.018f)/.018f,(ey-.006f)/.018f,0)));
      }else if(P.eyes==0||P.eyes==3){float k=P.eyes==3?1.28f:1.f;
        if(P.eyes==3){float ring=len(v(ex/.098f,ey/.112f,0));c=mix(c,v(1,1,1),ss(1.05f,.95f,ring));k=.72f;}
        e=ss(1.05f,.95f,len(v(ex/(.074f*k),ey/(.090f*k),0)));
        float sx=l.x-(l.x>0?.195f:-.195f);
        hi=ss(1.1f,.9f,len(v((sx+.020f)/.024f,(ey-.030f)/.026f,0)));hi=fmaxf(hi,ss(1.1f,.9f,len(v((sx-.024f)/.011f,(ey+.030f)/.012f,0))));
      }else if(P.eyes==4){ // knocked out: X X
        float a=fabsf(ex-ey),b=fabsf(ex+ey);e=fmaxf(ss(.030f,.020f,a)*ss(.120f,.108f,b),ss(.030f,.020f,b)*ss(.120f,.108f,a));
      }else if(P.eyes==5){ // dizzy: spirals
        float sx=l.x-(l.x>0?.195f:-.195f),rr=len(v(sx,ey,0));c=mix(c,v(1,1,1),ss(.108f,.098f,rr));
        e=ss(-.15f,.25f,sinf(atan2f(ey,sx)+rr*125.f+P.spin))*ss(.100f,.090f,rr);e=fmaxf(e,ss(.012f,.006f,fabsf(rr-.104f)));
      }else{float cv=P.eyes==2?ey-.03f+ex*ex*9.f:ey+.015f-ex*ex*8.f;e=ss(.020f,.012f,fabsf(cv))*ss(.085f,.075f,fabsf(ex));}
      c=mix(c,DARK,e);if(!HERO&&(P.eyes==0||P.eyes==3||P.eyes==6))c=mix(c,v(1,1,1),hi);
      // mouth
      if(l.z>.3f){float my=l.y+.175f-ax*(.085f-ax)*-8.f*1.f;float m=ss(.013f,.007f,fabsf(my))*ss(.115f,.105f,ax);
        float ph=ss(.010f,.005f,ax)*(l.y<-.08f&&l.y>-.175f);c=mix(c,DARK,fmaxf(m,ph));
        if(P.mouth>.01f){float my2=-.165f-.055f*P.mouth;float md=len(v(l.x/(.055f+.03f*P.mouth),(l.y-my2)/(.055f*P.mouth+.01f),0));
          c=mix(c,v(.42f,.10f,.12f),ss(1.06f,.94f,md));
          float tg=len(v(l.x/.05f,(l.y-my2+.035f*P.mouth)/(.03f*P.mouth+.004f),0));c=mix(c,v(1,.47f,.52f),ss(1.1f,.9f,tg)*ss(1.0f,.9f,md));}}
    }
  }
  if(HERO&&h.id==0){float z=l.z;float in=ss(-.24f,-.22f,z);c=mix(c,SUIT,in);c=mix(c,GOLD,ss(-.285f,-.275f,z)*ss(-.215f,-.225f,z));}
  return c;
}
static float S(float t){return sinf(2*PI*t);} static float C(float t){return cosf(2*PI*t);}
static Pose base(void){Pose p;memset(&p,0,sizeof p);p.bodyPos=v(0,.56f,0);p.squash=1;p.shadow=1;p.pivot=.5f;
  for(int i=0;i<2;i++){p.earOut[i]=.22f;p.earBack[i]=.05f;}
  p.foot[0]=v(.23f,.11f,.38f);p.foot[1]=v(-.23f,.11f,.38f);p.foot[2]=v(.26f,.11f,-.40f);p.foot[3]=v(-.26f,.11f,-.40f);return p;}
static Pose sitP(void){Pose p=base();p.bodyPos=v(0,.50f,-.08f);p.bodyRot.x=-.62f;p.headOff=v(0,.0f,.13f);
  p.foot[0]=v(.17f,.11f,.36f);p.foot[1]=v(-.17f,.11f,.36f);p.foot[2]=v(.42f,.10f,.10f);p.foot[3]=v(-.42f,.10f,.10f);return p;}
typedef struct{const char*name;int frames,dir0,dir1,who;}Sheet; // who: 0 both, 1 corgi, 2 cat. Keep in sync with PetSprites.swift; the first 30 also with windows/src/Sprites.cs
static const Sheet SHEETS[]={{"idle",12,0,8},{"walk",12,0,8},{"run",12,0,8},{"sit",12,0,8},{"sleep",8,0,8},{"pawL",8,0,8},{"pawR",8,0,8},
  {"twerk",16,7,7},{"roll",16,4,4},{"tumble",16,3,3},{"shock",12,1,1},{"dance",16,0,0},{"scoot",12,3,3},{"sneeze",16,2,2},
  {"balloon",24,1,1},{"howl",16,1,1},{"dizzy",16,0,0},{"dead",20,3,3},{"eat",12,2,2},{"love",12,1,1},{"held",12,0,0},{"angry",12,2,2},{"box",12,2,2},
  {"crawl",12,0,8},{"stretch",16,3,3},{"yawn",12,1,1},{"groom",12,1,1},{"lounge",12,2,2},{"dig",12,2,2},{"beg",12,0,0},
  // rows of "look" are where the head points, columns are up, level, down; the body always sits at 1
  {"look",3,0,8},{"sit_down",6,0,8},{"lie_down",6,0,8},
  {"hero_idle",8,1,1},{"hero_fly",8,0,8},{"hero_strike",12,2,2},{"hero_special",16,2,2},{"hero_hurt",8,2,2},{"hero_win",12,0,0},{"hero_comic",8,1,1},
  {"boxed",12,1,1,2},{"lion",16,1,1,1}};
static const Sheet*sheet(const char*a){for(size_t i=0;i<sizeof SHEETS/sizeof*SHEETS;i++)if(!strcmp(a,SHEETS[i].name))return SHEETS+i;fprintf(stderr,"unknown anim %s\n",a);exit(1);}
static int nframes(const char*a){return sheet(a)->frames;}
static Pose mixP(Pose a,Pose b,float t){Pose r=t<.5f?a:b;int e=r.eyes;float*x=(float*)&a,*y=(float*)&b,*z=(float*)&r;for(size_t i=0;i<sizeof(Pose)/sizeof(float);i++)z[i]=mixf(x[i],y[i],t);r.eyes=e;return r;}
static Pose pose(const char*a,int f);
static Pose heroPose(const char*a,int f,float t){Pose p=base();float s=S(t),k;p.capeWave=t;p.ringZ=-.55f;
  if(!strcmp(a,"idle")){p.bodyRot.x=-1.14f;p.bodyPos=v(0,.76f+.010f*s,-.02f);p.headOff=v(0,-.02f+.008f*s,.32f);p.headRot.y=.10f;p.headRot.x=-.10f;p.squash=1+.015f*s;
    p.foot[0]=v(.52f,.70f,.20f);p.foot[1]=v(-.52f,.70f,.20f);p.foot[2]=v(.29f,.11f,.08f);p.foot[3]=v(-.29f,.11f,.02f);p.capeUp=.30f;p.tail=.04f*s;}
  else if(!strcmp(a,"fly")){p.rootPos=v(0,.36f+.03f*s,0);p.bodyRot.x=-.16f;p.shadow=.55f;p.headOff=v(0,.0f,.04f);p.headRot.x=.06f;
    p.foot[0]=v(.20f,.66f,1.02f);p.foot[1]=v(-.27f,.36f,.30f);p.foot[2]=v(.20f,.34f,-.92f-.03f*s);p.foot[3]=v(-.20f,.28f,-.86f+.03f*s);p.capeUp=(CAT?.52f:.42f)+.06f*s;if(CAT)p.tail=-.10f;for(int i=0;i<2;i++)p.earBack[i]=.75f+.10f*s;}
  else if(!strcmp(a,"strike")&&CAT){k=ss(2,5,(float)f)*ss(12,8,(float)f);p.bodyRot.x=-.95f;p.bodyPos=v(0,.74f,.02f+.12f*k);p.bodyRot.y=-.35f*k;p.headOff=v(0,-.02f,.24f);p.mouth=.5f*k;
    p.foot[0]=v(.34f,.95f,.10f);p.foot[1]=v(-.12f,1.02f-.25f*k,.40f+.45f*k);p.foot[2]=v(.27f,.11f,-.20f);p.foot[3]=v(-.25f,.11f,.32f);p.capeUp=.30f+.5f*k;p.slash=k;p.rootRot.x=.06f*k;}
  else if(!strcmp(a,"strike")){float w=ss(0,3,(float)f)*ss(5,3,(float)f);k=ss(3,5,(float)f)*ss(12,9,(float)f); // the flying headbutt
    p.bodyPos=v(0,.56f-.08f*w+.03f*k,-.16f*w+.10f*k);p.rootPos=v(0,.26f*k,0);p.shadow=1-.35f*k;p.bodyRot.x=.10f*w+.12f*k;p.squash=1-.08f*w-.04f*k;p.headOff=v(0,-.08f*w-.10f*k,.04f+.13f*k);p.headRot.x=.12f*w+.55f*k;
    p.foot[0]=v(.23f,.11f+.22f*k,.38f+.10f*w-.32f*k);p.foot[1]=v(-.23f,.11f+.18f*k,.38f+.10f*w-.26f*k);p.foot[2]=v(.24f,.11f+.10f*k,-.40f-.42f*k);p.foot[3]=v(-.24f,.11f+.05f*k,-.40f-.36f*k);p.capeUp=-.05f*w+.45f*k;for(int i=0;i<2;i++)p.earBack[i]=.05f+.75f*k;}
  else if(!strcmp(a,"special")&&CAT){int c=f/5;if(c>2)c=2;float u=(f-c*5)/5.f,z=f>=15?0:sinf(PI*cl(u*1.15f,0,1));float sg=c==1?1:-1; // three slashes, left and right
    p.rootPos=v(0,.10f*z,0);p.bodyRot.x=-.95f+.12f*z;p.bodyRot.y=sg*.40f*z;p.bodyPos=v(0,.74f,.02f+.14f*z);p.headOff=v(0,-.02f,.24f);p.mouth=.6f*z;p.slash=z;p.side=sg*.8f;
    p.foot[0]=v(.32f,.95f,.10f);p.foot[1]=v(-.32f,.95f,.10f);{int i=sg>0?0:1;p.foot[i]=v((i?-1:1)*.12f,1.02f-.25f*z,.35f+.50f*z);}p.foot[2]=v(.27f,.11f,-.10f+.20f*z*sg);p.foot[3]=v(-.27f,.11f,-.10f-.20f*z*sg);p.capeUp=.30f+.5f*z;}
  else if(!strcmp(a,"special")){float w=ss(0,2,(float)f)*ss(4,2,(float)f),up=ss(2,6,(float)f)*ss(9,7.5f,(float)f),sl=f>=9?ss(16,11,(float)f):0; // up, turn, and down with the bottom first
    p.rootPos=v(0,.40f*up,0);p.shadow=1-.5f*up;p.rootRot.y=PI*.80f*ss(3,7,(float)f)*ss(16,14.5f,(float)f);p.bodyRot.x=-.10f*w-.62f*up-.55f*sl;p.bodyPos=v(0,.56f-.10f*w-.10f*sl,-.02f);p.squash=1-.10f*w-(f==9?.18f:f==10?.10f:0)+.05f*up;
    p.headOff=v(0,.0f,.10f*(up+sl));p.eyes=f>=9&&f<14?2:0;p.mouth=.55f*up;for(int i=0;i<4;i++){p.foot[i].y+=.16f*up;p.foot[i].x*=1+.55f*up;}
    p.foot[2]=mix(p.foot[2],v(.44f,.12f,.10f),sl);p.foot[3]=mix(p.foot[3],v(-.44f,.12f,.10f),sl);p.capeUp=.15f+.75f*up+.25f*sl;p.ringZ=-.10f;p.ring=f>=9&&f<15?(f-8)/5.5f:0;for(int i=0;i<2;i++)p.earBack[i]=.05f-.55f*up+.20f*sl;}
  else if(!strcmp(a,"hurt")){k=f<5?ss(0,1.5f,(float)f+.5f):ss(8,5,(float)f);float air=sinf(PI*cl(f/5.f,0,1));p.rootPos=v(0,.24f*air,-.05f*k);p.rootRot.x=-.42f*k;p.pivot=.45f;p.shadow=1-.2f*air;p.eyes=4;p.mouth=.8f*k;p.headRot.x=-.30f*k;p.headRot.z=.18f*S(f/4.f)*k;
    p.foot[0]=v(.36f,.30f+.25f*k,.52f);p.foot[1]=v(-.36f,.30f+.18f*k,.56f);p.foot[2]=v(.30f,.12f+.14f*k,-.20f);p.foot[3]=v(-.30f,.12f+.08f*k,-.24f);p.capeUp=.35f*k;for(int i=0;i<2;i++){p.earOut[i]=.22f+.30f*k;p.earBack[i]=-.10f*k;}}
  else if(!strcmp(a,"win")){float j=fabsf(S(t)),left=t<.5f?1:0;p.rootPos.y=.16f*j;p.shadow=1-.15f*j;p.bodyRot.x=-1.14f;p.bodyRot.z=(left?-.07f:.07f)*j;p.bodyPos=v(0,.76f,-.02f);p.squash=1-.05f*(j<.2f)+.03f*j;p.headOff=v(0,-.02f,.32f);p.headRot.z=(left?.10f:-.10f)*j;p.eyes=2;p.mouth=.35f+.35f*j;
    V fist=v(.70f,1.44f+.16f*j,.26f),hipHand=v(.52f,.70f,.20f);p.foot[left?0:1]=v(left?fist.x:-fist.x,fist.y,fist.z);p.foot[left?1:0]=v(left?-hipHand.x:hipHand.x,hipHand.y,hipHand.z);p.foot[2]=v(.30f,.11f+.08f*j,.10f);p.foot[3]=v(-.30f,.11f+.08f*j,.0f);p.capeUp=.30f+.30f*j;p.tail=.06f*S(t*2);}
  else if(!strcmp(a,"comic")&&CAT){float cw=p.capeWave;p=pose("sleep",f);p.capeWave=cw;p.capeUp=-.02f;p.tongue=.05f;} // sleeping fist: fast asleep in the middle of a fight
  else if(!strcmp(a,"comic")){p.bodyRot.x=-1.02f;p.bodyPos=v(0,.76f+.012f*s,.06f);p.fat=.40f+.05f*s;p.headOff=v(0,.02f,.26f);p.headRot.x=-.24f;p.eyes=2;p.squash=1+.02f*s; // belly shield
    p.foot[0]=v(.74f,.92f+.05f*s,-.02f);p.foot[1]=v(-.74f,.92f-.05f*s,-.02f);p.foot[2]=v(.34f,.11f,.06f);p.foot[3]=v(-.34f,.11f,.0f);p.capeUp=.25f;}
  return p;}
// In a cardboard box: 0-3 comes up, 4-7 looks around, 8-11 ducks, only the ears stay out.
static Pose boxedPose(int f){Pose p=sitP();float up=f<4?ss(-1,3,(float)f):f<8?1:ss(12,8,(float)f)*.9f+.02f,s=f>=4&&f<8?S((f-4)/4.f):0;
  p.bodyPos=v(0,.40f+.14f*up,-.10f);p.bodyRot.x=-.55f;p.headOff=v(0,-.38f+.46f*up,.02f);p.headRot.y=-.20f+.42f*s;p.headRot.z=.08f*s;p.shake=(f==1||f==9)?.03f:(f==2||f==10)?-.03f:0;
  p.foot[0]=v(.21f,mixf(.24f,.66f,up),.26f+.28f*up);p.foot[1]=v(-.21f,mixf(.24f,.66f,up),.26f+.28f*up);p.foot[2]=v(.25f,.12f,.0f);p.foot[3]=v(-.25f,.12f,.0f);p.eyes=f==7?1:up>.5f?3:0;p.tail=-.04f;for(int i=0;i<2;i++)p.earOut[i]=.22f+.12f*(1-up);return p;}
static Pose lionPose(float t){Pose p=base();float s=S(t),d=S(t*2),hop=fmaxf(0,S(t*2));p.rootPos.y=.14f*hop;p.shadow=1.1f-.15f*hop;p.bodyRot.x=-.10f*s;p.bodyRot.z=.07f*s;p.squash=1+.05f*d;
  p.headOff=v(.05f*s,.05f+.05f*d,.06f);p.headRot.z=.24f*s;p.headRot.x=-.16f*hop+.10f;p.headRot.y=-.10f+.16f*C(t);p.eyes=2;p.tongue=.12f;p.tail=.08f*S(t*2);
  for(int i=0;i<4;i++){float w=fmaxf(0,S(t*2+(i==0||i==3?0:.5f)));p.foot[i].y+=.12f*w;p.foot[i].x*=1.12f;}return p;}
static Pose pose(const char*a,int f){
  int n=nframes(a);float t=(float)f/n;Pose p=base();
  if(!strncmp(a,"hero_",5))return heroPose(a+5,f,t);
  if(!strcmp(a,"boxed"))return boxedPose(f);
  if(!strcmp(a,"lion"))return lionPose(t);
  if(!strcmp(a,"sit_down")||!strcmp(a,"lie_down")){int down=a[0]=='l';float u=ss(0,1,(f+.5f)/n);p=down?mixP(pose("sit",0),pose("sleep",0),u):mixP(pose("idle",0),pose("sit",0),u);
    float dip=sinf(PI*u);p.headOff.y-=.05f*dip;p.squash-=.05f*dip;p.eyes=down?(u>.45f?1:0):0;if(!down){p.foot[2].y+=.05f*dip;p.foot[3].y+=.05f*dip;}return p;}
  if(!strcmp(a,"idle")){p.squash=1+.025f*S(t);p.bodyPos.y+=.008f*S(t);p.bun=.035f*S(t*2);p.tail=.05f*S(t*2);
    p.headOff.y=.018f*S(t+.1f);p.headRot.z=.07f*S(t);p.tongue=.09f+.03f*S(t*3);
    if(f==9)p.eyes=2; if(f==4)p.earBack[0]=.35f; if(f==5)p.earBack[0]=.15f;}
  else if(!strcmp(a,"walk")){
    for(int i=0;i<4;i++){float ph=t+((i==0||i==3)?0:.5f);p.foot[i].z+=.17f*C(ph);p.foot[i].y+=.10f*fmaxf(0,-S(ph));}
    p.bodyPos.y+=.025f*fabsf(S(t));p.bodyRot.z=.09f*S(t);p.bodyRot.y=.05f*C(t);p.bun=.07f*S(t);p.tail=.06f*S(t);
    p.headOff.y=.03f*C(t*2);p.headRot.z=-.06f*S(t);p.tongue=.07f;for(int i=0;i<2;i++)p.earBack[i]=.08f+.08f*S(t*2);}
  else if(!strcmp(a,"run")){
    for(int i=0;i<4;i++){float ph=t+(i<2?0:.45f)+(i&1?.08f:0);p.foot[i].z+=.36f*C(ph);p.foot[i].y+=.06f+.17f*fmaxf(0,-S(ph));}
    p.bodyPos.y+=.09f+.085f*S(t+.15f);p.bodyRot.x=.17f*S(t+.4f);p.squash=1+.07f*S(t+.15f);p.bun=.04f*S(t);
    p.headOff=v(0,-.03f+.05f*S(t+.3f),.08f);p.headRot.x=-.08f+.08f*S(t+.5f);p.tongue=.17f;p.tongueX=.10f+.07f*S(t*2);p.eyes=2;
    for(int i=0;i<2;i++)p.earBack[i]=.85f+.28f*S(t+.6f);p.shadow=.85f-.12f*S(t+.15f);}
  else if(!strcmp(a,"sit")){p=sitP();p.squash=1+.02f*S(t);p.headOff.y+=.015f*S(t);p.tongue=.10f+.03f*S(t*3);p.tail=.07f*S(t*3);
    float k=f>=5&&f<=9?1:(f==4||f==10?.5f:0);p.headRot.z=.30f*k;p.headRot.y=.08f*k;if(f==2)p.eyes=2;}
  else if(!strcmp(a,"sleep")){float b=S(t);p.bodyPos=v(0,.33f+.012f*b,-.05f);p.squash=.90f+.045f*b;p.bodyRot.x=.03f;
    p.foot[0]=v(.31f,.10f,.80f);p.foot[1]=v(-.31f,.10f,.80f);p.foot[2]=v(.36f,.11f,-.98f);p.foot[3]=v(-.36f,.11f,-.98f);
    p.headOff=v(0,-.34f+.012f*b,.16f);p.headRot.x=.03f;p.headRot.z=.10f;p.eyes=1;p.tongue=.05f;p.tongueX=.04f;p.earBack[0]=.35f;p.earBack[1]=.2f;p.earOut[0]=p.earOut[1]=.42f;}
  else if(!strcmp(a,"pawL")||!strcmp(a,"pawR")){int s=a[3]=='L'?0:1;float sg=s?-1:1;p=sitP();
    static const float up[8]={.35f,.85f,1.f,.75f,.15f,.0f,.05f,0};float u=up[f];
    p.foot[s]=v(sg*(.17f+.10f*u),.11f+.72f*u,.36f+.30f*u);if(f==4||f==5){p.foot[s].z=.56f;p.squash=.94f;}
    p.headRot.z=-sg*.20f*u;p.headRot.x=(f==4||f==5)?.14f:-.10f*u;p.eyes=(f>=3&&f<=6)?2:0;p.tongue=.10f;}
  else if(!strcmp(a,"twerk")){float s=S(t*2);p.bodyRot.x=.30f;p.bodyPos=v(0,.55f+.03f*fabsf(s),0);p.bun=.15f*s;p.tail=.11f*s;p.bodyRot.y=-.10f*s;p.bodyRot.z=.13f*s;
    p.foot[0].z=p.foot[1].z=.56f;p.headOff=v(0,-.06f,.02f);p.headRot.y=1.75f;p.headRot.x=-.05f;p.eyes=2;p.tongue=.12f;p.earBack[0]=.15f+.1f*s;p.earBack[1]=.15f-.1f*s;}
  else if(!strcmp(a,"roll")){float r=f<4?f/4.f:f<12?1:1+(f-11)/5.f;r=r<1?ss(0,1,r):r;p.pivot=.45f;p.rootRot.z=PI*r;float on=(f>=3&&f<=12)?1:.4f;
    if(f>=4&&f<12)p.rootRot.z+=.20f*S((f-4)/4.f);
    p.bodyPos.y=.50f;float bk=.5f-.5f*cosf(2*PI*r*.5f*2*.5f);p.headOff=v(0,-.10f-.14f*bk,.10f);p.tongue=.13f;p.eyes=2;p.rootPos.y=.20f*bk;
    for(int i=0;i<4;i++){float w=S((f-4)/4.f+i*.25f);p.foot[i].y+=(.02f+.07f*w)*on;p.foot[i].z+=.09f*w*on;p.foot[i].x*=1+.3f*on;}
    for(int i=0;i<2;i++){p.earOut[i]=.25f+.45f*bk;p.earBack[i]=.2f+.95f*bk;}}
  else if(!strcmp(a,"tumble")){float r=f<2?0:f<9?(f-1)/8.f:1;p.pivot=.60f;p.rootRot.x=2*PI*ss(0,1,r);float air=sinf(PI*cl(r,0,1));p.rootPos=v(0,.18f*air,0);p.eyes=f<9?3:2;
    p.tongue=.14f;p.tongueX=.08f;if(f<10)for(int i=0;i<4;i++){p.foot[i].y+=.10f*air;p.foot[i].z*=1+.4f*air;p.foot[i].x*=1+.3f*air;}
    if(f>=9){p=sitP();p.eyes=(f<13)?3:2;p.squash=f==9?.86f:f==10?1.07f:1;float w=S((f-9)/3.5f)*(16-f)/7.f;p.headRot.z=.38f*w;p.headRot.y=.25f*w;p.tongue=.15f;p.tongueX=.07f;p.earOut[0]=.22f+.4f*fabsf(w);}
    else p.shadow=1-.2f*air;}
  else if(!strcmp(a,"shock")){float j=f<2?0:f<8?sinf(PI*(f-1)/7.f):0;p.eyes=3;p.rootPos.y=.52f*j;p.shadow=1-.45f*j;p.squash=f<2?.88f:f==8?.86f:1+.05f*j;
    if(j>0)for(int i=0;i<4;i++){p.foot[i].x*=1+.7f*j;p.foot[i].z*=1+.35f*j;p.foot[i].y+=.10f*j;}
    for(int i=0;i<2;i++){p.earOut[i]=.22f+.25f*j;p.earBack[i]=-.1f*j;}
    if(f>=8){p.headRot.y=(f<10?.7f:-.5f);p.eyes=f>=10?2:3;p.tongue=f>=10?.1f:0;}}
  else if(!strcmp(a,"dance")){float s=S(t),d=S(t*2);p.bodyRot.x=-1.12f;p.bodyRot.z=.16f*s;p.bodyPos=v(.10f*s,.76f+.07f*fabsf(d),-.02f);p.headOff=v(.03f*s,-.02f,.32f);
    p.squash=1+.04f*d;p.bun=.07f*s;p.tail=.10f*d;p.headRot.z=-.24f*s;p.headRot.y=.15f*s;p.eyes=2;p.tongue=.12f;p.tongueX=.05f*s;
    p.foot[0]=v(.70f+.10f*s,1.02f+.34f*s,.20f);p.foot[1]=v(-.70f+.10f*s,1.02f-.34f*s,.20f);
    p.foot[2]=v(.25f,.11f+.20f*fmaxf(0,-s),.06f+.16f*fmaxf(0,-s));p.foot[3]=v(-.25f,.11f+.20f*fmaxf(0,s),.06f+.16f*fmaxf(0,s));
    for(int i=0;i<2;i++)p.earBack[i]=.15f+.20f*d;}
  else if(!strcmp(a,"scoot")){float u=C(t);p=sitP();p.bodyRot.x=-.72f;p.bodyPos=v(0,.46f,-.10f-.05f*u);p.headOff=v(0,.02f+.02f*u,.17f);p.bun=.03f*S(t*2);
    p.foot[2]=v(.36f,.24f,.42f);p.foot[3]=v(-.36f,.24f,.42f);
    p.foot[0]=v(.17f,.11f+.07f*fmaxf(0,-S(t)),.46f+.13f*u);p.foot[1]=v(-.17f,.11f+.07f*fmaxf(0,-S(t)),.46f+.13f*u);
    p.headRot.x=-.12f*u;p.headRot.z=.10f*S(t);p.eyes=2;p.tongue=.13f;p.tongueX=.04f;p.earBack[0]=p.earBack[1]=.30f+.2f*u;}
  else if(!strcmp(a,"sneeze")){float up=f<8?ss(0,7,(float)f):0;up*=1-.18f*(f==3||f==5);p.eyes=f<2?0:f<11?1:3;p.headRot.x=-.55f*up;p.headOff.y=.05f*up;p.bodyRot.x=-.10f*up;p.mouth=.7f*up;p.squash=1+.04f*up;
    if(f==8||f==9){p.headRot.x=.62f-.1f*(f==9);p.headOff=v(0,-.16f,.12f);p.squash=.84f;p.mouth=1;p.rootPos=v(0,.06f,-.10f);p.bodyRot.x=.14f;for(int i=0;i<2;i++)p.earBack[i]=-.35f;}
    if(f>=10){float k=(16-f)/6.f;p.headRot.x=.25f*k;p.headRot.y=.5f*k*S(f/2.5f);p.earOut[0]=p.earOut[1]=.22f+.35f*k;p.rootPos.z=-.10f*k;p.tongue=f>12?.08f:0;}}
  else if(!strcmp(a,"balloon")){static const float in[8]={.05f,.30f,.22f,.55f,.46f,.80f,.70f,1.f};float g=(f%8)/8.f,k=f<8?in[f]:f<16?1:1-ss(0,8,f-15.f)*.85f;
    p.fat=k;p.shadow=f<6?1:f<8?.6f:.001f;p.eyes=f<16?3:5;p.spin=2*PI*g;p.pivot=.85f;p.bodyPos.y=.56f+.30f*k;p.headOff=v(0,-.06f*k,.26f*k);
    if(f>=8&&f<16){p.rootRot.z=.12f*S(g);p.bodyPos.y+=.02f*C(g);}
    if(f>=16){p.rootRot.z=2*PI*g;p.tongue=.20f;p.tongueX=.14f*S(g*2);p.earBack[0]=p.earBack[1]=.9f;}
    static const float dx[4]={.60f,-.60f,.60f,-.60f},dz[4]={.42f,.42f,-.45f,-.45f};
    for(int i=0;i<4;i++){float w=f>=8?.05f*S(g+i*.25f):0;V to=add(p.bodyPos,mul(norm(v(dx[i],-.62f+w*2,dz[i])),.93f));p.foot[i]=mix(p.foot[i],to,ss(.1f,1,k));}}
  else if(!strcmp(a,"howl")){float k=ss(0,3,(float)f)*ss(0,3,16.f-f);p=sitP();p.headRot.x=-.62f*k;p.headRot.z=.12f*S(t*2)*k;p.headOff.y+=.05f*k;p.squash=1+.05f*k+.02f*S(t*4);
    p.mouth=k*(.85f+.15f*S(t*4));p.eyes=1;p.tail=.06f*S(t*4);for(int i=0;i<2;i++)p.earBack[i]=.05f+.65f*k;}
  else if(!strcmp(a,"dizzy")){p=sitP();p.headRot.z=.34f*S(t);p.headRot.x=.14f*C(t);p.headRot.y=.22f*C(t);p.headOff.x=.07f*S(t);p.bodyRot.z=-.08f*S(t);p.eyes=5;p.spin=-2*PI*t;
    p.tongue=.17f;p.tongueX=-.08f*S(t);p.earOut[0]=.35f+.15f*S(t);p.earOut[1]=.35f-.15f*S(t);}
  else if(!strcmp(a,"dead")){float r=ss(0,6,(float)f);p.pivot=.45f;p.rootRot.z=PI*r+(f==6?.14f:f==7?-.07f:0);p.bodyPos.y=.50f;p.rootPos.y=.20f*r+.12f*sinf(PI*r);
    p.headOff=v(0,-.10f-.14f*r,.10f);p.headRot.y=1.05f*r;p.headRot.x=.12f*r;p.eyes=f<3?3:f<17?4:(f==17||f==19)?0:3;p.tongue=f<3?0:.20f;p.tongueX=.09f*r;
    for(int i=0;i<4;i++){p.foot[i].y-=.10f*r;p.foot[i].x*=1+.15f*r;if(f==13&&i==0)p.foot[i].x+=.10f;}
    for(int i=0;i<2;i++){p.earOut[i]=.25f+.45f*r;p.earBack[i]=.2f+.95f*r;}
    if(f>=17){p.tongue=.06f;p.headRot.y+=f==18?.30f:-.10f;}}
  else if(!strcmp(a,"eat")){float d=S(t*3);p.bodyRot.x=.16f;p.headOff=v(0,-.30f+.035f*d,.14f);p.headRot.x=.30f+.10f*d;p.headRot.z=.07f*S(t);p.mouth=.35f+.35f*d;p.eyes=2;p.bun=.07f*S(t*2);p.tail=.12f*S(t*2);
    p.foot[0].x=.30f;p.foot[1].x=-.30f;p.earBack[0]=p.earBack[1]=.15f+.12f*d;}
  else if(!strcmp(a,"love")){p=sitP();p.headRot.z=.24f*S(t);p.headRot.x=-.16f;p.headOff.y+=.02f*S(t*2);p.eyes=2;p.tongue=.15f;p.tongueX=.05f*S(t);p.tail=.10f*S(t*3);p.bun=.03f*S(t*3);
    p.foot[2]=v(.42f,.24f+.07f*S(t*3),.14f+.09f*C(t*3));p.earBack[0]=.35f+.1f*S(t*3);p.earBack[1]=.35f-.1f*S(t*3);}
  else if(!strcmp(a,"held")){float s=S(t),d=S(t*2);p.bodyRot.x=-1.30f;p.bodyPos=v(0,.80f,-.02f);p.headOff=v(0,.02f,.36f);p.squash=1.06f;p.shadow=.001f;p.eyes=(f==5)?1:3;
    p.headRot.x=.10f;p.headRot.z=.05f*s;p.tail=.08f*d;p.bun=.03f*s;p.tongue=.05f;
    p.foot[0]=v(.36f,.80f+.07f*d,.44f);p.foot[1]=v(-.36f,.80f-.07f*d,.44f);
    p.foot[2]=v(.21f,.12f+.05f*s,.10f+.14f*s);p.foot[3]=v(-.21f,.12f-.05f*s,.10f-.14f*s);
    for(int i=0;i<2;i++){p.earOut[i]=.30f;p.earBack[i]=.35f+.08f*d;}}
  else if(!strcmp(a,"angry")){float s=S(t*3);p.eyes=6;p.mouth=.55f+.35f*S(t*2);
    if(CAT){p.bodyPos=v(.02f*s,.66f,-.04f);p.squash=1.16f;p.bodyRot.x=.10f;p.headOff=v(.015f*s,-.20f,.02f);p.headRot.x=.04f;p.puff=.95f;p.tail=.03f*s;
      p.foot[0].z=.30f;p.foot[1].z=.30f;p.foot[2].z=-.30f;p.foot[3].z=-.30f;for(int i=0;i<2;i++){p.earBack[i]=.75f;p.earOut[i]=.55f;}}
    else{p.bodyRot.x=.26f;p.bodyPos.y=.54f;p.foot[0].z=p.foot[1].z=.58f;p.headOff=v(0,.04f,.05f);p.headRot.x=-.10f-.14f*fmaxf(0,S(t*2));p.bun=.08f*s;p.tail=.10f*s;p.rootPos.y=.05f*fmaxf(0,S(t*2));
      for(int i=0;i<2;i++)p.earBack[i]=.30f+.2f*S(t*2);}}
  else if(!strcmp(a,"box")){float s=S(t*2),u=fmaxf(0,s),w=fmaxf(0,-s);p.bodyRot.x=-1.10f;p.bodyRot.y=.14f*s;p.bodyPos=v(0,.74f+.03f*fabsf(s),-.10f);p.headOff=v(0,-.02f,.24f);p.headRot.x=-.10f+.06f*s;p.headRot.y=.14f*s;p.eyes=6;
    p.foot[0]=v(.24f,1.00f+.18f*u,.38f+.42f*u);p.foot[1]=v(-.24f,1.00f+.18f*w,.38f+.42f*w);p.foot[2]=v(.25f,.11f,.10f+.08f*s);p.foot[3]=v(-.25f,.11f,.10f-.08f*s);p.tail=.06f*s;p.bun=.04f*s;p.mouth=.3f;
    for(int i=0;i<2;i++)p.earBack[i]=.45f+.1f*s;}
  else if(!strcmp(a,"crawl")){ // the cat stalks, the corgi follows a scent
    for(int i=0;i<4;i++){float ph=t+((i==0||i==3)?0:.5f);p.foot[i].z+=.13f*C(ph);p.foot[i].y+=.07f*fmaxf(0,-S(ph));}
    p.bodyRot.z=.05f*S(t);
    if(CAT){p.bodyPos.y=.43f+.012f*S(t*2);p.squash=.92f;p.headOff=v(0,-.24f,.12f);p.headRot.x=-.04f;p.bun=.06f*S(t*2);p.tail=.05f*S(t);for(int i=0;i<2;i++){p.earBack[i]=.30f;p.earOut[i]=.35f;}}
    else{p.bodyRot.x=.13f;p.headOff=v(.03f*S(t),-.33f+.03f*S(t*3),.13f);p.headRot.x=.40f;p.headRot.y=.14f*S(t);p.tail=.10f*S(t*2);p.bun=.05f*S(t*2);for(int i=0;i<2;i++)p.earBack[i]=-.10f+.06f*S(t*3);}}
  else if(!strcmp(a,"stretch")){float k=ss(0,3,(float)f)*ss(9,7,(float)f),b=ss(8,10,(float)f)*ss(16,13,(float)f);
    p.bodyRot.x=.36f*k-.12f*b;p.bodyPos=v(0,.56f-.02f*k,-.10f*k+.16f*b);p.foot[0].z=p.foot[1].z=.38f+.36f*k+.05f*b;p.headOff=v(0,.10f*k,.03f*k);p.headRot.x=-.34f*k-.20f*b;p.squash=1-.05f*k;
    p.foot[2].z=-.40f-.34f*b;p.foot[3].z=-.40f-(f<12?.10f:.34f)*b;p.eyes=k+b>.25f?1:0;p.mouth=.95f*k;p.tail=.05f*S(t*4)*k;for(int i=0;i<2;i++)p.earBack[i]=.05f+.55f*fmaxf(k,b);}
  else if(!strcmp(a,"yawn")){float k=ss(1,4,(float)f)*ss(11,8,(float)f);p=sitP();p.headRot.x=-.34f*k;p.headRot.z=.10f*k;p.mouth=1.25f*k;p.eyes=k>.2f?1:0;p.squash=1+.05f*k;p.headOff.y+=.04f*k;for(int i=0;i<2;i++)p.earBack[i]=.05f+.60f*k;}
  else if(!strcmp(a,"groom")){p=sitP();p.eyes=1;
    if(CAT){float u=S(t*2);p.foot[0]=v(.10f,.76f+.07f*u,.66f);p.headRot.x=.20f+.13f*u;p.headRot.y=.16f;p.headRot.z=-.10f;p.tongue=.10f+.03f*u;p.tail=.06f*S(t);}
    else{float u=S(t*4);p.foot[2]=v(.50f,.86f+.07f*u,.28f+.06f*C(t*4));p.bodyRot.z=.14f;p.headRot.z=-.36f+.03f*u;p.headRot.y=.10f;p.eyes=2;p.tongue=.10f;p.earOut[0]=.40f+.10f*u;}}
  else if(!strcmp(a,"lounge")){float b=S(t);
    if(CAT){p.bodyPos=v(0,.345f+.010f*b,-.02f);p.squash=.95f+.02f*b;p.headOff=v(0,-.06f+.010f*b,.0f);p.foot[0]=v(.15f,.09f,.40f);p.foot[1]=v(-.15f,.09f,.40f);p.foot[2]=v(.24f,.09f,-.30f);p.foot[3]=v(-.24f,.09f,-.30f);p.eyes=f>=7&&f<=9?1:0;p.tail=.12f*S(t);p.headRot.z=.05f*b;}
    else{p.bodyPos=v(0,.33f+.010f*b,-.05f);p.squash=.92f+.03f*b;p.foot[0]=v(.27f,.10f,.78f);p.foot[1]=v(-.27f,.10f,.78f);p.foot[2]=v(.36f,.11f,-.98f);p.foot[3]=v(-.36f,.11f,-.98f);
      p.headOff=v(0,-.06f+.012f*b,.12f);p.headRot.z=.10f*S(t);p.eyes=f==8?1:0;p.tongue=.12f+.03f*S(t*3);p.tail=.08f*S(t*3);p.bun=.04f*S(t*3);}}
  else if(!strcmp(a,"dig")){float s=S(t*2),u=fmaxf(0,s),w=fmaxf(0,-s);
    if(CAT){p.foot[0]=v(.17f,.11f+.15f*u,.50f);p.foot[1]=v(-.17f,.11f+.15f*w,.50f);p.bodyRot.x=.12f;p.bodyRot.z=.06f*s;p.headOff=v(0,-.04f,.04f);p.headRot.z=.08f*s;p.eyes=1;p.tail=.10f*S(t);p.bun=.04f*s;}
    else{p.bodyRot.x=.30f;p.bodyPos.y=.55f;p.foot[0]=v(.18f,.11f+.18f*u,.62f-.30f*u);p.foot[1]=v(-.18f,.11f+.18f*w,.62f-.30f*w);p.headOff=v(0,-.16f+.03f*s,.10f);p.headRot.x=.28f;p.headRot.z=.10f*s;p.eyes=2;p.tongue=.14f;p.bun=.09f*s;p.tail=.12f*s;for(int i=0;i<2;i++)p.earBack[i]=.25f+.2f*s;}}
  else if(!strcmp(a,"beg")){float s=S(t),d=S(t*2);p.bodyRot.x=-1.05f;p.bodyRot.z=.05f*s;p.bodyPos=v(.03f*s,.58f+.02f*fabsf(d),-.06f);p.headOff=v(0,.0f,.27f);p.headRot.x=-.12f;p.headRot.z=.16f*s;p.eyes=0;p.tail=.08f*S(t*3);
    p.foot[0]=v(.15f,.84f+.07f*d,.46f);p.foot[1]=v(-.15f,.84f+.07f*d,.46f);p.foot[2]=v(.33f,.10f,.24f);p.foot[3]=v(-.33f,.10f,.24f);p.tongue=CAT?0:.09f;p.mouth=CAT?.45f+.45f*S(t*2):0;for(int i=0;i<2;i++)p.earBack[i]=.25f+.1f*d;}
  if(CAT){if(p.tongue>.14f)p.tongue=.14f;p.tongueX+=.03f;} // always a little blep
  return p;
}
static float dep[N*N],col[N*N*3],dist[N*N],nz[N*N];static unsigned char mask[N*N],ids[N*N];
static float img[N*N*4];
static void render(float th,unsigned char*out){
  float ph=.36f,cy=cosf(ph),sy=sinf(ph);M Y=rot(0,th,0);V up=v(0,cy,-sy),fw=v(0,sy,cy),rt=v(1,0,0);
  V L=norm(add(add(mul(rt,-.35f),mul(up,.75f)),mul(fw,.62f)));
  V rd=mtv(Y,mul(fw,-1));
  float px=SPAN/N;
  for(int y=0;y<N;y++)for(int x=0;x<N;x++){int i=y*N+x;float u=(x+.5f-N/2.f)*px,w=(N*.80f-(y+.5f))*px;
    mask[i]=0;dep[i]=-9;ids[i]=9;V ow=add(add(mul(rt,u),mul(up,w)),mul(fw,3));V o=mtv(Y,ow);
    float t=0;int hit=0;for(int k=0;k<90;k++){float d=map(add(o,mul(rd,t)),0);if(d<.0025f){hit=1;break;}t+=d*.85f;if(t>5.5f)break;}
    // shadow on the ground plane
    float gt=ow.y/fw.y;V g=mtv(Y,sub(ow,mul(fw,gt)));float sd=len(v(g.x/(.56f*P.shadow),(g.z-.08f)/(.86f*P.shadow),0));
    float sh=.30f*ss(1.08f,.45f,sd)*P.shadow;
    img[i*4]=.12f*sh;img[i*4+1]=.08f*sh;img[i*4+2]=.10f*sh;img[i*4+3]=sh;
    if(!hit)continue;
    V p=add(o,mul(rd,t));Hit h;map(p,&h);float e=.004f;
    V n=norm(v(map(add(p,v(e,0,0)),0)-map(sub(p,v(e,0,0)),0),map(add(p,v(0,e,0)),0)-map(sub(p,v(0,e,0)),0),map(add(p,v(0,0,e)),0)-map(sub(p,v(0,0,e)),0)));
    V nw=mv(Y,n);V c=paint(h);
    float dl=dot(nw,L)*.5f+.5f;float ao=cl(map(add(p,mul(n,.12f)),0)/.12f,0,1);
    float lit=.35f*ss(.40f,.52f,dl)+.65f*ss(.10f,.85f,dl);lit*=mixf(.62f,1,ao);
    V shade=h.id==7||h.id==9||h.id==14||h.id==16?v(c.x*.62f,c.y*.60f,c.z*.72f):v(c.x*.80f,c.y*.66f,c.z*.68f);V r=mix(shade,c,h.id==11?1:lit);if((HERO||LION)&&(h.id==9||h.id==8||h.id==17))r=add(r,mul(v(1,1,1),.38f*ss(.955f,.985f,dot(nw,norm(add(L,fw))))));
    float sp=ss(.93f,.99f,dot(nw,norm(add(L,fw))));r=add(r,mul(v(1,.95f,.85f),.06f*sp));
    mask[i]=1;dep[i]=-t;ids[i]=h.id;col[i*3]=r.x;col[i*3+1]=r.y;col[i*3+2]=r.z;nz[i]=dot(nw,fw);}
  // interior creases: darken where depth jumps
  for(int y=3;y<N-3;y++)for(int x=3;x<N-3;x++){int i=y*N+x;if(!mask[i])continue;float m=0;
    static const int ox[8]={3,-3,0,0,2,-2,2,-2},oy[8]={0,0,3,-3,2,2,-2,-2};
    for(int k=0;k<8;k++){int j=i+oy[k]*N+ox[k];if(mask[j])m=fmaxf(m,dep[j]-dep[i]);}
    float e=ss(.07f,.13f,m)*.80f;V c=mix(v(col[i*3],col[i*3+1],col[i*3+2]),v(.40f,.20f,.11f),e);
    img[i*4]=c.x;img[i*4+1]=c.y;img[i*4+2]=c.z;img[i*4+3]=1;}
  for(int i=0;i<N*N;i++)if(mask[i]&&img[i*4+3]<1){img[i*4]=col[i*3];img[i*4+1]=col[i*3+1];img[i*4+2]=col[i*3+2];img[i*4+3]=1;}
  for(int i=0;i<N*N;i++)dist[i]=mask[i]?0:1e4f;
  for(int y=1;y<N-1;y++)for(int x=1;x<N-1;x++){int i=y*N+x;float d=dist[i];d=fminf(d,dist[i-1]+1);d=fminf(d,dist[i-N]+1);d=fminf(d,dist[i-N-1]+1.4142f);d=fminf(d,dist[i-N+1]+1.4142f);dist[i]=d;}
  for(int y=N-2;y>0;y--)for(int x=N-2;x>0;x--){int i=y*N+x;float d=dist[i];d=fminf(d,dist[i+1]+1);d=fminf(d,dist[i+N]+1);d=fminf(d,dist[i+N+1]+1.4142f);d=fminf(d,dist[i+N-1]+1.4142f);dist[i]=d;}
  float r1=1.7f*N/240,r2=4.2f*N/240;
  for(int i=0;i<N*N;i++)if(!mask[i]&&dist[i]<r2){float*q=img+i*4;if(dist[i]<r1){q[0]=.36f;q[1]=.19f;q[2]=.12f;}else q[0]=q[1]=q[2]=1;q[3]=1;}
  for(int y=0;y<CELL;y++)for(int x=0;x<CELL;x++){float s[4]={0};for(int a=0;a<SS;a++)for(int b=0;b<SS;b++)for(int k=0;k<4;k++)s[k]+=img[((y*SS+a)*N+x*SS+b)*4+k];
    unsigned char*o=out+(y*CELL+x)*4;float A=s[3]/(SS*SS);for(int k=0;k<3;k++)o[k]=(unsigned char)(255*cl(A>0?s[k]/s[3]:0,0,1)+.5f);o[3]=(unsigned char)(255*A+.5f);}
}
// Stills for the Windows control panel, in the order of Trick.menu.
static const struct{const char*name;int dir,frame;}THUMBS[]={{"dance",0,4},{"twerk",7,2},{"howl",1,5},{"walk",4,2},{"run",2,0},{"run",6,0},{"balloon",1,9},
  {"dead",3,10},{"scoot",3,2},{"sneeze",2,8},{"shock",1,4},{"roll",4,7},{"tumble",3,5},{"eat",2,2},{"sleep",2,0}};
static int thumbs(const char*path){int n=sizeof THUMBS/sizeof*THUMBS,W=n*CELL;unsigned char*out=calloc(W*CELL,4),*cell=malloc(CELL*CELL*4);
  for(int i=0;i<n;i++){P=pose(THUMBS[i].name,THUMBS[i].frame);setup();render(THUMBS[i].dir*PI/8,cell);
    for(int y=0;y<CELL;y++)memcpy(out+(y*W+i*CELL)*4,cell+y*CELL*4,CELL*4);}
  write_png(path,out,W,CELL);return 0;}
static void beHero(void){HERO=1;if(CAT){SUIT=v(.36f,.20f,.56f);CAPE=v(.98f,.42f,.62f);GLOW=v(1.f,.80f,.92f);}else{SUIT=v(.10f,.19f,.47f);CAPE=v(.22f,.78f,.95f);GLOW=v(.62f,.95f,1.f);}}
static void beCat(void){CAT=1;ORANGE=v(.66f,.68f,.77f);DEEP=v(.42f,.43f,.54f);}
static void look(int row,int f){P=pose("sit",0);float y=(-40.f+15.f*row)*PI/180-PI/8,x=f==0?-.36f:f==1?-.02f:.26f; // up, level, down
  P.headRot=v(x,y,.05f*(row-4)/4.f);P.bodyRot.y=.12f*y;P.headOff.x=.05f*sinf(y);P.headOff.y+=f==0?.03f:f==2?-.03f:0;if(f==0)P.earBack[0]=P.earBack[1]=.22f;}
int main(int c,char**a){if(c>2&&!strcmp(a[1],"cat_thumbs")){beCat();return thumbs(a[2]);}
  if(c>2&&!strcmp(a[1],"thumbs"))return thumbs(a[2]);
  if(c<3){for(size_t i=0;i<sizeof SHEETS/sizeof*SHEETS;i++)if(SHEETS[i].who!=2)puts(SHEETS[i].name);for(size_t i=0;i<sizeof SHEETS/sizeof*SHEETS;i++)if(SHEETS[i].who!=1)printf("cat_%s\n",SHEETS[i].name);return 0;}
  const char*an=a[1];if(!strncmp(an,"cat_",4)){beCat();an+=4;}if(!strncmp(an,"hero_",5))beHero();BOXED=!strcmp(an,"boxed");LION=!strcmp(an,"lion");int looks=!strcmp(an,"look");int d0=c>3?atoi(a[3]):sheet(an)->dir0,d1=c>4?atoi(a[4]):c>3?d0:sheet(an)->dir1,only=c>5?atoi(a[5]):-1;int n=nframes(an);
  int f0=only>=0?only:0,f1=only>=0?only+1:n,W=(f1-f0)*CELL,H=(d1-d0+1)*CELL;unsigned char*out=calloc(W*H,4),*cell=malloc(CELL*CELL*4);
  for(int d=d0;d<=d1;d++)for(int f=f0;f<f1;f++){if(looks)look(d,f);else P=pose(an,f);setup();render((looks?1:d)*PI/8,cell);
    for(int y=0;y<CELL;y++)memcpy(out+((d-d0)*CELL+y)*W*4+(f-f0)*CELL*4,cell+y*CELL*4,CELL*4);}
  write_png(a[2],out,W,H);printf("%s %d %d\n",an,W,H);return 0;}
