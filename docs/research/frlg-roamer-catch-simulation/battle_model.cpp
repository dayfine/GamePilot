// FRLG shiny-roamer catch simulator. Mechanics from pokefirered HEAD; timings from the Raikou logs.
#include <cstdio>
#include <cstdlib>
#include <cstdint>
#include <cmath>
#include <vector>
#include <string>
#include <algorithm>
#include <cstring>
using namespace std;
struct Rng{uint64_t s[2];Rng(uint64_t a){s[0]=a*0x9E3779B97F4A7C15ull+1;s[1]=a^0xD1B54A32D192ED03ull;for(int i=0;i<20;i++)n();}
 uint64_t n(){uint64_t a=s[0],b=s[1];s[0]=b;a^=a<<23;s[1]=a^b^(a>>17)^(b>>26);return s[1]+b;}
 int r16(){return (n()>>40)&0xFFFF;} double u(){return (n()>>11)*(1.0/9007199254740992.0);} int mod(int m){return r16()%m;}};
enum Kind{ENTEI,RAIKOU};
// times, seconds (measured except TAUNT/DT/CONF, taken equal to other moves)
double T_ML=7.8,T_HYP=7.4,T_NS=9.6,T_TAUNT=7.6,T_DT=7.6,T_BALL=17.6,T_XA=14.9,T_FR=34.8,T_CURE=28.9,T_LOSS=7,T_CATCH=60;
double T_PRE=72,T_LOAD=15.5,T_INTRO=4.8,T_SAVE=22,T_FLY=15;
double H_OFF=55,H_PASS=34.5,H_P=0.0360,H_SCALE=1;
double SHAKE[2][2]; // unused
static const int ACC[13][2]={{33,100},{36,100},{43,100},{50,100},{60,100},{75,100},{1,1},{133,100},{166,100},{2,1},{233,100},{133,50},{3,1}};
int isq(int x){return (int)floor(sqrt((double)x));}
int ballOdds(int M,int H,bool slp,bool par=false){int o=3*(3*M-2*H)/(3*M); if(slp)o*=2; if(par)o=o*15/10; if(o==0)return 0; int q=isq(isq(16711680/o)); return 1048560/q;}
bool throwBall(Rng&r,int M,int H,bool slp){int o=ballOdds(M,H,slp); for(int i=0;i<4;i++) if(r.r16()>=o) return false; return true;}
bool roarWorks(Rng&r,int la,int lt){ if(la>=lt)return true; int x=r.r16()&0xFF; return !(((x*(la+lt))>>8)+1<=lt/4);}
bool hits(Rng&r,int acc,int stage,int evItem=0){ int b=max(0,min(12,stage+6)); int c=ACC[b][0]*acc/ACC[b][1]; c=c*(100-evItem)/100; return r.mod(100)+1<=c;}
int stat(int base,int iv,int ev,int L,double nat){return (int)(((2*base+iv+ev/4)*L/100+5)*nat+1e-9);}
struct Mon{Kind k;int M,atk,def,spa,spe;};
struct Hau{int M,def,spd,spe;};
double nat(Rng&r){double u=r.u();return u<.2?1.1:u<.4?.9:1;}
Mon mkFoe(Rng&r,Kind k){Mon m;m.k=k;int iv=r.r16()&31,ia=r.r16()&7;bool e=k==ENTEI;
 m.M=(2*(e?115:90)+iv)*50/100+60;double n1=1,n2=1;int up=r.mod(5),dn=r.mod(5);auto f=[&](int i){return up==dn?1.0:i==up?1.1:i==dn?.9:1.0;};
 m.atk=stat(e?115:85,ia,0,50,f(0));m.def=stat(e?85:75,0,0,50,f(1));m.spe=stat(e?100:115,0,0,50,f(2));m.spa=stat(e?90:115,0,0,50,f(3));return m;}
Hau mkH(Rng&r){Hau h;int up=r.mod(5),dn=r.mod(5);auto f=[&](int i){return up==dn?1.0:i==up?1.1:i==dn?.9:1.0;};auto iv=[&]{return r.r16()&31;};auto ev=[&]{return r.mod(86);};
 h.M=2*45+iv()+ev()/4+110;h.def=stat(45,iv(),ev(),100,f(1));h.spe=stat(95,iv(),ev(),100,f(2));h.spd=stat(55,iv(),ev(),100,f(4));return h;}
struct Pol{int nxa=2,ndt=0,mask=0,nconf=0;bool dtFirst=true;bool cont=false;bool known=false;int maxballs=58;int evItem=0;double chip=.67;bool xaAwakeFirst=false;bool nsLate=false;
  bool stopAsleep=false; int etherHyp=0; bool dtAny=false; int xaFrom=1;};
struct St{int hp;int slp;}; // foe state
enum Out{CAUGHT,ROAR,FAINTFOE,NOPP,NOBALL,HFAINT,BANKED,TURNS};
struct Res{Out o;double t;int balls,hyp,taunt,roarTry;St st;};
// foe deals damage: cat special
int dmg(Rng&r,int pow,int A,int D,bool stab){int d=22*pow*A/D/50+2; if(r.mod(16)==0)d*=2; if(stab)d=d*15/10; d=d*(100-r.mod(16))/100; return max(1,d);}
Res battle(Rng&r,const Mon&f,const Hau&h,St st,const Pol&p,int bankN=0){
 Res R{};int hp=h.M;bool burn=false,par=false;int wrap=0,acc=0,ev=0,taunt=0,conf=0;bool trapped=false,mlUsed=false;int ppH=20+20*p.etherHyp,ppT=20,ppD=15,ppC=10;
 int fr=4,mp=5,hy=6,fh=6;int balls=0,xa=0,dt=0,cf=0;double t=0;int k=0;int turn=0;
 auto fin=[&](Out o){R.o=o;R.t=t+(o==CAUGHT?T_CATCH:T_LOSS);R.balls=balls;R.st=st;return R;};
 while(true){turn++; if(turn>250)return fin(TURNS);
  if(balls>=p.maxballs)return fin(NOBALL);
  bool asleep=st.slp>0; if(asleep)k++;else k=0;
  // choose
  enum A{ML,NS,HYP,TA,DT,CF,XA,BALL,MED,CURE}a; int heal=0;
  bool due=false;
  if(hp*2<=h.M&&(fr||mp||hy)){a=MED;due=true;} else if((burn||par)&&(fh||fr)){a=CURE;due=true;}
  if(due&&!asleep&&hp*4>h.M&&ppH>0&&trapped)due=false,a=HYP;
  else if(due){}
  else if(!mlUsed)a=ML;
  else if(balls==0&&st.hp>p.chip*f.M&&(!p.nsLate||asleep)&&!(p.nsLate&&false))a=NS;
  else if(!asleep&&ppH>0){ if(p.xaAwakeFirst&&taunt>0&&xa<p.nxa)a=XA; else a=HYP;}
  else if(!asleep&&!p.cont)return fin(NOPP);
  else{
   if(p.stopAsleep&&asleep&&st.hp<=p.chip*f.M){t+=7;R.o=BANKED;R.t=t;R.st=st;R.balls=balls;return R;}
   bool wantT=false;
   if(taunt==0&&ppT>0&&p.mask){ if(!asleep)wantT=true; else if(bankN&&p.known&&turn<=bankN+1) wantT=(turn==bankN+1); else wantT=(p.mask>>k)&1; }
   if(wantT)a=TA;
   else if(p.nconf&&cf<p.nconf&&conf==0&&ppC>0)a=CF;
   else if(p.dtFirst&&dt<p.ndt&&ppD>0)a=DT;
   else if(xa<p.nxa&&turn>=p.xaFrom)a=XA;
   else if(dt<p.ndt&&ppD>0)a=DT;
   else a=BALL;}
  // foe chooses at turn start
  int fm; if(!trapped)fm=-1; else {do{fm=r.r16()&3;}while(taunt>0&&fm==1);} // slot1 = Roar both species
  bool item=(a==XA||a==BALL||a==MED||a==CURE);
  int over=-1;
  auto me=[&]{
   if(hp<=0)return;
   if(!item&&par&&r.mod(4)==0){t+=6;return;}
   switch(a){
   case ML:t+=T_ML;mlUsed=true;trapped=true;break;
   case NS:t+=T_NS;st.hp-=100;if(st.hp<=0)over=FAINTFOE;break;
   case HYP:t+=T_HYP;ppH-=2;R.hyp++; if(st.slp==0&&hits(r,60,acc)){st.slp=2+(r.r16()&3);k=0;}break;
   case TA:t+=T_TAUNT;ppT-=2;R.taunt++;if(taunt==0)taunt=2;break;
   case DT:t+=T_DT;ppD--;dt++;ev=min(6,ev+1);break;
   case CF:t+=T_TAUNT;ppC-=2;cf++;if(conf==0)conf=2+r.mod(4);break;
   case XA:t+=T_XA;xa++;acc=min(6,acc+1);break;
   case MED:t+=T_FR;if(fr){fr--;hp=h.M;burn=par=false;}else if(mp){mp--;hp=h.M;}else{hy--;hp=min(h.M,hp+200);}break;
   case CURE:t+=T_CURE;if(fh)fh--;else{fr--;hp=h.M;}burn=par=false;break;
   case BALL:t+=T_BALL;balls++;if(throwBall(r,f.M,st.hp,st.slp>0))over=CAUGHT;break;}
  };
  auto foe=[&]{
   if(over>=0||hp<=0)return;
   if(fm==-1){return;} // tried to flee: "can't escape" (HandleAction_Run) - no sleep tick
   if(st.slp>0){st.slp--;if(st.slp>0)return;}
   if(taunt>0&&fm==1)return;
   if(conf>0){conf--;if(conf>0&&(r.r16()&1)){st.hp-=22*40*f.atk/f.def/50+2;if(st.hp<=0)over=FAINTFOE;return;}}
   if(fm==1){R.roarTry++;if(hits(r,100,-ev,p.evItem)&&roarWorks(r,50,100))over=ROAR;return;}
   if(f.k==ENTEI){
    if(fm==0){if(hits(r,100,-ev,p.evItem)){hp-=dmg(r,40,f.spa,h.spd,true);if(!burn&&!par&&r.mod(100)<10)burn=true;}}
    else if(fm==2){if(hits(r,70,-ev,p.evItem)){hp-=dmg(r,15,f.spa,h.spd,true);if(!wrap)wrap=3+(r.r16()&3);}}
   }else{
    if(fm==0){if(hits(r,100,-ev,p.evItem)){hp-=dmg(r,40,f.spa,h.spd,true);if(!burn&&!par&&r.mod(100)<10)par=true;}}
    else if(fm==3){if(hits(r,100,-ev,p.evItem)){hp-=dmg(r,65,f.spa,h.spd,true);if(!burn&&!par&&r.mod(100)<30)par=true;}}
   }
  };
  int hs=par?h.spe/4:h.spe; bool foeFirst=!item&&fm>=0&&( (f.k==RAIKOU&&fm==2) || (fm!=1&&f.spe>hs));
  if(foeFirst){foe();if(over<0)me();}else{me();foe();}
  if(over>=0)return fin((Out)over);
  if(hp>0&&burn)hp-=h.M/8; if(hp>0&&wrap){wrap--;if(wrap)hp-=h.M/16;}
  if(taunt)taunt--;
  if(hp<=0)return fin(HFAINT);
 }}
double hunt(Rng&r){double u=r.u();int n=1+(int)floor(log(1-u)/log(1-H_P));return (H_OFF+n*H_PASS)*H_SCALE;}
double huntMean(){return (H_OFF+H_PASS/H_P)*H_SCALE;}
double overhead(){return T_LOAD+(T_PRE-T_LOAD)+huntMean()+T_INTRO;}
// quick per-battle stats; mode: 0 full HP awake,1 chipped awake,2 chipped+banked (N 2..5)
struct Stat{double p,t,balls,sp,obj;double pr[8];double winballs;};
Stat eval(Kind kd,int mode,const Pol&p,int n,uint64_t seed,int fixN=0){Rng r(seed);Stat s{};long win=0;double tt=0,b=0,wb=0;double c[8]={0};
 for(int i=0;i<n;i++){Mon f=mkFoe(r,kd);Hau h=mkH(r);St st{f.M,0};int N=0;if(mode>=1)st.hp-=100;if(mode==2){N=fixN?fixN:2+(r.r16()&3);st.slp=N;}
  Res x=battle(r,f,h,st,p,N);tt+=x.t;b+=x.balls;c[x.o]++;if(x.o==CAUGHT){win++;wb+=x.balls;}}
 s.p=(double)win/n;s.sp=sqrt(s.p*(1-s.p)/n);s.t=tt/n;s.balls=b/n;s.winballs=wb/max(1L,win);s.obj=(overhead()+s.t)/s.p;for(int i=0;i<8;i++)s.pr[i]=c[i]/n;return s;}
string desc(const Pol&p){char b[200];string m;for(int k=1;k<=5;k++)if((p.mask>>k)&1)m+=char('0'+k);snprintf(b,200,"XA%d DT%d T[%s]%s%s%s C%d",p.nxa,p.ndt,m.c_str(),p.known?"known":"",p.cont?" cont":"",p.dtFirst?"":" XAfirst",p.nconf);return b;}
// campaign. split: 4 = chip|sleep|catch, 31 = chip|catch, 32 = (trapped chip+sleep)|catch, 2 = all in one after the check, 5 = chip+sleep same session (no save between)
struct Camp{double t;int battles,balls,fails;};
Camp campaign(Rng&r,int split,const Pol&p,double missRead){Camp c{};Mon f=mkFoe(r,ENTEI);Hau h=mkH(r);St st{f.M,0};int N=0;
 if(split==4||split==31||split==5||split==41){ if(split!=41)c.t+=T_PRE+hunt(r)+T_INTRO+11; else c.t+=11; st.hp-=100; if(split!=5)c.t+=T_SAVE;}
 if(split==4||split==5||split==41){ if(split!=5)c.t+=T_PRE; else c.t+=T_FLY; while(true){c.t+=hunt(r)+T_INTRO+10; if(r.mod(100)<60){N=2+(r.r16()&3); if(r.u()<missRead)c.t+=T_FLY+hunt(r)+T_INTRO+7; break;} c.t+=T_FLY;} st.slp=N;c.t+=T_SAVE;}
 if(split==32){Pol q=p;q.stopAsleep=true;q.nxa=0;q.ndt=0;q.mask=0; while(true){c.t+=T_PRE+hunt(r)+T_INTRO;Res x=battle(r,f,h,st,q);c.t+=x.t;if(x.o==BANKED){st=x.st;N=st.slp;c.t+=T_SAVE;break;}c.fails++;}}
 while(true){c.t+=T_PRE+hunt(r)+T_INTRO;Pol u=p;if(c.battles==0)u.known=false;Res x=battle(r,f,h,st,u,N);c.t+=x.t;c.battles++;if(x.o==CAUGHT){c.balls=x.balls;return c;}}
}
void rep(const char*name,int split,const Pol&p,int n,double miss,uint64_t seed){Rng r(seed);vector<double>t;double sb=0,sn=0;long in2=0;vector<int>bl;double s2=0,s=0;
 for(int i=0;i<n;i++){Camp c=campaign(r,split,p,miss);t.push_back(c.t/60);s+=c.t/60;s2+=c.t/60*c.t/60;sb+=c.balls;sn+=c.battles;in2+=c.t<=7200;bl.push_back(c.balls);}
 sort(t.begin(),t.end());sort(bl.begin(),bl.end());double m=s/n;double q=(double)in2/n;
 printf("%-34s split%-2d perbattle %.3f | mean %.0f +-%.1f med %.0f [%.0f-%.0f] min | <2h %.1f%% +-%.1f | balls mean %.1f p90 %d | battles %.2f\n",name,split,n/sn,m,sqrt((s2/n-m*m)/n),t[n/2],t[n/10],t[9*n/10],q*100,100*sqrt(q*(1-q)/n),sb/n,bl[9*n/10],sn/n);}
#ifndef NOMAIN
int main(int ac,char**av){string m=ac>1?av[1]:"test";
 if(m=="test"){Rng r(7);
  for(int M:{175,182,190})for(int H:{M,M-100,M/2,M/2+1}){int a=ballOdds(M,H,true),b=ballOdds(M,H,false);printf("M%d H%d asleep exact %.4f%% awake %.4f%%\n",M,H,100*pow(a/65536.0,4),100*pow(b/65536.0,4));}
  long w=0,n=40000000;for(long i=0;i<n;i++)w+=throwBall(r,182,82,true);printf("MC asleep %.4f%% +-%.4f\n",100.0*w/n,100*sqrt(.016/n));
  w=0;for(long i=0;i<n;i++)w+=throwBall(r,182,82,false);printf("MC awake %.4f%%\n",100.0*w/n);
  w=0;n=10000000;for(long i=0;i<n;i++)w+=roarWorks(r,50,100);printf("Roar works %.5f exact %.5f\n",(double)w/n,213/256.0);
  for(int s=0;s<=3;s++){w=0;for(int i=0;i<4000000;i++)w+=hits(r,60,s);printf("Hyp +%d: %.4f\n",s,w/4e6);}
  // sleep length through battle(): huge HP proxies: count balls until awake with no taunt
  long cnt[6]={0};for(int i=0;i<4000000;i++){int s=2+(r.r16()&3);int balls=0;s--; /*hyp turn*/ while(s>0){balls++;s--;}cnt[balls]++;}
  for(int i=1;i<5;i++)printf("balls/hyp %d: %.4f\n",i,cnt[i]/4e6);
 }
 if(m=="raikou"){ // baseline check by the phases the run really had
  Pol p;p.nxa=0;Pol q; 
  // 6 usable battles from 100% (+4 lost), 10 chipped no XA..., 1 chipped XA, 8 banked N=3
  Stat a=eval(RAIKOU,0,p,2000000,1),b=eval(RAIKOU,1,p,2000000,2),c=eval(RAIKOU,1,q,2000000,3),d=eval(RAIKOU,2,q,2000000,4,3),e=eval(RAIKOU,2,q,2000000,5);
  for(auto&s:{a,b,c,d,e})printf("p %.4f balls %.2f battle %.0f s; roar %.3f nopp %.3f noball %.3f haunter %.3f foefaint %.3f\n",s.p,s.balls,s.t,s.pr[ROAR],s.pr[NOPP],s.pr[NOBALL],s.pr[HFAINT],s.pr[FAINTFOE]);
 }
 if(m=="grid"){int n=ac>2?atoi(av[2]):60000;if(ac>3)H_SCALE=atof(av[3]);
  struct C{double o;Pol p;Stat s;int mode;};
  for(int mode=0;mode<3;mode++)for(int fam=0;fam<4;fam++){vector<C>v;
   for(int x=0;x<=4;x++)for(int d=0;d<=((fam&2)?6:0);d++)for(int mk=0;mk<((fam&1)?16:1);mk++)for(int kn=0;kn<((mode==2&&(fam&1))?2:1);kn++)for(int ct=0;ct<2;ct++)for(int df=0;df<((fam&2)?2:1);df++){
    if((fam&1)&&!mk)continue; if((fam&2)&&!d)continue;Pol p;p.nxa=x;p.ndt=d;p.mask=mk<<1;p.known=kn;p.cont=ct;p.dtFirst=df==0;
    Stat s=eval(ENTEI,mode,p,n,11);v.push_back({s.obj,p,s,mode});}
   partial_sort(v.begin(),v.begin()+min<size_t>(12,v.size()),v.end(),[](const C&a,const C&b){return a.o<b.o;});
   printf("== mode %d %s\n",mode,fam==0?"none":fam==1?"taunt":fam==2?"DT":"both");
   for(int i=0;i<(int)min<size_t>(3,v.size());i++){Stat s=eval(ENTEI,mode,v[i].p,n*8,99);printf("  %-28s p %.4f+-%.4f t %.0f balls %.1f win %.1f roar %.2f nopp %.2f noball %.2f hf %.3f | min/catch %.1f\n",desc(v[i].p).c_str(),s.p,s.sp,s.t,s.balls,s.winballs,s.pr[ROAR],s.pr[NOPP],s.pr[NOBALL],s.pr[HFAINT],s.obj/60);}
  }}
}
#endif
