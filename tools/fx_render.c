// Bakes fx.png: one row of sticker-style effect icons, drawn from 2D signed distance fields so that
// macOS and Windows show the same art (Windows cannot draw colour emoji in GDI+/WPF).
// Build: cc -O2 fx_render.c -o fx_render -lm -lz      Usage: fx_render <out.png> [more|fun]
// "more" and "fun" bake fx_more.png and fx_fun.png, icons that only the Mac app uses: fx.png is shared with Windows and never changes.
// Order must match FXKind in SetNhi/FX.swift and windows/src/Fx.cs.
#include <math.h>
#include "png_out.h"
#define CELL 96
#define SS 4
#define KINDS 18
typedef struct{float d;float r,g,b,a;int plain;}Px; // d < 0 inside, plain = no outline
static float cl(float x,float a,float b){return x<a?a:x>b?b:x;}
static float len(float x,float y){return sqrtf(x*x+y*y);}
static float seg(float x,float y,float ax,float ay,float bx,float by){float px=x-ax,py=y-ay,ex=bx-ax,ey=by-ay,h=cl((px*ex+py*ey)/(ex*ex+ey*ey),0,1);return len(px-ex*h,py-ey*h);}
static float smin(float a,float b,float k){float h=cl(.5f+.5f*(b-a)/k,0,1);return b+(a-b)*h-k*h*(1-h);}
static float poly(float x,float y,const float*p,int n){float d=1e9f;int s=1;for(int i=0,j=n-1;i<n;j=i++){float ax=p[i*2],ay=p[i*2+1],bx=p[j*2],by=p[j*2+1];d=fminf(d,seg(x,y,ax,ay,bx,by));
  if((ay>y)!=(by>y)&&x<(bx-ax)*(y-ay)/(by-ay)+ax)s=-s;}return s*d;}
static float heart(float x,float y){x=fabsf(x);y+=.45f;if(y+x>1)return len(x-.25f,y-.75f)-.35355f;float a=len(x,y-1),m=.5f*fmaxf(x+y,0),b=len(x-m,y-m);return fminf(a,b)*(x>y?1:-1);}
static float star(float x,float y,int n,float R,float r){float p[64];for(int i=0;i<n*2;i++){float a=3.14159265f*i/n,q=i&1?r:R;p[i*2]=q*sinf(a);p[i*2+1]=q*cosf(a);}return poly(x,y,p,n*2);}
static Px C(float d,float r,float g,float b){Px p={d,r,g,b,1,0};return p;}
static void over(Px*p,float d,float r,float g,float b){if(d<0&&p->d<0){p->r=r;p->g=g;p->b=b;}} // paint on top, inside the shape only
static Px shape(int k,float x,float y){ // x,y in -1..1, y up
  Px p;
  switch(k){
  case 0:{p=C(heart(x/1.15f,y/1.15f-.02f)*1.15f,1,.42f,.50f);over(&p,len(x+.30f,(y-.34f)*1.2f)-.13f,1,.78f,.80f);return p;}                               // heart
  case 1:{p=C(star(x,y+.04f,5,.70f,.36f)-.08f,1,.82f,.28f);over(&p,len(x+.16f,y-.22f)-.09f,1,.95f,.72f);return p;}                                       // star
  case 2:{float d=len((x+.34f)*.9f,(y+.42f)*1.15f)-.22f;d=fminf(d,len((x-.36f)*.9f,(y+.28f)*1.15f)-.22f);                                                   // note
    d=fminf(d,seg(x,y,-.17f,-.40f,-.17f,.45f)-.055f);d=fminf(d,seg(x,y,.53f,-.26f,.53f,.59f)-.055f);float q[8]={-.22f,.30f,-.22f,.52f,.58f,.66f,.58f,.44f};d=fminf(d,poly(x,y,q,4)-.03f);return C(d,.45f,.36f,.85f);}
  case 3:{float d=fminf(fminf(seg(x,y,-.38f,.42f,.38f,.42f),seg(x,y,.38f,.42f,-.38f,-.42f)),seg(x,y,-.38f,-.42f,.38f,-.42f))-.13f;return C(d,.45f,.66f,.95f);} // Z
  case 4:{float d=smin(smin(len(x+.34f,y+.12f)-.30f,len(x-.34f,y+.10f)-.28f,.1f),len(x,y-.10f)-.40f,.1f);p=C(d,.93f,.87f,.78f);p.plain=1;p.a=.85f;return p;} // dust
  case 5:{float d=smin(smin(len(x+.36f,y+.10f)-.32f,len(x-.38f,y+.06f)-.30f,.08f),smin(len(x+.05f,y-.20f)-.38f,len(x,y+.30f)-.28f,.08f),.08f);              // stink cloud
    p=C(d,.74f,.84f,.42f);float a=atan2f(y,x),r=len(x,y);if(fabsf(sinf(a*.5f-r*7.5f))<.17f&&r<.36f)over(&p,-1,.50f,.62f,.22f);return p;}
  case 6:return C(star(x,y,4,.78f,.20f)-.05f,1,.95f,.60f);                                                                                              // sparkle
  case 7:{float yy=y+.18f;float d=smin(len(x,yy)-.40f,seg(x,y,0,.1f,0,.58f)-.05f,.42f);p=C(d,.45f,.78f,.98f);over(&p,len(x+.15f,y+.10f)-.09f,.90f,.97f,1);return p;} // drop
  case 8:{float c=.7071f,u=c*(x+y),w=c*(y-x);float d=seg(u,w,-.42f,0,.42f,0)-.15f;d=smin(d,fminf(len(fabsf(u)-.50f,w-.17f),len(fabsf(u)-.50f,w+.17f))-.20f,.05f);p=C(d,1,.97f,.90f);over(&p,seg(u,w,-.30f,.06f,.12f,.06f)-.035f,1,1,1);return p;} // bone
  case 9:{float d=x*x<.25f&&y<.15f?fabsf(x)-.48f:len(x,y-.15f)-.48f;float b=-.52f+.10f*cosf(x*19.6f);d=fmaxf(d,b-y);p=C(d,.96f,.97f,1);                     // ghost
    over(&p,len(fabsf(x)-.18f,(y-.20f)*.8f)-.075f,.25f,.18f,.25f);over(&p,len(x,(y+.04f)*.8f)-.08f,.25f,.18f,.25f);over(&p,len(fabsf(x)-.34f,(y-.04f)*1.4f)-.07f,1,.72f,.75f);return p;}
  case 10:{p=C(star(x,y,9,.80f,.50f)-.02f,1,.42f,.25f);over(&p,star(x,y,9,.50f,.30f),1,.88f,.35f);return p;}                                             // bang
  case 12:{float q[10]={-.46f,-.62f,-.46f,.62f,.16f,.62f,.46f,.32f,.46f,-.62f};p=C(poly(x,y,q,5)-.06f,.99f,.99f,1);                                        // file
    for(int i=0;i<4;i++)over(&p,seg(x,y,-.26f,.22f-.22f*i,i==3?.02f:.26f,.22f-.22f*i)-.035f,.55f,.68f,.88f);float f[6]={.16f,.66f,.16f,.32f,.50f,.32f};over(&p,poly(x,y,f,3),.45f,.66f,.95f);return p;}
  case 13:{float ax=fabsf(x)-.42f,ay=fabsf(y)-.26f;p=C(len(fmaxf(ax,0),fmaxf(ay,0))+fminf(fmaxf(ax,ay),0)-.18f,.62f,.68f,.76f);                          // disk
    over(&p,y+.10f,.80f,.85f,.91f);over(&p,len(x-.38f,y+.24f)-.07f,.35f,.85f,.45f);over(&p,seg(x,y,-.42f,-.24f,-.02f,-.24f)-.035f,.40f,.46f,.55f);return p;}
  case 14:{float q[12]={.16f,.78f,-.46f,-.10f,-.06f,-.10f,-.18f,-.78f,.46f,.14f,.06f,.14f};return C(poly(x,y,q,6)-.05f,1,.84f,.25f);}                      // bolt
  case 15:{float ax=fabsf(x)-.72f,ay=fabsf(y)-.24f;p=C(len(fmaxf(ax,0),fmaxf(ay,0))+fminf(fmaxf(ax,ay),0)-.12f,.42f,.46f,.56f);                          // keyboard
    for(int i=0;i<7;i++)for(int j=0;j<2;j++)over(&p,fmaxf(fabsf(x-(i-3)*.225f)-.075f,fabsf(y-.18f+j*.20f)-.065f),.96f,.96f,.98f);
    over(&p,fmaxf(fabsf(x)-.40f,fabsf(y+.22f)-.065f),.96f,.96f,.98f);return p;}
  case 16:{p=C(len(x,y)-.56f,.95f,.36f,.34f);float c=fabsf(len(x-.62f,y-.38f)-.72f);over(&p,c-.055f,1,.95f,.88f);over(&p,fabsf(len(x+.66f,y+.34f)-.70f)-.055f,1,.95f,.88f);over(&p,len(x+.20f,y-.28f)-.09f,1,.72f,.68f);return p;} // ball
  case 17:{float a=atan2f(y-.28f,x),d=fabsf(len(x,y-.28f)-.27f)-.105f;if(a<-1.45f||a>2.9f)d=fmaxf(d,.0f)+.2f;d=fminf(d,len(x+.262f,y-.35f)-.105f);d=fminf(d,seg(x,y,.03f,.02f,.0f,-.18f)-.105f);d=fminf(d,len(x,y+.50f)-.13f);return C(d,1.f,.80f,.30f);} // question mark
  default:{float r=len(x,y),a=atan2f(y,x);float s=fabsf(sinf(.5f*a-r*6.0f))/3.1f,d=fmaxf(s-.075f,r-.72f);return C(d*.9f,.98f,.70f,.30f);} // swirl
  }
}
#define MORE 10
static float box(float x,float y,float w,float h,float r){float ax=fabsf(x)-w+r,ay=fabsf(y)-h+r;return len(fmaxf(ax,0),fmaxf(ay,0))+fminf(fmaxf(ax,ay),0)-r;}
static Px more(int k,float x,float y){Px p;
  switch(k){
  case 0:{float w=.40f+.05f*y;float d=box(x+.10f,y+.06f,w,.52f,.12f);float h=fabsf(len((x-.40f),(y+.06f)*.95f)-.23f)-.065f;d=fminf(d,fmaxf(h,.34f-x));p=C(d,.36f,.72f,.95f);                 // cup
    over(&p,box(x+.10f,y-.40f,w-.06f,.08f,.07f),.45f,.27f,.17f);over(&p,box(x+.10f,y+.12f,.60f,.075f,.02f),1,1,1);over(&p,seg(x,y,-.36f,-.30f,-.38f,.18f)-.035f,.72f,.90f,1);return p;}
  case 1:{float a[10]={-.62f,-.40f,-.50f,.10f,-.30f,-.05f,-.12f,.22f,-.02f,-.42f},b[8]={.10f,-.42f,.16f,.06f,.34f,-.08f,.56f,-.40f};float d=fminf(poly(x,y,a,5),poly(x,y,b,4))-.05f;d=fminf(d,len((x-.05f)*.55f,(y+.50f)*1.7f)-.24f); // broken cup
    p=C(d,.36f,.72f,.95f);over(&p,len((x-.05f)*.55f,(y+.50f)*1.7f)-.23f,.45f,.27f,.17f);over(&p,poly(x,y,a,5)-.03f,.36f,.72f,.95f);over(&p,poly(x,y,b,4)-.03f,.44f,.78f,.97f);return p;}
  case 2:{float d=smin(smin(len(x+.36f,y-.10f)-.30f,len(x-.36f,y-.10f)-.30f,.06f),smin(len(x,y-.30f)-.38f,len(x,y+.06f)-.36f,.06f),.06f);d=fminf(d,len(x+.40f,y+.50f)-.10f);d=fminf(d,len(x+.58f,y+.72f)-.06f);return C(d,1,1,1);}  // dream
  case 3:{float b=len((x+.10f)/.52f,y/.34f);float d=(b-1)*.32f;float t[6]={.30f,0,.72f,.36f,.72f,-.36f};d=fminf(d,poly(x,y,t,3)-.05f);p=C(d,.55f,.78f,.93f);over(&p,len(x+.36f,y-.08f)-.055f,.15f,.15f,.25f);over(&p,fabsf(len(x+.62f,y)-.50f)-.022f,.36f,.58f,.80f);over(&p,y+.14f,.78f,.90f,.98f);return p;} // fish
  case 4:{float a=fabsf(atan2f(y,x+.62f)),r=len(x+.62f,y),d=9;for(int i=0;i<3;i++)d=fminf(d,fabsf(r-.34f-.36f*i)-.075f);if(a>.72f)d=fmaxf(d,(a-.72f)*r);return C(d,1,.55f,.30f);}                                    // sound wave
  case 5:{float a=atan2f(y,x);float d=len(x,y)-.50f-.05f*sinf(a*7.f)-.035f*sinf(a*4.f+1.f);p=C(d,.98f,.98f,1);over(&p,seg(x,y,-.30f,.16f,.02f,-.02f)-.025f,.70f,.74f,.84f);over(&p,seg(x,y,.02f,-.02f,.30f,.20f)-.025f,.70f,.74f,.84f);over(&p,seg(x,y,.02f,-.02f,-.06f,-.36f)-.025f,.70f,.74f,.84f);return p;} // paper ball
  case 6:{float r=len(x,y);p=C(r-.62f,1,.10f,.14f);p.plain=1;p.a=r<.20f?1:cl((.62f-r)/.42f,0,1)*.75f;if(r<.17f){p.r=1;p.g=.80f;p.b=.80f;}return p;}                                                                       // laser dot
  case 7:{float d=fmaxf(len(x*.72f,y+.46f)-.50f,-.42f-y);d=smin(d,len(x-.52f,y+.34f)-.12f,.05f);p=C(d,.56f,.36f,.22f);over(&p,len(x+.16f,y+.10f)-.07f,.72f,.50f,.32f);over(&p,len(x-.20f,y+.24f)-.06f,.72f,.50f,.32f);return p;} // mound
  case 8:{p=C(box(x,y,.44f,.62f,.08f),.90f,.16f,.18f);over(&p,len(x,(y-.62f)*1.1f)-.42f,.76f,.10f,.14f);over(&p,len(x,y-.16f)-.15f,1,.82f,.30f);over(&p,box(x,y+.34f,.22f,.045f,.03f),1,.82f,.30f);return p;}           // lucky money
  default:{float r=len(x,y),a=atan2f(y,x);float d=9;for(int i=0;i<10;i++){float q=i*.6283185f;d=fminf(d,seg(x,y,cosf(q)*.30f,sinf(q)*.30f,cosf(q)*.70f,sinf(q)*.70f)-.055f);}p=C(d,1,.55f,.25f);int s=(int)floorf((a+3.1416f+.314f)/.6283185f);if(s&1){p.r=1;p.g=.85f;p.b=.35f;}(void)r;return p;} // firework
  }
}
#define FUN 11
static Px fun(int k,float x,float y){Px p;
  switch(k){
  case 0:{float d=9;for(int i=0;i<3;i++){float a=-2.62f+1.05f*i+(i==1?0:0),cx=0,cy=.12f,ex=cosf(a)*.66f,ey=cy+sinf(a)*.56f,mx=cosf(a)*.34f,my=cy+sinf(a)*.10f+.02f;d=fminf(d,fminf(seg(x,y,cx,cy,mx,my)-.15f,seg(x,y,mx,my,ex,ey)-.115f));}
    d=smin(d,seg(x,y,0,.10f,.02f,.50f)-.15f,.10f);p=C(d,1,.84f,.26f);for(int i=0;i<3;i++){float a=-2.62f+1.05f*i,ex=cosf(a)*.66f,ey=.12f+sinf(a)*.56f;over(&p,len(x-ex,y-ey)-.09f,.50f,.33f,.18f);}
    over(&p,box(x-.02f,y-.62f,.13f,.09f,.03f),.50f,.33f,.18f);over(&p,seg(x,y,-.03f,.10f,-.02f,.40f)-.03f,1,.95f,.66f);over(&p,seg(x,y,-.16f,-.0f,-.40f,-.12f)-.028f,1,.95f,.66f);return p;}                     // banana peel
  case 1:{float d=smin(smin(len(x+.42f,y+.02f)-.30f,len(x-.42f,y-.0f)-.28f,.10f),smin(len(x+.10f,y-.24f)-.40f,len(x-.22f,y-.16f)-.30f,.08f),.08f);d=smin(d,box(x,y+.14f,.62f,.16f,.15f),.08f);p=C(d,.52f,.57f,.70f);          // rain cloud
    over(&p,len(x+.18f,y-.34f)-.18f,.66f,.71f,.83f);over(&p,len(fabsf(x)-.17f,(y-.02f)*.85f)-.055f,.20f,.20f,.30f);over(&p,fabsf(len(x,y+.22f)-.11f)-.026f+(y+.16f<0?9:0),.20f,.20f,.30f);return p;}
  case 2:{float d=box(x,y+.06f,.70f,.44f,.13f);d=fminf(d,box(x+.02f,y-.42f,.26f,.13f,.06f));d=fminf(d,box(x-.48f,y-.42f,.12f,.07f,.04f));p=C(d,.32f,.35f,.46f);over(&p,y+.30f,.24f,.26f,.36f);                            // camera
    over(&p,len(x,y+.05f)-.33f,.93f,.94f,.98f);over(&p,len(x,y+.05f)-.255f,.16f,.20f,.32f);over(&p,len(x,y+.05f)-.165f,.36f,.62f,.90f);over(&p,len(x+.09f,y-.04f)-.07f,1,1,1);over(&p,box(x+.02f,y-.42f,.17f,.065f,.03f),1,.95f,.70f);over(&p,len(x-.55f,y-.24f)-.065f,.98f,.36f,.34f);return p;}
  case 3:{float w=.36f+.07f*(y+.1f);float d=box(x,y-.12f,w,.52f,.05f);d=fminf(d,len(x*.46f,(y+.42f)*1.55f)-.36f);p=C(d,.20f,.19f,.30f);over(&p,box(x,y+.22f,.70f,.095f,.02f)+(fabsf(x)>w?9:0),.92f,.28f,.34f);                      // magician's hat
    over(&p,seg(x,y,-.20f,.02f,-.24f,.48f)-.035f,.40f,.38f,.56f);return p;}
  case 4:{float ax=fabsf(x);float d=box(ax-.41f,y+.04f,.35f,.24f,.10f);d=fminf(d,box(x,y-.12f,.78f,.075f,.03f));p=C(d,.09f,.09f,.13f);p.plain=2;for(int i=0;i<2;i++){float u=ax-.41f-.0f,b=u-y*.6f-(i?.16f:.02f);if(x<0){u=-(ax-.41f);b=u-y*.6f-(i?.16f:.02f);}
      over(&p,fmaxf(fabsf(b)-(i?.025f:.05f),box(ax-.41f,y+.05f,.28f,.17f,.07f)),.62f,.68f,.82f);}return p;}                                                                                                                      // sunglasses
  case 5:{float w=.36f+.09f*y;float d=box(x,y+.02f,w+.03f,.66f,.08f);p=C(d,.90f,.97f,1);over(&p,fmaxf(box(x,y+.10f,w-.035f,.50f,.05f),y-.26f-.03f*sinf(x*12.f)),.36f,.72f,.98f);over(&p,fmaxf(box(x,y+.10f,w-.035f,.50f,.05f),fabsf(y-.24f-.03f*sinf(x*12.f))-.035f),.66f,.88f,1);
    over(&p,seg(x,y,-.20f,-.34f,-.25f,.40f)-.032f,1,1,1);over(&p,len(x-.12f,y+.18f)-.05f,.80f,.94f,1);over(&p,len(x-.02f,y+.36f)-.035f,.80f,.94f,1);return p;}                                                                     // a glass of water
  case 6:{float yy=y+.40f,r=len(x,yy),a=fabsf(atan2f(x,yy)),d=9;for(int i=0;i<3;i++)d=fminf(d,fabsf(r-.30f-.31f*i)-.085f);if(a>.78f)d=fmaxf(d,(a-.78f)*r);d=fminf(d,len(x,yy)-.115f);p=C(fminf(d,seg(x,y,-.52f,.56f,.52f,-.56f)-.10f),.62f,.68f,.78f);          // no Wi-Fi
    over(&p,seg(x,y,-.52f,.56f,.52f,-.56f)-.085f,.96f,.32f,.34f);return p;}
  case 7:{p=C(fminf(box(x,y+.06f,.50f,.62f,.08f),box(x,y-.58f,.20f,.12f,.05f)),.72f,.50f,.32f);over(&p,box(x,y+.08f,.40f,.52f,.03f),1,.99f,.95f);for(int i=0;i<3;i++){over(&p,box(x+.24f,y-.18f+.26f*i,.065f,.065f,.02f),i<2?.40f:.80f,i<2?.78f:.84f,i<2?.46f:.90f);over(&p,seg(x,y,-.08f,.18f-.26f*i,.27f,.18f-.26f*i)-.035f,.60f,.66f,.80f);}
    over(&p,box(x,y-.56f,.13f,.055f,.03f),.86f,.89f,.95f);return p;}                                                                                                                                                             // agenda
  case 8:{float d=box(x,y-.08f,.72f,.40f,.30f);float t[6]={-.30f,-.22f,-.02f,-.28f,-.34f,-.66f};d=fminf(d,poly(x,y,t,3)-.03f);p=C(d,1,1,1);for(int i=-1;i<2;i++)over(&p,len(x-.34f*i,y-.08f)-.105f,.42f,.44f,.56f);return p;}  // an awkward silence
  case 9:{float q[6]={-.62f,-.66f,-.34f,.16f,.14f,-.32f};p=C(poly(x,y,q,3)-.06f,1,.80f,.28f);for(int i=0;i<3;i++)over(&p,fabsf((x+y)*.7071f+.72f-.26f*i)-.05f,.96f,.36f,.46f);float d=p.d;static const float c[9][3]={{.20f,.20f,.09f},{.52f,.06f,.08f},{.06f,.56f,.08f},{.52f,.48f,.10f},{.32f,.72f,.06f},{.74f,.28f,.06f},{-.12f,.66f,.06f},{.36f,.36f,.05f},{.70f,-.10f,.06f}};
    for(int i=0;i<9;i++){float e=len(x-c[i][0],y-c[i][1])-c[i][2];if(e<d){d=e;p.d=e;p.r=i%3==0?.40f:i%3==1?1:.36f;p.g=i%3==0?.72f:i%3==1?.50f:.82f;p.b=i%3==0?1:i%3==1?.62f:.50f;}}return p;}                                          // party popper
  default:{float q[14]={-.70f,-.44f,-.70f,.34f,-.36f,.0f,0,.52f,.36f,.0f,.70f,.34f,.70f,-.44f};p=C(poly(x,y,q,7)-.07f,1,.80f,.26f);over(&p,box(x,y+.38f,.80f,.09f,.02f),.96f,.62f,.18f);over(&p,len(x,y+.10f)-.10f,.95f,.34f,.38f);over(&p,len(fabsf(x)-.44f,y+.16f)-.075f,.40f,.70f,1);return p;} // crown
  }
}
int main(int c,char**v){
  if(c<2)return 1;const int extra=c<3?0:v[2][0]=='f'?2:1,KINDS_=extra==2?FUN:extra?MORE:KINDS;int W=CELL*KINDS_;unsigned char*out=calloc(W*CELL,4);const float u=2.f/CELL,r1=2.6f*u,r2=6.0f*u;
  for(int k=0;k<KINDS_;k++)for(int y=0;y<CELL;y++)for(int x=0;x<CELL;x++){float s[4]={0};
    for(int j=0;j<SS;j++)for(int i=0;i<SS;i++){float X=((x+(i+.5f)/SS)*u-1)*1.12f,Y=(1-(y+(j+.5f)/SS)*u)*1.12f;Px p=extra==2?fun(k,X,Y):extra?more(k,X,Y):shape(k,X,Y);float q[4]={p.r,p.g,p.b,0};
      if(p.d<0){q[3]=p.a;float sh=cl((-Y-.10f)*.22f,0,.16f);for(int m=0;m<3;m++)q[m]*=1-sh;}
      else if(!p.plain&&p.d<r1){q[0]=.36f;q[1]=.19f;q[2]=.12f;q[3]=1;}
      else if(!p.plain&&p.d<r2){q[0]=q[1]=q[2]=q[3]=1;}
      for(int m=0;m<3;m++)s[m]+=q[m]*q[3];s[3]+=q[3];}
    unsigned char*o=out+(y*W+k*CELL+x)*4;for(int m=0;m<3;m++)o[m]=s[3]>0?(unsigned char)(255*cl(s[m]/s[3],0,1)+.5f):0;o[3]=(unsigned char)(255*s[3]/(SS*SS)+.5f);}
  write_png(v[1],out,W,CELL);return 0;}
