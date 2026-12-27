"""Measure hunt, battle and turn times from the watch logs of roamer catch runs.

Usage: measure_timings.py RUN_FOLDER_GLOB
"""
import sys
import json,glob,os,re,statistics as S
B=sys.argv[1]
act=[];end=[];battles=0;balls=0;hyp=0;hypok=0;batt=[];hunts=[];cens=[];pre=[];load=[];total=0;intro=[];passT=[];enc_to_first=[]
cyc=[];roars=0;wakes=0;passes_found=[];allp=0;rel=[]
for p in sorted(glob.glob(B)):
    try:L=[json.loads(l) for l in open(p+'/watch_log.jsonl')]
    except Exception:continue
    if not L:continue
    n=os.path.basename(p); L=[(l['unix_ms']/1000,l['line']) for l in L]; t0=L[0][0]; total+=L[-1][0]-t0
    is02='roamer-catch' in n
    hs=None;last=None;inb=False;pc=0;prev=None;reset=None;lastp=None
    for t,x in L:
        if x.startswith('Soft reset: A') : reset=t
        if x.startswith('Soft reset completed') and reset: load.append(t-reset)
        if re.search(r'#3 (catch|chip|sleep|bank)_roamer: start',x): hs=t; pre.append(t-t0); lastp=None
        if ' is on ' in x and 'Roamer' in x:
            pc+=1; allp+=1
            if lastp: passT.append(t-lastp)
            lastp=t
        if 'a wild ' in x: lastp=None
        if 'verdict=shiny' in x:
            if hs: hunts.append((t-hs,pc)); 
            hs=None;pc=0;inb=True;prev=None;bs=t; 
            if is02: battles+=1
        if inb and x.startswith('FRLG catch: foe read'):
            if prev: act.append((prev[0],t-prev[1]))
            else: enc_to_first.append(t-bs)
            st=re.search(r'status (\w+);',x); st=st[1] if st else '?'
            if prev and prev[0]=='use move 1':
                hyp+=1; hypok+= st=='asleep'
        if inb and x.startswith('Action: '):
            prev=(x[8:],t)
            if 'luxury' in x and is02: balls+=1
        if inb and ('Wild foe' in x or 'Target caught' in x or 'Got away' in x):
            end.append((prev[0],x[:25],round(t-prev[1],1))); inb=False
            if is02: batt.append(t-bs)
    if hs: cens.append((round(L[-1][0]-hs),pc,n))
from collections import defaultdict
d=defaultdict(list)
for a,t in act:d[a].append(t)
print('total h',total/3600,'battles',battles,'balls',balls,'battle min',sum(batt)/60)
for a,v in d.items(): print(a,len(v),'mean %.1f med %.1f min %.1f max %.1f'%(S.mean(v),S.median(v),min(v),max(v)))
print('hyp',hyp,hypok);print('end',end)
print('enc->first',S.mean(enc_to_first));print('pre',S.mean(pre),pre[-8:]);print('load',S.mean(load))
h=[a for a,b in hunts];print('hunts',len(h),'mean',S.mean(h),'med',S.median(h),sorted(round(x) for x in h));print('passes',sum(b for a,b in hunts),allp,'cens',cens)
print('hazard mean with censoring',(sum(h)+sum(c[0] for c in cens))/len(h))
print('pass t',S.mean(passT),S.median(passT),len(passT))
