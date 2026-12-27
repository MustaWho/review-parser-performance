from pathlib import Path
import csv, json, statistics, re, datetime, collections, gzip, shutil, sys
root=Path(sys.argv[1] if len(sys.argv)>1 else 'measurements/run')
out=Path(sys.argv[2] if len(sys.argv)>2 else 'results')
out.mkdir(parents=True,exist_ok=True)
table=open(out/'jmeter.csv','w',newline='',encoding='utf-8')
w=csv.writer(table)
w.writerow('variant endpoint n errors rps mean_ms median_ms p95_ms p99_ms max_ms latency_ms'.split())
for v in ['before','after']:
    p=lambda suffix: root/(v+suffix)
    with open(p('.jtl')) as f:
        rows=list(csv.DictReader(f))
    start=min(int(x['timeStamp']) for x in rows)
    end=max(int(x['timeStamp'])+int(x['elapsed']) for x in rows)
    seconds=(end-start)/1000
    print(v,start,end,seconds)
    for endpoint in ['answer','parse']:
        group=[x for x in rows if x['label']==endpoint]
        times=sorted(int(x['elapsed']) for x in group)
        n=len(group)
        row=[v,endpoint,n,sum(x['success']!='true' for x in group),round(n/seconds,2),round(statistics.mean(times),3),*[times[(n*i-1)//100] for i in [50,95,99,100]],round(statistics.mean(int(x['Latency']) for x in group),3)]
        print(row)
        w.writerow(row)
    with gzip.open(out/(v+'.jtl.gz'),'wb') as f: f.write(p('.jtl').read_bytes())
    gc=[]
    for line in p('.gc').read_text().splitlines():
        m=re.match(r'\[(.*?)\] GC\((\d+)\) Pause (\w+).* ([\d.]+)ms',line)
        if m and start<=datetime.datetime.strptime(m[1],'%Y-%m-%dT%H:%M:%S.%f%z').timestamp()*1000<=end:
            gc.append((m[3],float(m[4]),line))
    (out/(v+'-gc.txt')).write_text('\n'.join(g[2] for g in gc))
    print(collections.Counter(g[0] for g in gc),sum(g[1] for g in gc),max((g[1] for g in gc),default=0))
    threads=json.loads(p('-threaddump.txt').read_text())['threads']
    print(collections.Counter(t['threadState'] for t in threads))
    (out/(v+'-workers.json')).write_text(json.dumps([t for t in threads if 'review-worker' in t['threadName']],indent=2))
    for suffix in ['-metrics-http.server.requests.txt','-info.txt','-health.txt','-metrics.txt']:
        shutil.copy(p(suffix),out)
    (out/(v+'-parser.txt')).write_text('\n'.join(l for l in p('-prometheus.txt').read_text(encoding='utf-8').splitlines() if l.startswith('parser_')))
    if p('-start.json').exists():
        def http(point):
            raw=p('-'+point+'.json')
            shutil.copy(raw,out)
            return {x['statistic']:x['value'] for x in json.loads(raw.read_text())['measurements']}
        a,b=http('start'),http('end')
        count=b['COUNT']-a['COUNT']
        assert count==sum(x['label']=='answer' for x in rows), 'Unexpected /answer calls'
        print('Actuator /answer',count,'mean ms',round(1000*(b['TOTAL_TIME']-a['TOTAL_TIME'])/count,4))
        for i in range(1,4):
            path=p(f'-live-{i}.json')
            shutil.copy(path,out)
            sample=json.loads(path.read_text(encoding="utf-8-sig"))
            print('dump',i,dict(collections.Counter(t['state'] for t in sample)),
                  {m:sum(any(m in frame for frame in t['stack']) for t in sample)
                   for m in ['ReviewRepository.findAll','ReviewRepository.page','ArrayBlockingQueue.take','ThreadPoolExecutor.getTask']})
    for stage in ['fetch','decode','save','page']:
        vals=[]
        for l in p('.log').read_text(errors='replace').splitlines():
            if l.startswith('20') and 'stage='+stage+' ' in l and start<=datetime.datetime.fromisoformat(l.split()[0]).timestamp()*1000<=end:
                vals.append(int(l.split('us=')[-1])/1000)
        if vals: print(stage,len(vals),round(statistics.mean(vals),3),max(vals))
table.close()
