# closure.py RUN T0 [TOP]: a standing right-stick tap series (taps.py) closed on itself. Chains frame-to-frame camera
# rotations (SIFT on the top band, HUD out, RANSAC 3D rotation on rays) from the settled frame before the first tap to the
# settled frame after the last, plus the direct rotation start->end. Prints chain sum and direct residual for trial focals.
import os,sys,json,math,cv2,numpy as np
sys.path.insert(0,os.path.dirname(__file__)); import taps
run=sys.argv[1]; T0=float(sys.argv[2]); TOP=float(sys.argv[3]) if len(sys.argv)>3 else 0.5
G=[g for g in taps.groups(run) if abs(g[0][0]-T0)<1]; g=G[0]
t0=g[0][0]; t1=g[-1][0]+g[-1][1]; tot=sum(h for _,h,_ in g)
idx=[json.loads(l) for l in open(run+'/frames/index.jsonl')]
pre=[j for j in idx if j['t_ms']<t0-30]; start=pre[-1]
post=[j for j in idx if j['t_ms']>=t1+700]; end=post[0]
mid=[j for j in idx if start['t_ms']<j['t_ms']<end['t_ms']]
chain=[start]+mid+[end]
sift=cv2.SIFT_create(3000); bf=cv2.BFMatcher(); cache={}
def feat(f):
    if f not in cache:
        g=cv2.imread(run+'/frames/'+f,0); H,W=g.shape; m=np.full_like(g,255); m[int(H*TOP):,:]=0; m[int(H*0.7):,int(W*0.68):]=0
        cache[f]=(W,H)+sift.detectAndCompute(g,m)
    return cache[f]
def matches(fa,fb):
    W,H,ka,da=feat(fa); _,_,kb,db=feat(fb)
    if da is None or db is None or len(da)<5 or len(db)<5: return None
    mm=[a for a,c in bf.knnMatch(da,db,k=2) if a.distance<0.75*c.distance]
    if len(mm)<8: return None
    s=1920./W
    return np.array([ka[m.queryIdx].pt for m in mm])*s,np.array([kb[m.trainIdx].pt for m in mm])*s
def rays(p,f): v=np.stack([(p[:,0]-960)/f,(p[:,1]-540)/f,np.ones(len(p))],1); return v/np.linalg.norm(v,axis=1,keepdims=True)
def kabsch(a,b):
    U,S,Vt=np.linalg.svd(b.T@a); d=np.sign(np.linalg.det(U@Vt)); D=np.diag([1,1,d]); return U@D@Vt   # R a ~ b
rng=np.random.default_rng(0)
def rot(A,B,f,thr=0.35):
    a=rays(A,f);b=rays(B,f);best=None
    for _ in range(300):
        i=rng.choice(len(a),2,replace=False); R=kabsch(a[i],b[i])
        e=np.degrees(np.arccos(np.clip(np.sum((a@R.T)*b,1),-1,1))); n=(e<thr).sum()
        if best is None or n>best[0]: best=(n,e<thr)
    n,inl=best
    if n<8: return None
    R=kabsch(a[inl],b[inl])
    # yaw: rotation about camera's -y (up). b = R a ; right turn -> points move left (x decreases)
    w=np.array([R[2,1]-R[1,2],R[0,2]-R[2,0],R[1,0]-R[0,1]])/2; ang=math.degrees(math.atan2(np.linalg.norm(w),(np.trace(R)-1)/2))
    ax=w/np.linalg.norm(w) if np.linalg.norm(w)>0 else w
    return -ang*np.sign(ax[1]) if True else ang, int(n), ax
fs=[float(x) for x in os.environ.get('FS','900 1000 1101 1200 1300 1400 1500').split()]
M=[matches(a['file'],b['file']) for a,b in zip(chain,chain[1:])]
D=matches(start['file'],end['file'])
print('%s taps=%d tot_hold=%.0f start=%s end=%s chain=%d frames, pairs unmatched=%d'%(os.path.basename(run),len(g),tot,start['file'],end['file'],len(chain),sum(m is None for m in M)))
for f in fs:
    s=0;bad=0;parts=[]
    for m in M:
        r=rot(*m,f) if m is not None else None
        if r is None: bad+=1; parts.append('x'); continue
        s+=r[0]; parts.append('%+.0f/%d'%(r[0],r[1]))
    d=rot(*D,f) if D is not None else None
    print(' f=%4.0f chain %+7.1f (bad %d) direct %s  axis %s | %s'%(f,s,bad,'%+6.1f/%d'%(d[0],d[1]) if d else '-', np.round(d[2],2) if d else '', ' '.join(parts)))
