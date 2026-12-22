/* Small software renderer for the pose sheets: voxel quads, one sun with a soft shadow, sky light, glass, a ground disc.
   gcc -O3 -march=native -ffast-math -shared -fPIC -o /tmp/p12/ras12.so ras12.c -lm */
#include <math.h>
#include <stdlib.h>
#include <string.h>
#include <float.h>
#define SM 1400
static float sh[SM*SM];
static void xf(const float*m,const float*p,float*o){for(int i=0;i<3;i++)o[i]=m[i*4]*p[0]+m[i*4+1]*p[1]+m[i*4+2]*p[2]+m[i*4+3];}
static float lit(const float*lt,float ls,const float*P,float bias,int r){
  float c[3];xf(lt,P,c);float X=(c[0]/ls+.5f)*SM,Y=(c[1]/ls+.5f)*SM,s=0;int n=0;
  for(int j=-r;j<=r;j++)for(int i=-r;i<=r;i++){int x=X+i*2,y=Y+j*2;n++;if(x<0||y<0||x>=SM||y>=SM||sh[y*SM+x]>c[2]-bias)s+=1;}return s/n;}
/* q: nq rows of 14: flag, then 4*(x,y,z) in world units, unused; uv: nq*8. flag 0 plain, 1 neon, 2 glass */
void frame12(const float*q,const float*uv,int nq,const unsigned char*tex,int tw,int th,const float*cam,float foc,const float*lt,float ls,
 int W,int H,float disc,float cell,const float*dcol,unsigned char*out,float unit){
 float*zb=malloc(sizeof(float)*W*H);for(int i=0;i<W*H;i++)zb[i]=FLT_MAX;for(int i=0;i<SM*SM;i++)sh[i]=FLT_MAX;
 for(int i=0;i<nq;i++){if(q[i*14]>1.5f)continue;const float*w=q+i*14+1;float s[4][3];
  for(int k=0;k<4;k++){float c[3];xf(lt,w+k*3,c);s[k][0]=(c[0]/ls+.5f)*SM;s[k][1]=(c[1]/ls+.5f)*SM;s[k][2]=c[2];}
  for(int t=0;t<2;t++){float*a=s[0],*b=s[1+t],*c=s[2+t];float A=(b[0]-a[0])*(c[1]-a[1])-(b[1]-a[1])*(c[0]-a[0]);if(fabsf(A)<1e-6)continue;
   int x0=fmaxf(0,floorf(fminf(a[0],fminf(b[0],c[0])))),x1=fminf(SM-1,ceilf(fmaxf(a[0],fmaxf(b[0],c[0])))),y0=fmaxf(0,floorf(fminf(a[1],fminf(b[1],c[1])))),y1=fminf(SM-1,ceilf(fmaxf(a[1],fmaxf(b[1],c[1]))));
   for(int y=y0;y<=y1;y++)for(int x=x0;x<=x1;x++){float px=x+.5f,py=y+.5f,v=((px-a[0])*(c[1]-a[1])-(py-a[1])*(c[0]-a[0]))/A,u=((b[0]-a[0])*(py-a[1])-(b[1]-a[1])*(px-a[0]))/A;
    if(v<-1e-4f||u<-1e-4f||v+u>1.0001f)continue;float z=a[2]+v*(b[2]-a[2])+u*(c[2]-a[2]);if(z<sh[y*SM+x])sh[y*SM+x]=z;}}}
 for(int pass=0;pass<2;pass++){
 if(pass==1){ /* ground between the solid pass and the glass */
  for(int y=0;y<H;y++)for(int x=0;x<W;x++){float dx=(x+.5f-W*.5f)/foc,dy=-(y+.5f-H*.5f)/foc,d[3],o[3],r[3]={cam[3],cam[7],cam[11]};
   for(int k=0;k<3;k++){d[k]=cam[k]*dx+cam[4+k]*dy+cam[8+k];o[k]=-(cam[k]*r[0]+cam[4+k]*r[1]+cam[8+k]*r[2]);}
   if(d[2]>=-1e-5f)continue;float t=-o[2]/d[2];if(t<=0||t>=zb[y*W+x])continue;float p[3]={o[0]+d[0]*t,o[1]+d[1]*t,.02f*unit};
   float cx=(floorf(p[0]/cell)+.5f)*cell,cy=(floorf(p[1]/cell)+.5f)*cell;if(cx*cx+cy*cy>disc*disc)continue;
   int h=((int)floorf(p[0]/cell)*73856093^(int)floorf(p[1]/cell)*19349663)&255;float j=.95f+.10f*h/255.f,sd=lit(lt,ls,p,.05f*unit,3);
   unsigned char*O=out+(y*W+x)*3;for(int k=0;k<3;k++){float cc=dcol[k]*j*(.74f+.34f*sd);O[k]=cc>255?255:cc;}zb[y*W+x]=t;}}
 for(int i=0;i<nq;i++){float fl=q[i*14];if((fl>1.5f)!=(pass==1))continue;const float*P=q+i*14+1;float e1[3],e2[3],n[3],l=0;
  for(int k=0;k<3;k++){e1[k]=P[3+k]-P[k];e2[k]=P[9+k]-P[k];}
  n[0]=e1[1]*e2[2]-e1[2]*e2[1];n[1]=e1[2]*e2[0]-e1[0]*e2[2];n[2]=e1[0]*e2[1]-e1[1]*e2[0];l=sqrtf(n[0]*n[0]+n[1]*n[1]+n[2]*n[2]);if(l<1e-12)continue;for(int k=0;k<3;k++)n[k]/=l;
  float nl=-(n[0]*lt[8]+n[1]*lt[9]+n[2]*lt[10]);if(nl<0)nl=0;float hemi=.86f+.14f*n[2];
  float s[4][3];int bad=0;for(int k=0;k<4;k++){float c[3];xf(cam,P+k*3,c);if(c[2]<.05f){bad=1;break;}s[k][0]=W*.5f+c[0]/c[2]*foc;s[k][1]=H*.5f-c[1]/c[2]*foc;s[k][2]=1/c[2];}if(bad)continue;
  for(int t=0;t<2;t++){int I[3]={0,1+t,2+t};float*a=s[I[0]],*b=s[I[1]],*c=s[I[2]];float A=(b[0]-a[0])*(c[1]-a[1])-(b[1]-a[1])*(c[0]-a[0]);if(A>=-1e-6f)continue;
   int x0=fmaxf(0,floorf(fminf(a[0],fminf(b[0],c[0])))),x1=fminf(W-1,ceilf(fmaxf(a[0],fmaxf(b[0],c[0])))),y0=fmaxf(0,floorf(fminf(a[1],fminf(b[1],c[1])))),y1=fminf(H-1,ceilf(fmaxf(a[1],fmaxf(b[1],c[1]))));
   for(int y=y0;y<=y1;y++)for(int x=x0;x<=x1;x++){float px=x+.5f,py=y+.5f,v=((px-a[0])*(c[1]-a[1])-(py-a[1])*(c[0]-a[0]))/A,w=((b[0]-a[0])*(py-a[1])-(b[1]-a[1])*(px-a[0]))/A;if(v<-1e-5f||w<-1e-5f||v+w>1.00001f)continue;
    float iz=a[2]*(1-v-w)+b[2]*v+c[2]*w,z=1/iz;if(z>=zb[y*W+x])continue;if(pass==0)zb[y*W+x]=z;float bw[3]={(1-v-w)*a[2]*z,v*b[2]*z,w*c[2]*z},U=0,V=0,p[3]={0,0,0};
    for(int k=0;k<3;k++){U+=bw[k]*uv[i*8+I[k]*2];V+=bw[k]*uv[i*8+I[k]*2+1];for(int j=0;j<3;j++)p[j]+=bw[k]*P[I[k]*3+j];}
    int tx=U*tw,ty=(1-V)*th;tx=tx<0?0:tx>=tw?tw-1:tx;ty=ty<0?0:ty>=th?th-1:ty;const unsigned char*T=tex+(ty*tw+tx)*4;unsigned char*O=out+(y*W+x)*3;
    if(pass==1){float vw=fabsf(n[0]*cam[8]+n[1]*cam[9]+n[2]*cam[10]),al=.09f+.30f*(1-vw)*(1-vw);static const float gl[3]={214,240,255};for(int k=0;k<3;k++){float cc=O[k]*(1-al)+gl[k]*al;O[k]=cc>255?255:cc;}}
    else if(fl>.5f)for(int k=0;k<3;k++){float cc=T[k]*1.12f;O[k]=cc>255?255:cc;}
    else{for(int j=0;j<3;j++)p[j]+=n[j]*.4f*unit;float sd=nl>0?lit(lt,ls,p,.3f*unit,2):0;static const float sky[3]={.70f,.73f,.80f},sun[3]={.52f,.47f,.38f};
     for(int k=0;k<3;k++){float cc=T[k]*(sky[k]*hemi+sun[k]*nl*sd);O[k]=cc>255?255:cc;}}}}}}
 free(zb);}
