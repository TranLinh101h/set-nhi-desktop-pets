// Drops the three lowest bits of every colour channel so a sheet written by png_out.h compresses better.
// At the size the pets are shown the difference is not visible. Used only for the Windows zip. Usage: png_slim <in.png> <out.png>
#include "png_out.h"
static unsigned be(const unsigned char*p){return (unsigned)p[0]<<24|p[1]<<16|p[2]<<8|p[3];}
int main(int c,char**v){
  if(c<3)return 1;
  FILE*f=fopen(v[1],"rb");if(!f){perror(v[1]);return 1;}
  fseek(f,0,SEEK_END);long n=ftell(f);rewind(f);unsigned char*b=malloc(n);if(fread(b,1,n,f)!=(size_t)n)return 1;fclose(f);
  int w=be(b+16),h=be(b+20);if(b[24]!=8||b[25]!=6||b[28]){fprintf(stderr,"%s: need plain 8-bit RGBA\n",v[1]);return 1;}
  unsigned char*z=malloc(n);size_t zn=0;
  for(long i=8;i+12<=n;){unsigned len=be(b+i);if(!memcmp(b+i+4,"IDAT",4)){memcpy(z+zn,b+i+8,len);zn+=len;}i+=12+(long)len;}
  size_t row=(size_t)w*4;uLongf rn=(row+1)*h;unsigned char*raw=malloc(rn),*px=malloc(row*h);if(uncompress(raw,&rn,z,zn)!=Z_OK){fprintf(stderr,"%s: bad data\n",v[1]);return 1;}
  for(int y=0;y<h;y++){const unsigned char*r=raw+y*(row+1);unsigned char*o=px+y*row,*u=y?o-row:0;
    for(size_t i=0;i<row;i++){int a=i>3?o[i-4]:0,t=u?u[i]:0,d=u&&i>3?u[i-4]:0,p=0;
      if(r[0]==1)p=a;else if(r[0]==2)p=t;else if(r[0]==3)p=(a+t)/2;else if(r[0]==4){int q=a+t-d,x=abs(q-a),k=abs(q-t),m=abs(q-d);p=x<=k&&x<=m?a:k<=m?t:d;}
      o[i]=r[1+i]+p;}}
  for(size_t i=0;i<row*h;i++)if(i%4!=3)px[i]=(px[i]&0xF8)|(px[i]>>5);
  write_png(v[2],px,w,h);return 0;}
