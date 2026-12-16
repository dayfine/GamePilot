# rotfit.py: camera rotation between two frames: SIFT on the top band (HUD out), RANSAC 3D rotation on rays; yaw right +
import math,cv2,numpy as np
sift=cv2.SIFT_create(3000); bf=cv2.BFMatcher(); _cache={}
def feat(path,top=0.5):
    k=(path,top)
    if k not in _cache:
        g=cv2.imread(path,0); H,W=g.shape; m=np.full_like(g,255); m[int(H*top):,:]=0; m[int(H*0.7):,int(W*0.68):]=0
        _cache[k]=(W,H)+sift.detectAndCompute(g,m)
    return _cache[k]
def matches(pa,pb,top=0.5):
    W,H,ka,da=feat(pa,top); W2,_,kb,db=feat(pb,top)
    if da is None or db is None or len(da)<5 or len(db)<5: return None
    mm=[a for a,c in bf.knnMatch(da,db,k=2) if a.distance<0.75*c.distance]
    if len(mm)<8: return None
    return np.array([ka[m.queryIdx].pt for m in mm])*1920./W,np.array([kb[m.trainIdx].pt for m in mm])*1920./W2
def rays(p,f): v=np.stack([(p[:,0]-960)/f,(p[:,1]-540)/f,np.ones(len(p))],1); return v/np.linalg.norm(v,axis=1,keepdims=True)
def kabsch(a,b):
    U,S,Vt=np.linalg.svd(b.T@a); d=np.sign(np.linalg.det(U@Vt)); return U@np.diag([1,1,d])@Vt
def rot(A,B,f,thr=0.35,seed=0):
    rng=np.random.default_rng(seed); a=rays(A,f);b=rays(B,f);best=None
    for _ in range(300):
        i=rng.choice(len(a),2,replace=False); R=kabsch(a[i],b[i])
        e=np.degrees(np.arccos(np.clip(np.sum((a@R.T)*b,1),-1,1))); n=(e<thr).sum()
        if best is None or n>best[0]: best=(n,e<thr)
    n,inl=best
    if n<8: return None
    R=kabsch(a[inl],b[inl]); w=np.array([R[2,1]-R[1,2],R[0,2]-R[2,0],R[1,0]-R[0,1]])/2
    ang=math.degrees(math.atan2(np.linalg.norm(w),(np.trace(R)-1)/2)); ax=w/max(np.linalg.norm(w),1e-9)
    return -ang*np.sign(ax[1]),int(n),ax
