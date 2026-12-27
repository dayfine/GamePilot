// Entei from the banked save: asleep with 3 turns on its counter (it wakes on turn 4 of every battle seen).
// Question: which order of moves gives the fewest minutes per catch from here?
#define NOMAIN
#include "battle_model.cpp"
int main(int ac,char**av){
 int n=ac>1?atoi(av[1]):400000;
 struct V{const char*n;Pol p;};vector<V>v;
 auto add=[&](const char*nm,int xa,int from,int dt,int mask,bool known,bool cont){Pol p;p.nxa=xa;p.xaFrom=from;p.ndt=dt;p.mask=mask;p.known=known;p.cont=cont;p.dtFirst=false;p.maxballs=199;v.push_back({nm,p});};
 add("current: XA XA, no Taunt",2,1,0,0,0,0);
 add("current + balls when out of PP",2,1,0,0,0,1);
 add("one XA first",1,1,0,0,0,1);
 add("no XA",0,1,0,0,0,1);
 add("2 XA only after the first wake",2,5,0,0,0,1);
 add("1 XA only after the first wake",1,5,0,0,0,1);
 add("Taunt on turn 4 only",2,1,0,32,1,1);
 add("Taunt turn 4 + 3rd sleep turn",2,1,0,8,1,1);
 add("Taunt turn 4 + 2nd sleep turn",2,1,0,4,1,1);
 add("Taunt as above(3rd), 1 XA",1,1,0,8,1,1);
 add("Double Team x5, no Taunt",2,1,5,0,0,1);
 add("Taunt(3rd) + Double Team x3",2,1,3,8,1,1);
 for(double mean:{13.0,8.0,20.0}){H_SCALE=1;H_SCALE=mean*60/huntMean();
  printf("== hunt mean %.0f min\n%-34s %7s %7s %6s %6s %6s %6s %9s\n",mean,"order","catch%","balls","battle","roar%","1ball%","noPP%","min/catch");
  for(auto&x:v){Rng r(77);long win=0,one=0,roar=0,nopp=0;double t=0,b=0;
   for(int i=0;i<n;i++){Mon f=mkFoe(r,ENTEI);Hau h=mkH(r);St st{f.M-100,3};Res q=battle(r,f,h,st,x.p,3);t+=q.t;b+=q.balls;win+=q.o==CAUGHT;roar+=q.o==ROAR;nopp+=q.o==NOPP;one+=q.o==ROAR&&q.balls<=1;}
   double p=(double)win/n;printf("%-34s %6.1f%% %7.2f %5.0fs %5.0f%% %5.0f%% %5.0f%% %6.0f+-%.0f\n",x.n,100*p,b/n,t/n,100.*roar/n,100.*one/n,100.*nopp/n,(overhead()+t/n)/p/60,(overhead()+t/n)/p/60*sqrt((1-p)/p/n));}}
 H_SCALE=1;H_SCALE=13*60/huntMean();
 puts("== banked sleep counter, hunt 13 min: min/catch current | Taunt(3rd)");
 for(int N=2;N<=5;N++){double o[2];int k=0;for(int j:{1,7}){Rng r(5);long w=0;double t=0;for(int i=0;i<n;i++){Mon f=mkFoe(r,ENTEI);Hau h=mkH(r);St st{f.M-100,N};Res q=battle(r,f,h,st,v[j].p,N);t+=q.t;w+=q.o==CAUGHT;}o[k++]=(overhead()+t/n)/((double)w/n)/60;}printf("N%d  %.0f | %.0f\n",N,o[0],o[1]);}
}
