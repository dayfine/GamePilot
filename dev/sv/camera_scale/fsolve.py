# fsolve.py: focal from taps of known yaw (closure rate x hold): for each tap pair, the focal where the RANSAC rotation's yaw
# equals the rate's yaw; also the focal with the most inliers at a 1.5 px reprojection threshold (self-calibration)
import sys,os,math,json,numpy as np
sys.path.insert(0,os.path.dirname(os.path.abspath(__file__))); import rotfit
RATE=float(os.environ.get('RATE','0.0880'))
H='/private/tmp/claude-501/areazero/s2/look/h%d.png'
RUNS=os.path.expanduser('~/.local/share/gamepilot/runs/')
T4=RUNS+'2026-12-16-99.57-area-zero-rock-spot-goal-walk-testing-4/frames/'; T1=RUNS+'2026-12-16-99.57-area-zero-rock-spot-goal-walk-testing-1/frames/'
holds64=[534,532,535,539,530,533,541,534]
pairs=[('h%d->h%d'%(i,i+1),H%i,H%(i+1),holds64[i+1] if i+1<8 else 534,+1) for i in range(7)]
pairs+=[('t4 b28',T4+'000273.jpg',T4+'000283.jpg',315,-1),('t4 b30',T4+'000314.jpg',T4+'000323.jpg',252,-1),('t4 b34',T4+'000370.jpg',T4+'000379.jpg',260,-1),
        ('t4 b47',T4+'000425.jpg',T4+'000437.jpg',546,+1),('t4 b55',T4+'000510.jpg',T4+'000522.jpg',588,-1),('t1 b10',T1+'000256.jpg',T1+'000266.jpg',315,-1),('t1 b13',T1+'000297.jpg',T1+'000306.jpg',252,-1)]
FS=np.arange(1000,1651,25)
res=[]
for name,a,b,hold,sgn in pairs:
    M=rotfit.matches(a,b)
    if M is None: print(name,'no match'); continue
    ys=[];ns=[]
    for f in FS:
        r=rotfit.rot(*M,f,thr=1.5/f*57.3)
        ys.append(abs(r[0]) if r else np.nan); ns.append(r[1] if r else 0)
    ys=np.array(ys); want=RATE*hold
    fx=np.interp(-want,-ys,FS) if np.all(np.isfinite(ys)) else np.nan
    fbest=FS[int(np.argmax(ns))]
    res.append((name,fx,fbest,max(ns)))
    print('%-9s hold %3d yaw@1101 %5.1f @1275 %5.1f  want %5.1f -> f %5.0f | most inliers at f %4d (%d)'%(name,hold,ys[np.searchsorted(FS,1100)],ys[np.searchsorted(FS,1275)],want,fx,fbest,max(ns)))
fx=np.array([r[1] for r in res if r[3]>=60 and np.isfinite(r[1])])
print('focal from known yaw (pairs with >=60 inliers): median %.0f  mean %.0f  sd %.0f  n=%d'%(np.median(fx),fx.mean(),fx.std(),len(fx)))
