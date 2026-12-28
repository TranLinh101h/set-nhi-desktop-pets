// Minimal RGBA PNG writer (zlib only) shared by the sprite tools.
#pragma once
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <zlib.h>
static void png_chunk(FILE*o,const char*type,const unsigned char*data,unsigned n){
  unsigned char h[8]={n>>24,n>>16,n>>8,n,type[0],type[1],type[2],type[3]};fwrite(h,1,8,o);if(n)fwrite(data,1,n,o);
  unsigned long c=crc32(0,h+4,4);if(n)c=crc32(c,data,n);unsigned char e[4]={c>>24,c>>16,c>>8,c};fwrite(e,1,4,o);}
static void write_png(const char*path,const unsigned char*px,int w,int h){
  int row=w*4;unsigned char*raw=malloc((size_t)(row+1)*h),*zero=calloc(row,1),*tmp=malloc(row);
  for(int y=0;y<h;y++){const unsigned char*c=px+(size_t)y*row,*u=y?c-row:zero;long best=-1;
    for(int f=0;f<5;f++){long sum=0;
      for(int i=0;i<row;i++){int a=i>3?c[i-4]:0,b=u[i],d=i>3?u[i-4]:0,p=0;
        if(f==1)p=a;else if(f==2)p=b;else if(f==3)p=(a+b)/2;
        else if(f==4){int q=a+b-d,x=abs(q-a),z=abs(q-b),k=abs(q-d);p=x<=z&&x<=k?a:z<=k?b:d;}
        tmp[i]=c[i]-p;sum+=abs((signed char)tmp[i]);}
      if(best<0||sum<best){best=sum;unsigned char*r=raw+(size_t)y*(row+1);r[0]=f;memcpy(r+1,tmp,row);}}}
  uLongf n=compressBound((uLong)(row+1)*h);unsigned char*z=malloc(n);compress2(z,&n,raw,(uLong)(row+1)*h,9);
  FILE*o=fopen(path,"wb");if(!o){perror(path);exit(1);}
  fwrite("\x89PNG\r\n\x1a\n",1,8,o);
  unsigned char ih[13]={w>>24,w>>16,w>>8,w,h>>24,h>>16,h>>8,h,8,6,0,0,0};
  png_chunk(o,"IHDR",ih,13);png_chunk(o,"IDAT",z,(unsigned)n);png_chunk(o,"IEND",0,0);fclose(o);
  free(raw);free(zero);free(tmp);free(z);}
