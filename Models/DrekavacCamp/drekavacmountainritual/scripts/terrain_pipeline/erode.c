// Droplet hydraulic erosion (after H. T. Beyer 2015) + thermal relaxation.
// usage: erode in.f32 mask.f32 out.f32 N cellsize droplets seed
#include <stdio.h>
#include <stdlib.h>
#include <math.h>
#include <string.h>
static unsigned long long rs;
static inline double rnd(){ rs^=rs<<13; rs^=rs>>7; rs^=rs<<17; return (rs>>11)*(1.0/9007199254740992.0);}
int N; float *H,*M; double cell;
static inline void grad(double x,double y,double*h,double*gx,double*gy){
  int ix=(int)x, iy=(int)y; double u=x-ix, v=y-iy;
  int i=iy*N+ix; double a=H[i],b=H[i+1],c=H[i+N],d=H[i+N+1];
  *gx=(b-a)*(1-v)+(d-c)*v; *gy=(c-a)*(1-u)+(d-b)*u;
  *h=a*(1-u)*(1-v)+b*u*(1-v)+c*(1-u)*v+d*u*v;
}
int main(int argc,char**argv){
  N=atoi(argv[4]); cell=atof(argv[5]); long drops=atol(argv[6]); rs=atoll(argv[7])*2654435761ULL+1;
  H=malloc(sizeof(float)*N*N); M=malloc(sizeof(float)*N*N);
  FILE*f=fopen(argv[1],"rb"); fread(H,4,N*N,f); fclose(f);
  f=fopen(argv[2],"rb"); fread(M,4,N*N,f); fclose(f);
  // brush radius 3
  const int R=4; int bn=0; int bx[64],by[64]; double bw[64],ws=0;
  for(int dy=-R;dy<=R;dy++)for(int dx=-R;dx<=R;dx++){double d=sqrt(dx*dx+dy*dy); if(d<=R){bx[bn]=dx;by[bn]=dy;bw[bn]=R-d;ws+=R-d;bn++;}}
  for(int k=0;k<bn;k++)bw[k]/=ws;
  const double inertia=0.08, capK=5.0, minCap=0.01, dep=0.2, ero=0.12, evap=0.015, gravity=4.0; const int life=60;
  for(long n=0;n<drops;n++){
    double x=rnd()*(N-8)+4, y=rnd()*(N-8)+4;
    if(M[(int)y*N+(int)x]<0.05) continue;
    double dx=0,dy=0,sp=1,w=1,sed=0;
    for(int t=0;t<life;t++){
      int ix=(int)x, iy=(int)y; double u=x-ix,v=y-iy;
      double h,gx,gy; grad(x,y,&h,&gx,&gy);
      dx=dx*inertia-gx*(1-inertia); dy=dy*inertia-gy*(1-inertia);
      double L=sqrt(dx*dx+dy*dy); if(L<1e-9){double a=rnd()*6.283;dx=cos(a);dy=sin(a);} else {dx/=L;dy/=L;}
      x+=dx;y+=dy;
      if(x<4||y<4||x>=N-5||y>=N-5)break;
      double nh,ngx,ngy; grad(x,y,&nh,&ngx,&ngy);
      double dh=nh-h;
      double cap=fmax(-dh*sp*w*capK,minCap);
      double m=M[iy*N+ix];
      if(sed>cap||dh>0){
        double a=(dh>0)?fmin(dh,sed):(sed-cap)*dep;
        sed-=a;
        int i=iy*N+ix;
        H[i]+=a*(1-u)*(1-v)*m; H[i+1]+=a*u*(1-v)*m; H[i+N]+=a*(1-u)*v*m; H[i+N+1]+=a*u*v*m;
      } else {
        double a=fmin((cap-sed)*ero,-dh);
        for(int k=0;k<bn;k++){int j=(iy+by[k])*N+(ix+bx[k]); double e=a*bw[k]*M[j]; if(H[j]<e)e=H[j]; H[j]-=e; sed+=e;}
      }
      sp=sqrt(fmax(sp*sp+dh*gravity,0)); w*=(1-evap);
    }
  }
  f=fopen(argv[3],"wb"); fwrite(H,4,N*N,f); fclose(f);
  return 0;
}
