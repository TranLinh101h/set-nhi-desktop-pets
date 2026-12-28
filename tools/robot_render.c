// Sprite renderer for Set Nhi, the chibi warrior robot: every form is a list of solid shapes, raymarched and toon-shaded into sheets.
// Build: cc -O3 -march=native -ffast-math robot_render.c -o robot -lm -lz
// Usage: render                       lists the sheets
//        render <form_anim> <out.png> bakes one (rows = view directions 0..8 in 22.5 degree steps, 0 = facing the viewer; columns = frames)
//        render contact <out.png>     one still of every form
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
#ifndef SPAN
#define SPAN 2.9f
#endif
#define PI 3.14159265f
typedef struct{float x,y,z;}V; typedef struct{V a,b,c;}M;
static inline V v(float x,float y,float z){V r={x,y,z};return r;}
static inline V add(V a,V b){return v(a.x+b.x,a.y+b.y,a.z+b.z);}
static inline V sub(V a,V b){return v(a.x-b.x,a.y-b.y,a.z-b.z);}
static inline V mul(V a,float s){return v(a.x*s,a.y*s,a.z*s);}
static inline float dot(V a,V b){return a.x*b.x+a.y*b.y+a.z*b.z;}
static inline float len(V a){return sqrtf(dot(a,a));}
static inline float len2(float x,float y){return sqrtf(x*x+y*y);}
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
static float S(float t){return sinf(2*PI*t);} static float C(float t){return cosf(2*PI*t);}

// ---- shapes ----
enum{NAVY,BLUE,STEEL,INK,CYAN,YELLOW,RED,WHITE,GREEN,ORANGE,TOAST,CRUST,LAMP,FIRE,BEAM,PINK,PURPLE,TEAL,ICE,GRAPE};
static const struct{V c;float glow;}PAL[]={{{.11f,.19f,.48f},0},{{.20f,.36f,.78f},0},{{.70f,.77f,.88f},0},{{.05f,.07f,.17f},0},{{.40f,.94f,1.f},1},{{1.f,.79f,.24f},0},
  {{.96f,.33f,.33f},0},{{.96f,.98f,1.f},0},{{.30f,.80f,.55f},0},{{1.f,.56f,.22f},0},{{.97f,.80f,.52f},0},{{.74f,.45f,.20f},0},{{1.f,.91f,.52f},.75f},{{1.f,.55f,.15f},1},{{.72f,.97f,1.f},1},{{1.f,.55f,.70f},.6f},{{.55f,.36f,.88f},0},{{.12f,.68f,.72f},0},{{.70f,.92f,1.f},.35f},{{.80f,.55f,1.f},1}};
enum{ELL,BOX,CYL,CAP,TOR,CONE};
typedef struct{int type,col;V p;M r;V s;float k,R;}Prim; // k = rounding, R = bounding radius
typedef struct{V p;M r;}F;
static Prim prims[220];static int np;static float shadow;
static F at(F f,V p,M r){F o={add(f.p,mv(f.r,p)),mm(f.r,r)};return o;}
static void put(int type,F f,V p,M r,V s,float k,float R,int col){if(np>=220){fprintf(stderr,"too many shapes\n");exit(1);}F g=at(f,p,r);Prim q={type,col,g.p,g.r,s,k,R};prims[np++]=q;}
#define I0 rot(0,0,0)
#define AX rot(0,0,PI/2) /* cylinder along x */
#define AZ rot(PI/2,0,0) /* cylinder along z */
static void ell(F f,V p,V s,int c){put(ELL,f,p,I0,s,0,fmaxf(s.x,fmaxf(s.y,s.z)),c);}
static void ellr(F f,V p,M r,V s,int c){put(ELL,f,p,r,s,0,fmaxf(s.x,fmaxf(s.y,s.z)),c);}
static void ball(F f,V p,float r,int c){ell(f,p,v(r,r,r),c);}
static void box(F f,V p,M r,V h,float k,int c){put(BOX,f,p,r,h,fminf(k,fminf(h.x,fminf(h.y,h.z))),len(h),c);} // h = half size including rounding
static void cyl(F f,V p,M r,float rad,float h,float k,int c){put(CYL,f,p,r,v(rad,h,0),fminf(k,fminf(rad,h)),len2(rad,h),c);}
static void tor(F f,V p,M r,float R,float t,int c){put(TOR,f,p,r,v(R,t,0),0,R+t,c);}
static void cone(F f,V p,M r,float r1,float r2,float h,float k,int c){put(CONE,f,p,r,v(r1,h,r2),k,len2(fmaxf(r1,r2),h)+k,c);} // r1 at the bottom
static void cap(F f,V a,V b,float ra,float rb,int c){ // capsule between two points
  V d=sub(b,a);float l=len(d);V y=l>1e-5f?mul(d,1/l):v(0,1,0),t=fabsf(y.y)<.9f?v(0,1,0):v(1,0,0);
  V x=norm(v(y.y*t.z-y.z*t.y,y.z*t.x-y.x*t.z,y.x*t.y-y.y*t.x)),z=v(x.y*y.z-x.z*y.y,x.z*y.x-x.x*y.z,x.x*y.y-x.y*y.x);
  M r={{x.x,y.x,z.x},{x.y,y.y,z.y},{x.z,y.z,z.z}};put(CAP,f,mul(add(a,b),.5f),r,v(ra,l/2,rb),0,l/2+fmaxf(ra,rb),c);}
static float sd(const Prim*q,V w){V p=mtv(q->r,sub(w,q->p));V s=q->s;
  switch(q->type){
  case ELL:{V a=v(p.x/s.x,p.y/s.y,p.z/s.z),b=v(a.x/s.x,a.y/s.y,a.z/s.z);float k=len(a);return k<1e-4f?-fminf(s.x,fminf(s.y,s.z)):k*(k-1)/(len(b)+1e-6f);}
  case BOX:{V d=v(fabsf(p.x)-s.x+q->k,fabsf(p.y)-s.y+q->k,fabsf(p.z)-s.z+q->k);return len(v(fmaxf(d.x,0),fmaxf(d.y,0),fmaxf(d.z,0)))+fminf(fmaxf(d.x,fmaxf(d.y,d.z)),0)-q->k;}
  case CYL:{float a=len2(p.x,p.z)-s.x+q->k,b=fabsf(p.y)-s.y+q->k;return len2(fmaxf(a,0),fmaxf(b,0))+fminf(fmaxf(a,b),0)-q->k;}
  case CAP:{float h=cl((p.y+s.y)/(2*s.y+1e-6f),0,1);return len(v(p.x,p.y-mixf(-s.y,s.y,h),p.z))-mixf(s.x,s.z,h);}
  case TOR:return len2(len2(p.x,p.z)-s.x,p.y)-s.y;
  default:{float r=len2(p.x,p.z),h=s.y,r1=s.x,r2=s.z;float cx=r-fminf(r,p.y<0?r1:r2),cy=fabsf(p.y)-h,k2x=r2-r1,k2y=2*h;
    float t=cl(((r2-r)*k2x+(h-p.y)*k2y)/(k2x*k2x+k2y*k2y),0,1);float bx=r-r2+k2x*t,by=p.y-h+k2y*t;float g=(bx<0&&cy<0)?-1:1;
    return g*sqrtf(fminf(cx*cx+cy*cy,bx*bx+by*by))-q->k;}
  }}
static int act[220],na; // shapes the current ray can reach
static float map(V p,int*id){float d=9;int b=0;for(int i=0;i<na;i++){const Prim*q=prims+act[i];V w=sub(p,q->p);float m=d+q->R;if(m>0&&dot(w,w)>m*m)continue;float e=sd(q,p);if(e<d){d=e;b=act[i];}}if(id)*id=b;return d;}


// ---- the warrior ----
enum{OPEN,SHUT,HAPPY,WIDE,ANGRY};
static void eyes(F f,float s,int kind,int c){ // f: centre of the face, z out
  for(int i=-1;i<=1;i+=2){V o=v(i*.135f*s,0,0);
    if(kind==OPEN){ell(f,o,v(.062f*s,.075f*s,.028f*s),c);cap(f,add(o,v(-i*.065f*s,.045f*s,.012f*s)),add(o,v(i*.075f*s,.085f*s,.0f)),.026f*s,.020f*s,INK);}
    else if(kind==WIDE)ell(f,o,v(.072f*s,.092f*s,.028f*s),c);
    else if(kind==SHUT)cap(f,add(o,v(-.055f*s,-.01f*s,0)),add(o,v(.055f*s,-.01f*s,0)),.017f*s,.017f*s,c);
    else if(kind==HAPPY){cap(f,add(o,v(-.058f*s,-.025f*s,0)),add(o,v(0,.04f*s,0)),.021f*s,.021f*s,c);cap(f,add(o,v(.058f*s,-.025f*s,0)),add(o,v(0,.04f*s,0)),.021f*s,.021f*s,c);}
    else{cap(f,add(o,v(-i*.060f*s,-.025f*s,0)),add(o,v(i*.062f*s,.042f*s,0)),.032f*s,.026f*s,c);}}}
static void bolt(F f,V p,float s,int c){F g=at(f,p,I0);cap(g,v(.03f*s,.10f*s,0),v(-.035f*s,.0f,0),.022f*s,.022f*s,c);cap(g,v(-.035f*s,.0f,0),v(.035f*s,.0f,0),.022f*s,.022f*s,c);cap(g,v(.035f*s,.0f,0),v(-.03f*s,-.10f*s,0),.022f*s,.012f*s,c);}
static void flame(F f,V p,M r,float s,float t){F g=at(f,p,r);float k=1+.22f*S(t*3)+.10f*S(t*5+.2f);cone(g,v(0,.15f*s*k,0),I0,.11f*s,.01f,.15f*s*k,.03f*s,FIRE);cone(g,v(0,.08f*s*k,.03f*s),I0,.07f*s,.01f,.09f*s*k,.035f*s,LAMP);}
static void blade(F w,float l,float wd,int c){ // along +y from the hand
  cap(w,v(0,-.12f,0),v(0,.07f,0),.030f,.030f,INK);box(w,v(0,.10f,0),I0,v(.13f,.030f,.045f),.025f,YELLOW);box(w,v(0,.12f+l/2,0),I0,v(wd,l/2,.022f),.02f,c);ellr(w,v(0,.12f+l,0),I0,v(wd,.11f,.022f),c);box(w,v(0,.12f+l*.46f,0),I0,v(wd*.32f,l*.42f,.032f),.01f,WHITE);}
static void gem(F f,V p,M r,float s,int c){F g=at(f,p,r);cone(g,v(0,.5f*s,0),I0,.42f*s,.02f,.5f*s,.015f,c);cone(g,v(0,-.22f*s,0),I0,.05f*s,.42f*s,.22f*s,.015f,c);}
static void trailArc(F g,V c,M r,float R,float a0,float a1,float w,int col){F q=at(g,c,r);V p=v(R*sinf(a0),R*cosf(a0),0);for(int i=1;i<=9;i++){float u=i/9.f,an=mixf(a0,a1,u);V n=v(R*sinf(an),R*cosf(an),0);cap(q,p,n,w*sinf(PI*(u-.10f)*.95f)+.006f,w*sinf(PI*u*.95f)+.006f,col);p=n;}}

enum{F_SPARK,F_SWORD,F_SHIELD,F_BOW,F_HAMMER,F_SPEAR,F_NINJA,F_PILOT,F_CANNON,F_MAGE,F_ICE,F_FIRE,F_DRILL,F_DRUMS,F_TURTLE,F_HERALD,NF};
static const char*FORMS[]={"spark","sword","shield","bow","hammer","spear","ninja","pilot","cannon","mage","ice","fire","drill","drums","turtle","herald"};
static const struct{int main,trim;}LOOK[NF]={{BLUE,YELLOW},{RED,YELLOW},{STEEL,YELLOW},{GREEN,YELLOW},{ORANGE,STEEL},{TEAL,WHITE},{PURPLE,INK},{WHITE,RED},{ORANGE,INK},{PURPLE,YELLOW},{ICE,WHITE},{RED,ORANGE},{YELLOW,INK},{PINK,WHITE},{GREEN,TOAST},{YELLOW,RED}};
enum{IDLE,MOVE,ACT,SLEEP,HELD,DANCE};
static F root0(float yaw,float back){F f={{0,0,back},rot(0,yaw,0)};return f;}
static float hit(float a,float b,float c,float d,float t){return ss(a,b,t)*ss(d,c,t);} // up between a and b, down between c and d

static void hero(int form,int a,float t,int f){
  int A=LOOK[form].main,T=LOOK[form].trim;float s=S(t),d=S(t*2);
  int flies=form==F_PILOT||form==F_MAGE;
  // pose
  V R=v(.53f,.45f+.015f*s,.16f),Lh=v(-.53f,.45f-.015f*s,.14f);M WR=rot(.18f,0,-.22f),WL=rot(.18f,0,.22f);
  float bob=.014f*s,hop=0,stride=0,pitch=0,roll=0,twist=0,yaw=0,hp=0,hy=.14f*S(t),hr=.03f*s,back=0,power=0;int e=OPEN;shadow=1;
  if(a==IDLE&&f==(form?6:8))e=SHUT;
  if(a==MOVE){stride=1;bob=.040f*fabsf(s);pitch=.13f;roll=.05f*s;hy=0;R=v(.50f,.47f+.05f*fabsf(s),.02f-.22f*C(t));Lh=v(-.50f,.47f+.05f*fabsf(s),.02f+.22f*C(t));WR=rot(-.35f,0,-.25f);WL=rot(-.35f,0,.25f);e=ANGRY;}
  if(a==SLEEP){bob=-.10f+.014f*s;hp=.34f;hr=.12f;hy=0;e=SHUT;R=v(.42f,.26f,.24f);Lh=v(-.42f,.26f,.24f);}
  if(a==HELD){hop=.10f;shadow=.001f;bob=.16f;e=WIDE;R=v(.62f,.82f+.10f*d,.14f);Lh=v(-.62f,.82f-.10f*d,.14f);roll=.05f*s;stride=.55f;}
  if(a==DANCE){bob=.05f*fabsf(d);roll=.13f*s;hr=-.20f*s;e=HAPPY;R=v(.60f,.82f+.36f*s,.18f);Lh=v(-.60f,.82f-.36f*s,.18f);hop=.05f*fabsf(d);}
  if(a==ACT){hy=0;e=ANGRY;switch(form){
    case F_SPARK:{power=hit(.10f,.45f,.80f,.98f,t);R=v(mixf(.53f,.20f,power),mixf(.45f,1.62f,power),.12f);Lh=v(-.56f,.40f,.18f);hp=-.18f*power;hop=.03f*power*fabsf(S(t*5));break;}
    case F_SWORD:{float w=hit(.05f,.25f,.75f,.95f,t);yaw=4*PI*ss(.20f,.80f,t);R=v(.60f+.06f*w,.62f,.10f);Lh=v(-.60f-.06f*w,.62f,.10f);WR=rot(mixf(.18f,.0f,w),0,mixf(-.22f,-1.45f,w));WL=rot(mixf(.18f,0,w),0,mixf(.22f,1.45f,w));hop=.10f*sinf(PI*cl((t-.2f)/.6f,0,1));power=hit(.22f,.32f,.68f,.80f,t);break;}
    case F_SHIELD:{float w=hit(.10f,.30f,.70f,.92f,t);Lh=v(-.18f*w-.40f*(1-w),.52f,.20f+.36f*w);back=.10f*w;pitch=.16f*w;power=hit(.28f,.36f,.55f,.75f,t);break;}
    case F_BOW:{float w=hit(.05f,.35f,.62f,.90f,t),pull=ss(.20f,.50f,t)*(t<.56f);yaw=-.95f*w;Lh=v(-.62f,.74f,.10f);R=v(mixf(-.40f,.34f,pull)*w+.50f*(1-w),mixf(.45f,.76f,w),.16f);power=pull;hy=-.5f*w;break;}
    case F_HAMMER:{float u=hit(.05f,.35f,.42f,.55f,t),h=ss(.42f,.55f,t)*ss(1.f,.82f,t);R=v(.30f,.55f+.85f*u-.10f*h,.20f-.15f*u+.30f*h);Lh=v(-.26f,.50f+.80f*u-.10f*h,.22f-.15f*u+.28f*h);WR=rot(-.75f*u+1.75f*h+.18f*(1-u)*(1-h),0,.0f);hop=.16f*u;pitch=.28f*h-.14f*u;power=h;break;}
    case F_SPEAR:{float w=hit(.05f,.25f,.80f,.95f,t),j=fmaxf(0,S(t*2.f-.25f))*w;R=v(.42f,.62f,.05f+.48f*j);WR=rot(mixf(.18f,1.48f,w),0,-.10f);pitch=.14f*j;twist=-.30f*j;power=j;break;}
    case F_NINJA:{float th=hit(.25f,.42f,.55f,.80f,t);R=v(.40f-.10f*th,.85f+.12f*th,-.05f+.60f*th);Lh=v(-.20f,.66f,.36f);hop=.20f*sinf(PI*t);yaw=-2*PI*ss(.02f,.40f,t);power=ss(.40f,.44f,t)*ss(1,.9f,t);break;}
    case F_PILOT:{roll=2*PI*ss(.10f,.90f,t);R=v(.62f,.60f,.0f);Lh=v(-.62f,.60f,.0f);power=1;e=HAPPY;break;}
    case F_CANNON:{float w=hit(.05f,.25f,.80f,.95f,t);R=v(.48f,.44f,.26f);Lh=v(-.48f,.44f,.26f);back=-.10f*(hit(.30f,.34f,.36f,.50f,t)+hit(.58f,.62f,.64f,.78f,t));pitch=.08f*w+back*1.2f;power=hit(.28f,.33f,.38f,.50f,t)+hit(.56f,.61f,.66f,.78f,t);break;}
    case F_MAGE:{float w=hit(.08f,.30f,.80f,.96f,t);R=v(.52f,.50f+.50f*w,.20f);WR=rot(.10f,0,-.12f+.10f*d*w);Lh=v(-.58f,.50f+.42f*w,.24f);power=w;e=HAPPY;break;}
    case F_ICE:{float w=hit(.08f,.30f,.70f,.94f,t);R=v(.56f,.50f+.18f*w,.10f+.32f*w);Lh=v(-.56f,.50f+.18f*w,.10f+.32f*w);power=w;hop=.05f*w;break;}
    case F_FIRE:{float u=fmaxf(0,S(t*3)),w=fmaxf(0,-S(t*3));R=v(.34f-.10f*u,.60f+.06f*u,.18f+.52f*u);Lh=v(-.34f+.10f*w,.60f+.06f*w,.18f+.52f*w);twist=.30f*(w-u);pitch=.10f;power=1;break;}
    case F_DRILL:{float w=hit(.08f,.28f,.82f,.96f,t);R=v(.40f,.56f+.012f*S(t*8)*w,.20f+.30f*w);pitch=.16f*w;roll=.015f*S(t*8)*w;power=w;break;}
    case F_DRUMS:{float u=fmaxf(0,S(t*2)),w=fmaxf(0,-S(t*2));R=v(.40f,.72f+.32f*w-.10f*u,.36f);Lh=v(-.40f,.72f+.32f*u-.10f*w,.36f);WR=rot(1.05f-.8f*w,0,.35f);WL=rot(1.05f-.8f*u,0,-.35f);bob=.04f*fabsf(d);hr=.14f*s;e=HAPPY;power=fmaxf(u,w);break;}
    case F_TURTLE:{float w=hit(.05f,.25f,.80f,.96f,t);yaw=4*PI*ss(.20f,.82f,t);bob=-.16f*w;hp=.30f*w;R=v(.34f,.44f,.34f);Lh=v(-.34f,.44f,.34f);power=w;e=t>.2f&&t<.8f?SHUT:HAPPY;break;}
    case F_HERALD:{float w=hit(.06f,.20f,.86f,.97f,t);R=v(mixf(.53f,.14f,w),mixf(.45f,.93f,w),mixf(.16f,.52f,w));WR=rot(mixf(.18f,1.20f,w),0,mixf(-.22f,.0f,w));Lh=v(-.56f,.44f,.10f);hp=-.12f*w;roll=.05f*S(t*4)*w;hop=.04f*w*fabsf(S(t*4));power=w;e=w>.5f?WIDE:HAPPY;break;}
  }}
  if(flies&&a<=ACT){shadow=.001f;hop=.18f+.03f*s;if(a==MOVE){pitch=form==F_PILOT?.62f:.24f;bob=0;stride=0;if(form==F_PILOT){R=v(.60f,.56f,-.06f);Lh=v(-.60f,.56f,-.06f);}else R=v(.54f,.60f,.20f);}}
  if(form==F_SHIELD&&a==MOVE)Lh=v(-.46f,.50f,.26f);
  if(form==F_HAMMER&&a==MOVE){R=v(.42f,.66f,.02f);WR=rot(-1.0f,0,-.2f);} // over the shoulder
  if(form==F_SPEAR&&a==MOVE)WR=rot(1.05f,0,-.08f);
  F G=root0(yaw,back);F W=G;if(flies&&(pitch||roll)&&a!=IDLE){W=at(G,v(0,.62f,0),rot(pitch,0,roll));W=at(W,v(0,-.62f,0),I0);pitch=0;roll=0;}
  // legs
  float hipY=.36f+hop+bob;
  for(int i=0;i<2;i++){float sg=i?-1:1,ph=t+(i?.5f:0);V ft=v(sg*.20f,.095f+hop+.12f*stride*fmaxf(0,-S(ph)),.03f+.19f*stride*C(ph));if(flies&&a!=HELD){ft.x=sg*.16f;ft.y-=.02f+.02f*S(t+i*.4f);ft.z=-.10f-.06f*i;}if(a==SLEEP)ft=v(sg*.24f,.10f,.30f);
    cap(W,v(sg*.15f,hipY,0),add(ft,v(0,.07f,-.03f)),.075f,.070f,INK);box(W,add(ft,v(0,.055f,-.02f)),I0,v(.105f,.105f,.110f),.06f,NAVY);box(W,ft,I0,v(.130f,.080f,.175f),.06f,NAVY);box(W,add(ft,v(0,-.052f,.0f)),I0,v(.138f,.032f,.185f),.03f,A);box(W,add(ft,v(0,.10f,.085f)),rot(-.2f,0,0),v(.060f,.060f,.030f),.025f,T);}
  // torso
  F B=at(W,v(0,.54f+bob+hop,0),rot(pitch,twist,roll));
  box(B,v(0,-.02f,0),I0,v(.24f,.20f,.18f),.11f,NAVY);box(B,v(0,.065f,.045f),I0,v(.27f,.125f,.185f),.08f,BLUE);box(B,v(0,-.165f,0),I0,v(.225f,.045f,.185f),.03f,INK);box(B,v(0,-.165f,.175f),I0,v(.055f,.045f,.025f),.02f,T);
  for(int i=-1;i<=1;i+=2){box(B,v(i*.165f,.085f,.205f),rot(0,i*.25f,-i*.35f),v(.090f,.060f,.030f),.025f,A);box(B,v(i*.165f,-.245f,.09f),rot(-.28f,0,i*.14f),v(.085f,.085f,.028f),.025f,A);}
  cyl(B,v(0,.04f,.225f),AZ,.080f,.030f,.02f,T);if(form==F_SPARK)bolt(B,v(0,.04f,.262f),.62f,CYAN);else ball(B,v(0,.04f,.235f),.052f,CYAN);
  // scarf of light
  if(form!=F_TURTLE&&form!=F_PILOT&&form!=F_CANNON){int sc=form==F_SPARK?CYAN:A;tor(B,v(0,.215f,0),I0,.165f,.052f,sc);for(int k=0;k<2;k++){V p=v((k?-.07f:.07f),.20f,-.17f);for(int i=1;i<=3;i++){float u=i/3.f,sp=a==MOVE?1:.45f;V n=add(p,v((k?-.05f:.05f)+.05f*S(t+u*.5f+k*.3f),-.11f+.09f*sp+.04f*S(t*(a==MOVE?2:1)+u*.4f+k*.2f),-.09f-.08f*sp));cap(B,p,n,.050f-.010f*i,.044f-.010f*i,sc);p=n;}}}
  // arms: shoulders belong to the torso, hands to the world
  F HR,HL;for(int i=0;i<2;i++){float sg=i?-1:1;V h=i?Lh:R;h.y+=hop+(a==MOVE||a==IDLE?bob:0);
    V sh=add(B.p,mv(B.r,v(sg*.335f,.115f,0)));V hw=add(W.p,mv(W.r,h));V el=add(mul(add(sh,hw),.5f),mv(W.r,v(sg*.055f,-.035f,-.035f)));F Z={{0,0,0},I0};
    cap(Z,sh,el,.056f,.052f,INK);cap(Z,el,hw,.066f,.088f,NAVY);{F g={mix(el,hw,.55f),W.r};ball(g,v(0,0,0),.098f,A);}ball(Z,hw,.100f,NAVY);
    F P=at(B,v(sg*.375f,.165f,0),rot(0,0,-sg*.30f));float big=form==F_HAMMER||form==F_SHIELD||form==F_DRILL?1.22f:form==F_NINJA?.82f:1;ell(P,v(0,0,0),v(.165f*big,.125f*big,.170f*big),A);ell(P,v(0,-.045f*big,0),v(.175f*big,.060f*big,.180f*big),T);if(form==F_SPARK)gem(P,v(sg*.06f,.12f,0),rot(0,0,-sg*.5f),.13f,CYAN);
    F q={hw,mm(W.r,i?WL:WR)};if(i)HL=q;else HR=q;}
  // head: helmet, dark visor, eyes
  F H=at(B,v(0,.525f,.01f),rot(hp,hy,hr));
  box(H,v(0,.01f,-.01f),I0,v(.43f,.33f,.36f),.25f,NAVY);box(H,v(0,-.035f,.275f),I0,v(.325f,.175f,.10f),.10f,INK);F E=at(H,v(0,-.045f,.372f),I0);eyes(E,1.12f,e,form==F_FIRE?FIRE:form==F_MAGE||form==F_NINJA?GRAPE:CYAN);
  for(int i=-1;i<=1;i+=2){box(H,v(i*.165f,.135f,.335f),rot(-.20f,i*.18f,i*.20f),v(.175f,.052f,.045f),.04f,A); // brow plates
    box(H,v(i*.330f,-.165f,.215f),rot(0,i*.45f,i*.30f),v(.075f,.125f,.105f),.05f,A);cyl(H,v(i*.430f,-.01f,-.02f),AX,.115f,.045f,.03f,T);cyl(H,v(i*.470f,-.01f,-.02f),AX,.062f,.022f,.02f,CYAN);}
  box(H,v(0,-.235f,.275f),I0,v(.115f,.050f,.085f),.04f,NAVY);
  // what makes each form
  switch(form){
  case F_SPARK:{ // one jagged lightning crest, swept back to one side
    V p=v(0,.22f,.24f);V q[4]={v(.05f,.46f,.14f),v(-.06f,.48f,.04f),v(.03f,.74f,-.10f),v(0,0,0)};for(int i=0;i<3;i++){cap(H,p,q[i],.055f-.014f*i,.046f-.014f*i,YELLOW);p=q[i];}
    if(power>.05f){V hd=R;hd.y+=hop;F g=at(W,hd,I0);ball(g,v(0,.17f,0),.12f*power+.02f*power*S(t*6),CYAN);ball(g,v(0,.17f,.03f),.075f*power,WHITE);for(int k=0;k<4;k++){float w=2*PI*(k/4.f+t);V p0=v(0,.17f,0);for(int i=1;i<=3;i++){float r=.10f*i*power;V n=v(r*cosf(w+.35f*((i+f)%2?1:-1)),.17f+r*sinf(w+.35f*((i+f)%2?1:-1)),0);cap(g,p0,n,.016f,.012f,CYAN);p0=n;}}}break;}
  case F_SWORD:{for(int i=-1;i<=1;i+=2)cap(H,v(i*.10f,.30f,.12f),v(i*.20f,.52f,-.14f),.050f,.012f,A);blade(HR,.62f,.055f,CYAN);blade(HL,.62f,.055f,CYAN);if(power>.1f)for(int k=0;k<2;k++)trailArc(W,v(0,.62f+hop,0),rot(PI/2,0,0),1.02f,k*PI+.35f,k*PI+1.9f,.055f*power,BEAM);break;}
  case F_SHIELD:{box(H,v(0,.33f,-.02f),I0,v(.045f,.11f,.27f),.04f,A);F K=HL;K.r=W.r;box(K,v(-.02f,.03f,.13f),rot(0,-.10f,0),v(.27f,.36f,.050f),.05f,STEEL);box(K,v(-.02f,.03f,.165f),rot(0,-.10f,0),v(.215f,.300f,.040f),.04f,NAVY);bolt(K,v(-.025f,.04f,.215f),1.9f,YELLOW);blade(HR,.36f,.060f,STEEL);if(power>.05f)for(int k=0;k<3;k++)tor(K,v(0,.03f,.22f+.09f*k*power),rot(PI/2,0,0),.20f+.11f*k*power,.018f,BEAM);break;}
  case F_BOW:{cone(H,v(0,.34f,-.10f),rot(-.55f,0,0),.24f,.02f,.16f,.04f,A);cap(H,v(.26f,.22f,.05f),v(.40f,.52f,-.18f),.030f,.045f,YELLOW);F K=HL;K.r=a==ACT?mm(W.r,rot(0,PI/2,0)):mm(W.r,rot(0,.5f,0)); // bow in the y-z plane of K
    F Q=a==ACT?at(K,v(0,0,0),rot(0,PI,0)):K;V p=v(0,-.50f,-.17f);for(int i=1;i<=8;i++){float u=-1+i/4.f;V n=v(0,.50f*u,.05f-.22f*u*u);cap(Q,p,n,.032f,.032f,i<2||i>7?YELLOW:A);p=n;}float pl=a==ACT?.62f*power:0;cap(Q,v(0,.50f,-.17f),v(0,.02f,-.17f-pl),.010f,.010f,CYAN);cap(Q,v(0,-.50f,-.17f),v(0,.02f,-.17f-pl),.010f,.010f,CYAN);
    if(a==ACT&&t>.2f&&t<.80f){float fly=t<.56f?-pl:(t-.56f)*3.2f;cap(Q,v(0,.02f,-.15f+fly),v(0,.02f,.35f+fly),.018f,.018f,CYAN);cone(Q,v(0,.02f,.40f+fly),rot(PI/2,0,0),.06f,.005f,.07f,.01f,YELLOW);}
    cyl(B,v(.12f,.05f,-.27f),rot(0,0,-.35f),.085f,.22f,.03f,CRUST);for(int i=0;i<3;i++)cap(B,v(.17f+i*.045f,.24f,-.27f-.02f*i),v(.21f+i*.045f,.38f,-.27f-.02f*i),.014f,.028f,i%2?WHITE:YELLOW);break;}
  case F_HAMMER:{for(int i=-1;i<=1;i+=2){cap(H,v(i*.36f,.17f,.02f),v(i*.55f,.25f,.06f),.075f,.055f,STEEL);cap(H,v(i*.55f,.25f,.06f),v(i*.56f,.46f,.10f),.055f,.012f,STEEL);}
    cap(HR,v(0,-.22f,0),v(0,.52f,0),.036f,.036f,CRUST);box(HR,v(0,.60f,0),I0,v(.17f,.15f,.27f),.05f,STEEL);for(int i=-1;i<=1;i+=2)box(HR,v(0,.60f,i*.25f),I0,v(.195f,.175f,.055f),.04f,A);bolt(at(HR,v(.18f,.60f,0),rot(0,PI/2,0)),v(0,0,0),1.1f,CYAN);
    if(power>.3f)for(int k=0;k<8;k++){float w=2*PI*k/8;float r=.25f+.30f*ss(.52f,.80f,t);V p=v(r*sinf(w),.06f+.12f*sinf(PI*cl((t-.52f)/.35f,0,1)),.72f+r*.6f*cosf(w));ball(W,p,.055f*power,k%2?TOAST:CRUST);}break;}
  case F_SPEAR:{cap(H,v(0,.28f,.14f),v(0,.56f,-.06f),.055f,.030f,A);cap(H,v(0,.56f,-.06f),v(0,.50f,-.38f),.085f,.02f,WHITE);
    cap(HR,v(0,-.55f,0),v(0,.62f,0),.028f,.028f,NAVY);cone(HR,v(0,.80f,0),I0,.10f,.006f,.18f,.012f,CYAN);tor(HR,v(0,.62f,0),I0,.07f,.028f,YELLOW);for(int i=-1;i<=1;i+=2)cap(HR,v(0,.60f,0),v(i*.16f,.76f,0),.028f,.008f,YELLOW);
    if(power>.2f)for(int k=0;k<3;k++){float w=2*PI*(k/3.f+t*2);cap(HR,v(.17f*cosf(w),.35f,.17f*sinf(w)),v(.10f*cosf(w),.98f*power,.10f*sinf(w)),.012f,.026f*power,BEAM);}break;}
  case F_NINJA:{box(H,v(0,.13f,.0f),I0,v(.445f,.060f,.385f),.05f,A);for(int i=0;i<2;i++)cap(H,v(0,.13f,-.38f),v((i?-.10f:.12f)+.05f*S(t+i*.3f),.02f-.16f*i+(a==MOVE?.10f:0),-.68f),.050f,.030f,A);box(H,v(0,.14f,.38f),I0,v(.12f,.055f,.03f),.02f,STEEL);box(H,v(0,-.165f,.335f),I0,v(.27f,.080f,.075f),.06f,A);
    blade(at(B,v(-.10f,-.02f,-.27f),rot(0,0,.65f)),.52f,.040f,STEEL);{int gone=a==ACT&&t>.44f;F K=HR;V p=v(0,.05f,.10f);if(gone){K.p=add(W.p,mv(W.r,v(.30f,.95f+hop*0,.62f+(t-.44f)*1.5f)));K.r=W.r;p=v(0,0,0);}if(!gone||t<.9f){F q=at(K,p,rot(gone?1.2f:0,0,t*(a==ACT?8*PI:0)));cyl(q,v(0,0,0),AZ,.055f,.025f,.01f,INK);for(int i=0;i<4;i++){F z=at(q,v(0,0,0),rot(0,0,i*PI/2));cone(z,v(0,.12f,0),I0,.060f,.004f,.09f,.010f,CYAN);}}}break;}
  case F_PILOT:{box(H,v(0,.19f,.31f),rot(-.35f,0,0),v(.24f,.075f,.050f),.05f,YELLOW);box(H,v(0,.31f,-.06f),I0,v(.055f,.075f,.26f),.05f,RED);
    box(B,v(0,.02f,-.25f),I0,v(.20f,.19f,.10f),.07f,STEEL);for(int i=-1;i<=1;i+=2){F K=at(B,v(i*.17f,.08f,-.28f),rot(.10f,-i*(.12f+.06f*s),i*(-.10f+.10f*s)));box(K,v(i*.34f,.10f,0),rot(0,0,i*.32f),v(.33f,.085f,.028f),.025f,WHITE);box(K,v(i*.56f,.12f,.0f),rot(0,0,i*.32f),v(.13f,.092f,.032f),.025f,RED);box(K,v(i*.26f,-.02f,0),rot(0,0,i*.12f),v(.22f,.055f,.024f),.02f,BLUE);
      cone(B,v(i*.11f,-.19f,-.26f),I0,.085f,.06f,.05f,.02f,INK);flame(B,v(i*.11f,-.24f,-.26f),rot(PI,0,0),a==IDLE?.8f:1.35f,t+(i>0?.1f:0));}break;}
  case F_CANNON:{box(H,v(0,.32f,.0f),I0,v(.20f,.055f,.22f),.04f,A);cyl(H,v(.20f,.12f,.36f),AZ,.085f,.05f,.02f,STEEL);cyl(H,v(.20f,.12f,.39f),AZ,.055f,.03f,.02f,RED);
    box(B,v(0,.10f,-.27f),I0,v(.25f,.20f,.10f),.06f,STEEL);for(int i=-1;i<=1;i+=2){F K=at(B,v(i*.44f,.36f,-.12f),rot(PI/2-.06f,0,0));cap(B,v(i*.2f,.16f,-.27f),v(i*.44f,.32f,-.15f),.05f,.05f,INK);cyl(K,v(0,.10f,0),I0,.135f,.26f,.05f,NAVY);cyl(K,v(0,.34f,0),I0,.155f,.055f,.03f,A);cyl(K,v(0,.385f,0),I0,.095f,.03f,.01f,INK);cyl(K,v(0,-.10f,0),I0,.145f,.035f,.02f,A);
      int me=(t<.53f)==(i>0);if(a==ACT&&me&&power>.05f){ball(K,v(0,.50f,0),.17f*power,FIRE);ball(K,v(0,.56f,0),.11f*power,LAMP);}else if(a==ACT)ball(K,v(0,.40f,0),.05f,CYAN);}break;}
  case F_MAGE:{cyl(H,v(0,.235f,-.01f),rot(-.08f,0,0),.56f,.030f,.025f,A);tor(H,v(0,.275f,-.01f),rot(-.08f,0,0),.31f,.045f,YELLOW);cone(H,v(0,.42f,-.03f),rot(-.12f,0,0),.31f,.14f,.15f,.03f,A);cap(H,v(0,.58f,-.06f),v(.10f+.03f*s,.78f,-.16f),.135f,.05f,A);ball(H,v(.12f+.03f*s,.82f,-.18f),.060f,YELLOW);
    cap(HR,v(0,-.46f,0),v(0,.44f,0),.030f,.034f,CRUST);tor(HR,v(0,.58f,0),rot(PI/2,0,0),.13f,.030f,YELLOW);ball(HR,v(0,.58f,0),.085f+.045f*power,GRAPE);if(power>.1f){for(int k=0;k<6;k++){float w=2*PI*(k/6.f+t);ball(W,v(.80f*cosf(w),.62f+hop+.10f*S(t*2+k*.2f),.80f*sinf(w)),.050f*power,k%2?GRAPE:LAMP);}}break;}
  case F_ICE:{for(int i=-2;i<=2;i++)gem(H,v(i*.13f,.33f-.03f*i*i,.06f),rot(-.15f,0,-i*.28f),.26f-.045f*abs(i),ICE);for(int i=-1;i<=1;i+=2)gem(B,v(i*.40f,.30f,0),rot(0,0,-i*.4f),.22f,ICE);for(int i=0;i<2;i++){F K=i?HL:HR;gem(K,v(0,.10f,.06f),rot(.5f,0,0),.18f+.10f*power,ICE);}
    if(power>.05f)for(int k=0;k<7;k++){float w=-1.35f+k*.45f;gem(W,v(.86f*sinf(w),.10f*power,.72f*cosf(w)),rot(.35f*cosf(w),0,-.45f*sinf(w)),(.24f+.10f*(k%2))*power,ICE);}break;}
  case F_FIRE:{for(int i=-1;i<=1;i++)flame(H,v(i*.13f,.27f,-.02f),rot(-.35f,0,-i*.40f),1.25f-.30f*abs(i),t+i*.15f);for(int i=0;i<2;i++){F K=i?HL:HR;F g={K.p,W.r};box(g,v(0,0,.03f),I0,v(.135f,.125f,.145f),.07f,RED);box(g,v(0,.0f,.155f),I0,v(.10f,.05f,.035f),.03f,YELLOW);flame(g,v(0,.08f,-.02f),rot(a==ACT?-1.1f:-.2f,0,0),a==ACT?1.25f:.75f,t+i*.2f);}break;}
  case F_DRILL:{ell(H,v(0,.13f,-.02f),v(.50f,.33f,.45f),A);cyl(H,v(0,.13f,.0f),I0,.53f,.030f,.025f,A);cyl(H,v(0,.31f,.37f),rot(PI/2-.4f,0,0),.095f,.05f,.03f,STEEL);ell(H,v(0,.33f,.41f),v(.070f,.070f,.04f),LAMP);
    F K={HR.p,mm(W.r,rot(a==ACT?PI/2:PI/2+.35f,0,0))};cyl(K,v(0,.04f,0),I0,.165f,.07f,.03f,INK);cyl(K,v(0,.12f,0),I0,.175f,.035f,.02f,A);cone(K,v(0,.34f,0),I0,.155f,.012f,.20f,.018f,STEEL);for(int i=0;i<15;i++){float u=i/15.f,r=mixf(.170f,.03f,u),q=(a==IDLE?0:2*PI*t*(a==ACT?3:1))+u*2*PI*2.1f;ball(K,v(r*cosf(q),.16f+.36f*u,r*sinf(q)),.034f*(1-.4f*u),YELLOW);}
    if(power>.2f)for(int k=0;k<5;k++){float w=t*7+k*1.3f;ball(W,add(R,v(.16f*sinf(w*2),.10f*cosf(w*3),.62f+.05f*sinf(w))),.030f,k%2?LAMP:FIRE);}break;}
  case F_DRUMS:{tor(H,v(0,.08f,-.02f),rot(PI/2,0,0),.47f,.045f,A);for(int i=-1;i<=1;i+=2){cyl(H,v(i*.47f,-.01f,-.02f),AX,.165f,.070f,.05f,A);cyl(H,v(i*.53f,-.01f,-.02f),AX,.110f,.030f,.02f,WHITE);}
    F K=at(B,v(0,-.10f,.44f),rot(.35f,0,0));float th=1+.06f*power;cyl(K,v(0,0,0),I0,.29f*th,.14f,.03f,NAVY);cyl(K,v(0,.13f,0),I0,.30f*th,.030f,.02f,YELLOW);cyl(K,v(0,-.12f,0),I0,.30f*th,.030f,.02f,YELLOW);cyl(K,v(0,.15f,0),I0,.265f*th,.022f,.01f,WHITE);cap(B,v(.26f,.12f,.14f),v(.27f,-.04f,.34f),.022f,.022f,INK);cap(B,v(-.26f,.12f,.14f),v(-.27f,-.04f,.34f),.022f,.022f,INK);
    for(int i=0;i<2;i++){F q=i?HL:HR;cap(q,v(0,-.10f,0),v(0,.30f,0),.020f,.018f,TOAST);ball(q,v(0,.32f,0),.045f,RED);}break;}
  case F_TURTLE:{ell(H,v(0,.25f,-.02f),v(.26f,.10f,.27f),A);ell(B,v(0,.02f,-.24f),v(.42f,.44f,.25f),A);tor(B,v(0,.02f,-.20f),rot(PI/2,0,0),.41f,.055f,T);for(int i=0;i<7;i++){float w=i*PI/3,r=i<6?.23f:0;ellr(B,v(r*sinf(w),.02f+r*cosf(w),i<6?-.42f:-.47f),I0,v(.095f,.095f,.045f),i<6?NAVY:CYAN);}
    for(int i=0;i<2;i++){F K={(i?HL:HR).p,W.r};ell(K,v(0,.02f,.08f),v(.17f,.20f,.055f),A);ell(K,v(0,.02f,.12f),v(.105f,.13f,.035f),T);}if(power>.5f&&t>.22f&&t<.8f)tor(W,v(0,.45f,0),I0,.78f,.022f,BEAM);break;}
  default:{ // HERALD, the herald
    cap(H,v(0,.30f,.10f),v(0,.44f,-.02f),.050f,.050f,YELLOW);for(int i=0;i<3;i++)cap(H,v(0,.44f,-.02f),v((i-1)*.10f+.02f*s,.72f-.06f*abs(i-1),-.20f-.04f*i),.050f,.055f,RED);
    cap(HR,v(0,-.16f,0),v(0,.34f,0),.026f,.034f,YELLOW);cone(HR,v(0,.42f,0),I0,.04f,.165f,.10f,.015f,YELLOW);cyl(HR,v(0,.525f,0),I0,.150f,.014f,.01f,INK);for(int i=0;i<3;i++)cap(HR,v(0,.02f+.08f*i,0),v(0,.02f+.08f*i,.07f),.020f,.024f,STEEL);
    cap(HL,v(0,-.42f,0),v(0,.78f,0),.026f,.026f,STEEL);ball(HL,v(0,.82f,0),.050f,YELLOW);V p=v(-.02f,.60f,0);for(int i=1;i<=4;i++){V n=v(-.02f-.11f*i,.60f+.025f*S(t*(a==IDLE?1:2)-i*.22f),.05f*S(t*(a==IDLE?1:2)-i*.22f));box(HL,mul(add(p,n),.5f),rot(0,0,0),v(.075f,.135f,.020f),.018f,RED);p=n;}bolt(HL,v(-.24f,.60f,.05f),1.2f,YELLOW);
    if(power>.3f)for(int k=0;k<3;k++){float u=fmodf(t*3+k/3.f,1);tor(HR,v(0,.62f+.28f*u,0),I0,.12f+.20f*u,.020f*(1-u)+.004f,BEAM);}}
  }
}
// The bugs he fights: round glitchy beetles, three kinds.
static void bug(int k,int a,float t){
  int shell=k==0?RED:k==1?GREEN:PURPLE,trim=k==0?ORANGE:k==1?YELLOW:PINK;shadow=.85f;int hurt=a==ACT;float s=S(t),d=S(t*2);
  F G={v(0,hurt?.10f:0,0),I0};F B=at(G,v(0,.40f+(hurt?0:.025f*fabsf(d)),0),hurt?rot(-.5f+.25f*d,0,.55f*S(t)):rot(.04f*s,0,.07f*s));
  ell(B,v(0,.04f,-.06f),v(.44f,.36f,.44f),shell);ell(B,v(0,-.06f,.02f),v(.39f,.26f,.42f),INK);box(B,v(0,.22f,-.14f),rot(.35f,0,0),v(.014f,.20f,.34f),.012f,INK);
  static const float sx[5]={.22f,-.24f,.16f,-.14f,.30f},sy[5]={.27f,.24f,.33f,.34f,.13f},sz[5]={.05f,-.02f,-.24f,-.26f,-.20f};for(int i=0;i<5;i++)ball(B,v(sx[i],sy[i],sz[i]),.075f+.015f*(i%2),trim);
  for(int i=-1;i<=1;i+=2){V e=v(i*.15f,.06f,.37f);ball(B,e,.120f,WHITE);if(hurt){cap(B,add(e,v(-.055f,-.055f,.10f)),add(e,v(.055f,.055f,.10f)),.020f,.020f,INK);cap(B,add(e,v(-.055f,.055f,.10f)),add(e,v(.055f,-.055f,.10f)),.020f,.020f,INK);}
    else{ball(B,add(e,v(-i*.025f,-.01f,.075f)),.058f,INK);cap(B,add(e,v(-i*.10f,.055f,.075f)),add(e,v(i*.10f,.125f,.045f)),.034f,.034f,shell);}
    V an=v(i*.20f+.03f*s,.52f,.16f);cap(B,v(i*.10f,.30f,.20f),an,.022f,.018f,INK);box(B,add(an,v(0,.04f,0)),rot(t*2*PI,.6f,0),v(.050f,.050f,.050f),.008f,i>0?CYAN:PINK);cone(B,v(i*.075f,-.17f,.38f),rot(PI,0,0),.034f,.004f,.045f,.006f,WHITE);
    for(int j=0;j<3;j++){float ph=t*2+j*.33f+(i>0?0:.5f);V h=v(i*.30f,-.10f,.18f-.20f*j),f=v(i*(.52f+.05f*(j==1)),hurt?-.05f+.10f*S(ph):-.36f+.09f*fmaxf(0,-S(ph)),.24f-.26f*j+(hurt?0:.09f*C(ph)));V kn=add(mul(add(h,f),.5f),v(i*.05f,.10f,0));cap(B,h,kn,.040f,.036f,INK);cap(B,kn,f,.036f,.030f,INK);}}
  if(k==0)cap(B,v(0,.26f,.30f),v(0,.50f,.42f),.060f,.012f,YELLOW);
  if(k==1)for(int i=-1;i<=1;i++)cone(B,v(i*.17f,.40f-.05f*abs(i),-.10f),rot(-.3f,0,-i*.4f),.060f,.006f,.085f,.010f,YELLOW);
  if(k==2)for(int i=-1;i<=1;i+=2)ellr(B,v(i*.44f,.32f+.05f*d,-.20f),rot(.2f,0,-i*(.75f+.35f*d)),v(.10f,.26f,.025f),ICE);
  for(int i=0;i<4;i++){float w=2*PI*(i/4.f+t*.5f*(i%2?1:-1));float h=.022f+.012f*(i%2);box(G,v(.66f*cosf(w),.50f+.20f*sinf(w*2+i),.40f*sinf(w)),I0,v(h,h,h),.004f,i%2?CYAN:PINK);}
}

// The rogue office machines (enemy robots). k: 0 printer, 1 vacuum, 2 alarm clock (boss). a: MOVE, ACT, HELD = hit
enum{ROGUE=100};
static void badEyes(F f,float s,int hurt){for(int i=-1;i<=1;i+=2){V o=v(i*.150f*s,0,0);
  if(hurt){cap(f,add(o,v(-.05f*s,-.05f*s,0)),add(o,v(.05f*s,.05f*s,0)),.018f*s,.018f*s,FIRE);cap(f,add(o,v(-.05f*s,.05f*s,0)),add(o,v(.05f*s,-.05f*s,0)),.018f*s,.018f*s,FIRE);}
  else{ell(f,o,v(.072f*s,.060f*s,.030f*s),FIRE);ell(f,add(o,v(-i*.012f*s,-.006f*s,.018f*s)),v(.026f*s,.030f*s,.020f*s),LAMP);cap(f,add(o,v(-i*.085f*s,.022f*s,.022f*s)),add(o,v(i*.090f*s,.088f*s,.010f*s)),.030f*s,.024f*s,INK);}}}
static void leg(F G,V a,V b,int c){cap(G,a,b,.050f,.045f,INK);box(G,add(b,v(0,-.02f,.03f)),I0,v(.105f,.060f,.145f),.05f,c);}
static void rogue(int k,int a,float t){
  int act=a==ACT,hurt=a==HELD;float s=S(t),d=S(t*2),w=act?hit(.10f,.40f,.70f,.95f,t):0;shadow=1;
  F G={v(0,hurt?.08f:0,0),I0};
  if(k==0){ // printer: spits crumpled paper
    F B=at(G,v(0,.60f+.03f*fabsf(d),-.04f*w),rot(hurt?-.22f:.05f+.10f*w,0,hurt?.20f*s:.05f*s));
    for(int i=-1;i<=1;i+=2)leg(G,v(i*.25f,.34f,0),v(i*.28f,.09f+.09f*fmaxf(0,-S(t+(i>0?0:.5f))),.03f+.13f*C(t+(i>0?0:.5f))),RED);
    box(B,v(0,.0f,0),I0,v(.50f,.30f,.38f),.09f,STEEL);box(B,v(0,-.235f,.0f),I0,v(.515f,.075f,.395f),.05f,NAVY);box(B,v(0,.295f,-.04f),I0,v(.44f,.060f,.30f),.05f,NAVY);
    box(B,v(0,.40f,-.24f),rot(-.35f,0,0),v(.30f,.24f,.018f),.012f,WHITE);box(B,v(.03f,.44f,-.27f),rot(-.42f,0,.06f),v(.30f,.24f,.014f),.010f,TOAST); // paper tray
    box(B,v(0,.085f,.365f),I0,v(.42f,.125f,.035f),.03f,INK);F E=at(B,v(0,.085f,.405f),I0);badEyes(E,1.15f,hurt);
    box(B,v(0,-.115f,.380f),I0,v(.34f,.070f,.030f),.025f,INK);for(int i=-3;i<=3;i++)cone(B,v(i*.085f,-.075f,.41f),rot(PI,0,0),.030f,.004f,.030f,.004f,WHITE);
    V p=v(0,-.13f,.38f);for(int i=1;i<=5;i++){float u=i/5.f;V n=v(.02f*S(t+u),-.13f-.10f*u*u-.10f*u*(1-w)+.10f*w*u,.38f+.36f*u*(1+.4f*w));box(B,mul(add(p,n),.5f),rot(.45f*u*(1-w),0,0),v(.235f,.012f,.055f),.008f,i%2?WHITE:STEEL);p=n;}
    ball(B,v(.40f,.355f,.12f),.040f,RED);ball(B,v(.29f,.355f,.12f),.030f,YELLOW);
    for(int i=-1;i<=1;i+=2){V sh=v(i*.50f,.02f,.05f),hd=v(i*(.72f-.05f*w),-.10f+.36f*w+.05f*s*i,.26f+.10f*w);cap(B,sh,hd,.050f,.050f,INK);ball(B,hd,.105f,RED);}
    if(w>.05f)for(int i=0;i<3;i++){float u=fmodf(t*1.6f+i*.33f,1);ell(B,v(.10f*(i-1),.02f+.45f*u-.55f*u*u,.55f+.55f*u),v(.085f,.075f,.080f),WHITE);}
  }else if(k==1){ // robot vacuum: low disc, whirling brushes
    F B=at(G,v(0,.27f+.012f*S(t*4),0),rot(hurt?-.30f:.02f-.10f*w,0,hurt?.25f*s:.03f*s));
    cyl(B,v(0,0,0),I0,.62f,.150f,.07f,NAVY);cyl(B,v(0,.10f,0),I0,.56f,.085f,.06f,PURPLE);cyl(B,v(0,-.07f,0),I0,.645f,.050f,.03f,STEEL);
    cyl(B,v(0,.20f,-.14f),I0,.22f,.070f,.05f,INK);cyl(B,v(0,.27f,-.14f),I0,.15f,.030f,.02f,YELLOW);
    F E=at(B,v(0,.175f,.43f),rot(-.55f,0,0));box(E,v(0,0,-.015f),I0,v(.31f,.105f,.040f),.04f,INK);badEyes(at(E,v(0,.0f,.030f),I0),1.0f,hurt);
    box(B,v(0,-.055f,.575f),I0,v(.30f,.070f,.080f),.04f,INK);for(int i=-3;i<=3;i++)cone(B,v(i*.075f,-.015f,.645f),rot(PI,0,0),.026f,.004f,.030f,.004f,WHITE);
    for(int i=-1;i<=1;i+=2){V c=v(i*.52f,-.16f,.38f);cyl(B,c,I0,.07f,.04f,.02f,YELLOW);for(int j=0;j<3;j++){float an=2*PI*(j/3.f+t*i*(act?2:1));cap(B,c,add(c,v(.24f*sinf(an),-.02f,.24f*cosf(an))),.026f,.034f,PINK);}}
    if(w>.05f)for(int i=0;i<3;i++){float u=fmodf(1-t*2+i*.33f+4,1);tor(G,v(0,.30f,.80f+.50f*u),rot(PI/2,0,0),.14f+.30f*u,.020f*(1.1f-u),BEAM);}
  }else{ // alarm clock: the boss
    float sh=act?.05f*S(t*8)*w:0;F B=at(G,v(sh,.66f+.03f*fabsf(d),0),rot(hurt?-.25f:.04f,0,hurt?.22f*s:.05f*s));
    for(int i=-1;i<=1;i+=2)leg(G,v(i*.20f,.30f,0),v(i*.27f,.09f+.09f*fmaxf(0,-S(t+(i>0?0:.5f))),.03f+.13f*C(t+(i>0?0:.5f))),NAVY);
    cyl(B,v(0,0,0),AZ,.50f,.20f,.08f,RED);tor(B,v(0,0,.17f),AZ,.455f,.060f,YELLOW);cyl(B,v(0,0,.17f),AZ,.42f,.035f,.02f,WHITE);
    for(int i=0;i<12;i++){float an=i*PI/6;box(B,v(.355f*sinf(an),.355f*cosf(an),.212f),rot(0,0,-an),v(i%3?.012f:.020f,i%3?.026f:.042f,.012f),.006f,INK);}
    F E=at(B,v(0,.10f,.225f),I0);box(E,v(0,.01f,-.012f),I0,v(.29f,.100f,.022f),.02f,INK);badEyes(at(E,v(0,.01f,.012f),I0),.95f,hurt);
    cap(B,v(0,-.10f,.225f),v(.13f,-.19f,.225f),.018f,.014f,RED);cap(B,v(0,-.10f,.225f),v(-.04f,-.28f,.225f),.022f,.016f,INK);ball(B,v(0,-.10f,.235f),.034f,YELLOW);
    for(int i=-1;i<=1;i+=2){F K=at(B,v(i*.30f,.50f,0),rot(0,0,-i*.55f));cap(K,v(0,-.12f,0),v(0,.03f,0),.03f,.03f,INK);ell(K,v(0,.06f,0),v(.215f,.150f,.215f),YELLOW);cyl(K,v(0,.0f,0),I0,.225f,.030f,.02f,ORANGE);ball(K,v(0,.20f,0),.040f,INK);}
    {float hs=act?.16f*S(t*8):.03f*s;cap(B,v(0,.46f,0),v(hs,.70f,0),.026f,.026f,INK);box(B,v(hs,.72f,0),I0,v(.10f,.050f,.050f),.03f,STEEL);}
    for(int i=-1;i<=1;i+=2){V sd=v(i*.49f,.0f,.02f),hd=v(i*(.76f),-.06f+.42f*w-.04f*s*i,.18f);cap(B,sd,hd,.055f,.055f,INK);ball(B,hd,.125f,NAVY);cyl(B,mix(sd,hd,.62f),AX,.085f,.045f,.02f,YELLOW);}
    if(w>.05f)for(int k2=0;k2<2;k2++)for(int i=-1;i<=1;i+=2){float u=fmodf(t*3+k2*.5f,1);tor(B,v(i*(.52f+.25f*u),.70f+.12f*u,0),rot(0,0,-i*.9f),.10f+.20f*u,.022f*(1.1f-u),BEAM);}
  }}
typedef struct{char name[32];int form,anim,frames,dir0,dir1;}Sheet; // keep in sync with RobotForm.swift
static Sheet sheets[96];static int ns;
static void list(void){static const struct{const char*n;int a,f,d0,d1;}O[]={{"idle",IDLE,8,1,1},{"move",MOVE,8,0,8},{"act",ACT,16,1,1},{"sleep",SLEEP,8,1,1},{"held",HELD,8,0,0},{"dance",DANCE,12,0,0}};
  for(int f=0;f<NF;f++)for(int i=0;i<(f?3:6);i++){Sheet*s=sheets+ns++;snprintf(s->name,sizeof s->name,"%s_%s",FORMS[f],O[i].n);s->form=f;s->anim=O[i].a;s->frames=!f&&i<2?12:O[i].f;s->dir0=O[i].d0;s->dir1=O[i].d1;}
  for(int k=0;k<3;k++)for(int i=0;i<2;i++){Sheet*s=sheets+ns++;snprintf(s->name,sizeof s->name,"foe%d_%s",k,i?"hit":"move");s->form=NF+k;s->anim=i?ACT:MOVE;s->frames=8;s->dir0=s->dir1=2;}
  for(int k=0;k<3;k++)for(int i=0;i<3;i++){Sheet*s=sheets+ns++;snprintf(s->name,sizeof s->name,"rogue%d_%s",k,i==0?"move":i==1?"act":"hit");s->form=ROGUE+k;s->anim=i==0?MOVE:i==1?ACT:HELD;s->frames=i==1?12:8;s->dir0=s->dir1=2;}} // keep in sync with Rogue.swift
static void build(int form,int a,int f,int n){np=0;if(form>=ROGUE)rogue(form-ROGUE,a,(float)f/n);else if(form>=NF)bug(form-NF,a,(float)f/n);else hero(form,a,(float)f/n,f);}

static float dep[N*N],col[N*N*3],dist[N*N];static unsigned char mask[N*N];static float img[N*N*4];
static void render(float th,unsigned char*out){
  float ph=.36f,cy=cosf(ph),sy=sinf(ph);M Y=rot(0,th,0);V up=v(0,cy,-sy),fw=v(0,sy,cy),rt=v(1,0,0);
  V L=norm(add(add(mul(rt,-.35f),mul(up,.75f)),mul(fw,.62f)));V rd=mtv(Y,mul(fw,-1));float px=SPAN/N;
  V hv=norm(add(L,fw));
  for(int y=0;y<N;y++)for(int x=0;x<N;x++){int i=y*N+x;float u=(x+.5f-N/2.f)*px,w=(N*.80f-(y+.5f))*px;mask[i]=0;dep[i]=-9;
    V ow=add(add(mul(rt,u),mul(up,w)),mul(fw,3));V o=mtv(Y,ow);
    float gt=ow.y/fw.y;V g=sub(ow,mul(fw,gt));float sdw=len2(g.x/(.60f*shadow),(g.z-.02f)/(.52f*shadow)),sh=.30f*ss(1.08f,.45f,sdw)*(shadow>.01f);
    img[i*4]=.05f*sh;img[i*4+1]=.07f*sh;img[i*4+2]=.16f*sh;img[i*4+3]=sh;
    na=0;for(int k=0;k<np;k++){V d=sub(prims[k].p,o);float a=dot(d,rd),m=prims[k].R+.13f;if(dot(d,d)-a*a<m*m)act[na++]=k;}
    if(!na)continue;
    float t=0;int hit=0;for(int k=0;k<110;k++){float d=map(add(o,mul(rd,t)),0);if(d<.0022f){hit=1;break;}t+=d*.9f;if(t>5.5f)break;}
    if(!hit)continue;
    V p=add(o,mul(rd,t));int id;map(p,&id);float e=.004f;
    V n=norm(v(map(add(p,v(e,0,0)),0)-map(sub(p,v(e,0,0)),0),map(add(p,v(0,e,0)),0)-map(sub(p,v(0,e,0)),0),map(add(p,v(0,0,e)),0)-map(sub(p,v(0,0,e)),0)));
    V nw=mv(Y,n);int ci=prims[id].col;V c=PAL[ci].c;float glow=PAL[ci].glow;
    float dl=dot(nw,L)*.5f+.5f,ao=cl(map(add(p,mul(n,.12f)),0)/.12f,0,1);
    float lit=.35f*ss(.40f,.52f,dl)+.65f*ss(.10f,.85f,dl);lit*=mixf(.62f,1,ao);
    V shade=v(c.x*.52f,c.y*.56f,c.z*.70f);V r=mix(shade,c,lit);
    float sp=ss(.955f,.985f,dot(nw,hv)),rim=ss(.55f,.95f,1-fabsf(dot(nw,fw)))*ss(.3f,.8f,nw.y*.5f+.5f);
    r=add(r,mul(v(1,1,1),(ci==INK?.22f:.34f)*sp));r=add(r,mul(v(.35f,.60f,1.f),.20f*rim)); // glossy metal with a cool rim light
    r=mix(r,c,glow);mask[i]=1;dep[i]=-t;col[i*3]=r.x;col[i*3+1]=r.y;col[i*3+2]=r.z;}
  int st=(int)(3.f*N/720+.5f);if(st<1)st=1;
  for(int y=st;y<N-st;y++)for(int x=st;x<N-st;x++){int i=y*N+x;if(!mask[i])continue;float m=0;static const int ox[8]={3,-3,0,0,2,-2,2,-2},oy[8]={0,0,3,-3,2,2,-2,-2};
    for(int k=0;k<8;k++){int j=i+oy[k]*st/3*N+ox[k]*st/3;if(mask[j])m=fmaxf(m,dep[j]-dep[i]);}
    float e=ss(.05f,.11f,m)*.85f;V c=mix(v(col[i*3],col[i*3+1],col[i*3+2]),v(.03f,.05f,.16f),e);img[i*4]=c.x;img[i*4+1]=c.y;img[i*4+2]=c.z;img[i*4+3]=1;}
  for(int i=0;i<N*N;i++)dist[i]=mask[i]?0:1e4f;
  for(int y=1;y<N-1;y++)for(int x=1;x<N-1;x++){int i=y*N+x;float d=dist[i];d=fminf(d,dist[i-1]+1);d=fminf(d,dist[i-N]+1);d=fminf(d,dist[i-N-1]+1.4142f);d=fminf(d,dist[i-N+1]+1.4142f);dist[i]=d;}
  for(int y=N-2;y>0;y--)for(int x=N-2;x>0;x--){int i=y*N+x;float d=dist[i];d=fminf(d,dist[i+1]+1);d=fminf(d,dist[i+N]+1);d=fminf(d,dist[i+N+1]+1.4142f);d=fminf(d,dist[i+N-1]+1.4142f);dist[i]=d;}
  float r1=1.6f*N/240,r2=3.8f*N/240;
  for(int i=0;i<N*N;i++)if(!mask[i]&&dist[i]<r2){float*q=img+i*4;if(dist[i]<r1){q[0]=.03f;q[1]=.05f;q[2]=.16f;}else{q[0]=.86f;q[1]=.96f;q[2]=1;}q[3]=1;}
  for(int y=0;y<CELL;y++)for(int x=0;x<CELL;x++){float s[4]={0};for(int a=0;a<SS;a++)for(int b=0;b<SS;b++)for(int k=0;k<4;k++)s[k]+=img[((y*SS+a)*N+x*SS+b)*4+k];
    unsigned char*o=out+(y*CELL+x)*4;float A=s[3]/(SS*SS);for(int k=0;k<3;k++)o[k]=(unsigned char)(255*cl(A>0?s[k]/s[3]:0,0,1)+.5f);o[3]=(unsigned char)(255*A+.5f);}
}
static void cell(unsigned char*out,int W,int cx,int cy_,int dir){static unsigned char c[CELL*CELL*4];render(dir*PI/8,c);for(int y=0;y<CELL;y++)memcpy(out+((cy_*CELL+y)*W+cx*CELL)*4,c+y*CELL*4,CELL*4);}
int main(int c,char**a){list();
  if(c<3){for(int i=0;i<ns;i++)puts(sheets[i].name);return 0;}
  if(!strcmp(a[1],"thumbs")){int W=NF*CELL;unsigned char*o=calloc(W*CELL,4);for(int f=0;f<NF;f++){build(f,IDLE,0,8);cell(o,W,f,0,1);}write_png(a[2],o,W,CELL);return 0;} // stills for the control panel
  if(!strcmp(a[1],"icon")){ // the app icon: build with -DCELL=1024 -DSS=2 -DSPAN=2.35f
    unsigned char*o=calloc(CELL*CELL,4);build(0,IDLE,0,12);cell(o,CELL,0,0,1);float m=CELL*.09f,h=CELL/2.f-m,k=h*.45f;
    for(int y=0;y<CELL;y++)for(int x=0;x<CELL;x++){int i=y*CELL+x;float dx=fmaxf(fabsf(x+.5f-CELL/2.f)-h+k,0),dy=fmaxf(fabsf(y+.5f-CELL/2.f)-h+k,0),in=cl(k-len2(dx,dy)+.5f,0,1),u=(float)y/CELL,al=o[i*4+3]/255.f;
      float g=ss(.55f,.0f,len2((x-CELL*.5f)/CELL,(y-CELL*.50f)/CELL));V b=add(mix(v(.24f,.42f,.92f),v(.07f,.10f,.32f),u),mul(v(.25f,.55f,.60f),g*.8f));
      float c[3]={b.x,b.y,b.z};for(int q=0;q<3;q++)o[i*4+q]=(unsigned char)(255*cl((o[i*4+q]/255.f*al+c[q]*in*(1-al))/(al+in*(1-al)+1e-6f),0,1)+.5f);o[i*4+3]=(unsigned char)(255*(al+in*(1-al))+.5f);}
    write_png(a[2],o,CELL,CELL);return 0;}
  if(!strcmp(a[1],"contact")){ // at rest, on the move, special move
    int W=CELL*8,H=CELL*6;unsigned char*o=calloc(W*H,4);for(int f=0;f<NF;f++){build(f,IDLE,0,8);cell(o,W,f%8,f/8*3,1);build(f,MOVE,2,8);cell(o,W,f%8,f/8*3+1,3);build(f,ACT,c>3?atoi(a[3]):8,16);cell(o,W,f%8,f/8*3+2,1);}
    for(int i=0;i<W*H;i++){float al=o[i*4+3]/255.f;for(int k=0;k<3;k++)o[i*4+k]=(unsigned char)(o[i*4+k]*al+(k==2?215:k?200:190)*(1-al));o[i*4+3]=255;}write_png(a[2],o,W,H);return 0;}
  for(int i=0;i<ns;i++)if(!strcmp(sheets[i].name,a[1])){Sheet s=sheets[i];int rows=s.dir1-s.dir0+1,W=s.frames*CELL;unsigned char*o=calloc(W*rows*CELL,4);
    for(int f=0;f<s.frames;f++){build(s.form,s.anim,f,s.frames);for(int r=0;r<rows;r++)cell(o,W,f,r,s.dir0+r);}write_png(a[2],o,W,rows*CELL);return 0;}
  fprintf(stderr,"unknown sheet %s\n",a[1]);return 1;}
