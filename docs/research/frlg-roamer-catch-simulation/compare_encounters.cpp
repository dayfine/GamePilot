#define NOMAIN
#include "battle_model.cpp"
Pol mk(int xa,int dt,int mask,bool kn,bool cont,bool dtF=false){Pol p;p.nxa=xa;p.ndt=dt;p.mask=mask;p.known=kn;p.cont=cont;p.dtFirst=dtF;return p;}
// split 42: chip free at the check, then catch. 41: chip free at the check, sleep, catch.
Camp camp2(Rng&r,int split,const Pol&p){ if(split!=42&&split!=1)return campaign(r,split,p,0);
 Camp c{};Mon f=mkFoe(r,ENTEI);Hau h=mkH(r);St st{f.M,0};if(split==42){st.hp-=100;c.t+=11;}
 bool first=split==1;while(true){if(!first)c.t+=T_PRE+hunt(r)+T_INTRO;first=false;Res x=battle(r,f,h,st,p,0);c.t+=x.t;c.battles++;if(x.o==CAUGHT){c.balls=x.balls;return c;}}}
void rp(const char*nm,int sp,const Pol&p,int n){Rng r(1234+sp);vector<double>t;double s=0,s2=0,b=0,bt=0;int in=0;vector<int>bl;for(int i=0;i<n;i++){Camp c=camp2(r,sp,p);double m=c.t/60;t.push_back(m);s+=m;s2+=m*m;b+=c.balls;bt+=c.battles;in+=m<=120;bl.push_back(c.balls);}
 sort(t.begin(),t.end());sort(bl.begin(),bl.end());double m=s/n;printf("%-20s s%-2d p/battle %.1f%% mean %.0f(+-%.1f) med %.0f [%.0f-%.0f] <2h %.1f%% balls %.1f p90 %d\n",nm,sp,100*n/bt,m,sqrt((s2/n-m*m)/n),t[n/2],t[n/10],t[n*9/10],100.0*in/n,b/n,bl[n*9/10]);}
int main(){int n=100000;
 struct NP{const char*n;Pol p,q;};
 vector<NP> v={{"current",mk(2,0,0,0,0),mk(2,0,0,0,0)},{"current+cont",mk(2,0,0,0,1),mk(2,0,0,0,1)},{"Taunt",mk(2,0,8,1,1),mk(2,0,8,1,1)},{"DT5",mk(2,5,0,0,1),mk(2,5,0,0,1)},{"Taunt+DT",mk(2,5,16,1,1),mk(2,5,16,1,1)}};
 puts("mean hunt 17 min");for(int s:{4,5,41,31,32,42,2,1})for(auto&x:v)rp(x.n,s,x.p,n);
 puts("Taunt naive (no knowledge of N), XA0/1, chosen on turn 4");rp("Taunt naive",4,mk(2,0,8,0,1),n);rp("XA0",4,mk(0,0,0,0,1),n);rp("XA1",4,mk(1,0,0,0,1),n);rp("XA3",4,mk(3,0,0,0,1),n);
 {Pol p=mk(2,0,0,0,1);p.etherHyp=2;rp("2 Ethers",4,p,n);p=mk(2,0,8,1,1);p.etherHyp=2;rp("Taunt 2 Ethers",4,p,n);p=mk(2,0,0,0,1);p.evItem=5;rp("Lax Incense",4,p,n);p=mk(2,0,8,1,1);p.evItem=5;rp("Taunt+Lax",4,p,n);p=mk(2,0,0,0,1);p.nconf=1;rp("Confuse1",4,p,n);}
 for(double sc:{0.18,0.6,1.4}){H_SCALE=sc;printf("--- hunt mean %.1f min\n",huntMean()/60);for(int s:{4,5,41,31,42,2})for(int i:{0,2,3})rp(v[i].n,s,v[i].p,40000);}
 H_SCALE=1;for(double pre:{30.0,300.0}){T_PRE=pre;printf("--- restart %.0f s\n",pre);for(int s:{4,31,2})for(int i:{0,2})rp(v[i].n,s,v[i].p,40000);}T_PRE=72;
 puts("--- by banked N");for(int N=2;N<=5;N++){Stat a=eval(ENTEI,2,v[0].p,400000,5,N),b=eval(ENTEI,2,v[2].p,400000,5,N);printf("N%d current %.4f taunt %.4f\n",N,a.p,b.p);}
 // Raikou record: exact per-start chances -> distribution of catches in 26, simulated balls
 {Rng r(9);Pol a=mk(0,0,0,0,0),b=mk(2,0,0,0,0);int T=100000;int c[27]={0};int lo=0;double sb=0;vector<int>w;for(int i=0;i<T;i++){Mon f=mkFoe(r,RAIKOU);Hau h=mkH(r);int k=0,bl=0;for(int j=0;j<26;j++){int mode=j<6?0:j<17?1:2;St st{f.M-(mode?100:0),mode==2?3:0};Res x=battle(r,f,h,st,j<16?a:b,0);k+=x.o==CAUGHT;bl+=x.balls;}c[k]++;sb+=bl;lo+=bl>=194;w.push_back(bl);}
 sort(w.begin(),w.end());printf("Raikou: P0 %.3f P<=1 %.3f P<=2 %.3f; balls/battle %.2f [%.2f-%.2f] P(>=194) %.3f\n",c[0]/1e5,(c[0]+c[1])/1e5,(c[0]+c[1]+c[2])/1e5,sb/T/26,w[T/10]/26.,w[9*T/10]/26.,lo/1e5);}
}
