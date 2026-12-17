# taps.py RUN...: standing right-stick tap series from inputs.tsv (left stick 0), grouped when gaps < 3 s; frames around
import os,sys,json,glob
def segs(run):
    rows=[]
    for l in open(run+'/inputs.tsv'):
        if l.startswith('#'): continue
        p=l.rstrip('\n').split('\t')
        try: rows.append((float(p[0]),float(p[1]),float(p[2]),float(p[3]),float(p[4])))
        except: pass
    out=[]
    for a,b in zip(rows,rows[1:]):
        if abs(a[3])>0.5 and abs(a[4])<0.2 and abs(a[1])<0.1 and abs(a[2])<0.1: out.append((a[0],b[0]-a[0],a[3]))
        elif (abs(a[1])>0.1 or abs(a[2])>0.1): out.append((a[0],b[0]-a[0],None))
    return out
def groups(run):
    s=segs(run); g=[];cur=[]
    for x in s:
        if cur and (x[0]-(cur[-1][0]+cur[-1][1])>3000 or x[2] is None or (cur and x[2] is not None and (x[2]>0)!=(cur[-1][2]>0))):
            g.append(cur);cur=[]
        if x[2] is not None: cur.append(x)
    if cur: g.append(cur)
    return g
if __name__=='__main__':
    for run in sys.argv[1:]:
        if not os.path.exists(run+'/inputs.tsv'): continue
        try: G=groups(run)
        except Exception as e: continue
        idx=[json.loads(l) for l in open(run+'/frames/index.jsonl')] if os.path.exists(run+'/frames/index.jsonl') else []
        for g in G:
            tot=sum(h for _,h,_ in g)
            if tot<3000: continue
            t0=g[0][0];t1=g[-1][0]+g[-1][1]
            nf=sum(1 for j in idx if t0-1500<=j['t_ms']<=t1+2500)
            print('%-55s %8.0f n=%2d dir=%+d tot=%5.0f holds=%s frames=%d'%(os.path.basename(run),t0,len(g),g[0][2],tot,sorted(set(int(round(h/10)*10) for _,h,_ in g)),nf))
