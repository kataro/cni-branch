import csv,glob,math,collections
T={1:12.706,2:4.303,3:3.182,4:2.776,5:2.571,6:2.447,7:2.365,8:2.306,9:2.262,10:2.228}
def st(v):
    n=len(v); m=sum(v)/n
    if n<2: return m,0
    s=math.sqrt(sum((x-m)**2 for x in v)/(n-1)); return m,T.get(n-1,2.0)*s/math.sqrt(n)
def f(x):
    try: return float(x)
    except: return None
g=collections.defaultdict(list)
for fn in glob.glob('results/*/throughput.csv'):
    for r in csv.DictReader(open(fn)):
        for k in ('mbps','retr','lost_pct','jitter_ms'):
            v=f(r[k])
            if v is not None: g[(r['cfg'],r['scenario'],r['proto']+r['streams'],k)].append(v)
for fn in glob.glob('results/*/latency.csv'):
    for r in csv.DictReader(open(fn)):
        for k in ('avg','p50','p99','max','mdev'):
            v=f(r[k])
            if v is not None: g[(r['cfg'],r['scenario'],r['tool'],k)].append(v)
def show(title,keys):
    print('\n'+title)
    for k in sorted(g):
        if (k[2],k[3]) in keys:
            m,c=st(g[k]); print(f'{k[0]:22} {k[1]:3} {k[2]:7} {k[3]:9} n={len(g[k])}  {m:10.3f} ± {c:.3f}')
show('=== ПРОПУСКНАЯ СПОСОБНОСТЬ, Мбит/с (TCP 1 и 4 потока) ===',{('tcp1','mbps'),('tcp4','mbps')})
show('=== UDP: принято Мбит/с, потери %, джиттер мс ===',{('udp1','mbps'),('udp1','lost_pct'),('udp1','jitter_ms')})
show('=== ЗАДЕРЖКА, мс (ping avg, qperf avg, http avg/p99) ===',{('ping','avg'),('qperf','avg'),('http','avg'),('http','p99')})
print('\n=== ТЕСТЫ ПОЛИТИК ===')
for fn in glob.glob('results/*/policy.csv'): print(open(fn).read())
for fn in glob.glob('results/*/apply_time.txt'): print(fn, open(fn).read())
