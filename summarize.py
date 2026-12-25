#!/usr/bin/env python3
"""Сводка результатов: среднее, СКО, 95% доверительный интервал; таблицы CSV и диаграммы PNG."""
import csv, glob, math, collections, os
import matplotlib; matplotlib.use('Agg'); import matplotlib.pyplot as plt
T975={1:12.706,2:4.303,3:3.182,4:2.776,5:2.571,6:2.447,7:2.365,8:2.306,9:2.262,10:2.228,11:2.201,12:2.179,13:2.160,14:2.145,15:2.131,16:2.120,17:2.110,18:2.101,19:2.093,20:2.086,21:2.080,22:2.074,23:2.069,24:2.064,25:2.060,26:2.056,27:2.052,28:2.048,29:2.045,30:2.042}
def stats(v):
    n=len(v); m=sum(v)/n
    if n<2: return m,0.0,0.0
    s=math.sqrt(sum((x-m)**2 for x in v)/(n-1)); t=T975.get(n-1,1.96)
    return m,s,t*s/math.sqrt(n)
def fnum(x):
    try: return float(x)
    except: return None
def load(name):
    rows=[]
    for f in sorted(glob.glob(f'results/*/{name}.csv')):
        with open(f,encoding='utf-8') as fh: rows+=list(csv.DictReader(fh))
    return rows
os.makedirs('summary',exist_ok=True)
thr=load('throughput'); g=collections.defaultdict(list)
for r in thr:
    v=fnum(r['mbps']);
    if v is not None: g[(r['cfg'],r['scenario'],r['proto'],r['streams'],'mbps')].append(v)
    for k in ('retr','lost_pct','jitter_ms'):
        v=fnum(r[k]);
        if v is not None: g[(r['cfg'],r['scenario'],r['proto'],r['streams'],k)].append(v)
lat=load('latency')
for r in lat:
    for k in ('avg','p50','p99','max','mdev'):
        v=fnum(r[k])
        if v is not None: g[(r['cfg'],r['scenario'],r['tool'],'-',k)].append(v)
with open('summary/summary.csv','w',newline='',encoding='utf-8') as fh:
    w=csv.writer(fh); w.writerow(['cfg','scenario','proto/tool','streams','metric','n','mean','std','ci95'])
    for k,v in sorted(g.items()):
        m,s,c=stats(v); w.writerow(list(k)+[len(v),f'{m:.3f}',f'{s:.3f}',f'{c:.3f}'])
cfgs=sorted({k[0] for k in g}); 
for proto,P,title in (('tcp','1','TCP, 1 поток'),('tcp','4','TCP, 4 потока')):
    fig,ax=plt.subplots(figsize=(7.5,3.8)); scs=['S1','S2','S3']; width=0.8/max(len(cfgs),1)
    for i,c in enumerate(cfgs):
        ys=[];es=[]
        for s in scs:
            v=g.get((c,s,proto,P,'mbps'),[]);
            m,_,ci=stats(v) if v else (0,0,0); ys.append(m); es.append(ci)
        ax.bar([j+i*width for j in range(3)],ys,width,yerr=es,capsize=2,label=c)
    ax.set_xticks([j+0.4-width/2 for j in range(3)]); ax.set_xticklabels(scs); ax.set_ylabel('Мбит/с'); ax.set_title(title); ax.legend(fontsize=7)
    fig.tight_layout(); fig.savefig(f'summary/tcp_{P}.png',dpi=200); plt.close()
base=g.get(('K0-host','S0','tcp','1','mbps'))
print('Готово: summary/summary.csv, summary/tcp_*.png'+(f'; базовый уровень {stats(base)[0]:.0f} Мбит/с' if base else ''))
