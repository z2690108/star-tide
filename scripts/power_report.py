"""每局等权，比例分母包括失败轮。救场没有暴露时留空。"""
import csv, math, statistics as st, sys
from pathlib import Path
from collections import defaultdict

def q(data,p):
    a=sorted(x for x in data if x is not None)
    if not a:return None
    i=(len(a)-1)*p
    return a[int(i)]+(a[math.ceil(i)]-a[int(i)])*(i-int(i))

def fmt(v):
    return '—' if v is None else f'{v:.2f}'

def dump(path,rows):
    with path.open('w',newline='') as f:
        w=csv.DictWriter(f,fieldnames=list(rows[0]))
        w.writeheader()
        w.writerows(rows)

def metrics(r):
    n=len(r)
    def count(key):return sum(t[key] for t in r)
    def pct(a,b):return 100*a/b if b else None
    m=dict(rounds=n,bottom=pct(count('bottom3'),n),clear=pct(count('clear'),n),
           empty=pct(count('empty'),n),risk=pct(count('risk'),n),rescue=pct(count('rescue'),count('risk')),
           exposed=count('risk'),saves=count('rescue'),low=pct(count('low'),count('plain')))
    for key in ['ticks','tail','solo']:
        times=[t[key]/60 for t in r if key!='tail' or t['last_hit']]
        for p in [50,95,99]:m[key+str(p)]=q(times,p/100)
    return m

def main(root,out):
    out.mkdir(exist_ok=True,parents=True)
    games={}
    dist=[]
    total=[]
    windows=[(301,400),(401,500),(301,500)]
    caps={}
    for path in sorted(root.glob('*.csv')):
        if 'linear' in path.name:continue
        with path.open() as f:
            rows=[{k:v if k in ['policy','delta'] else float(v) for k,v in r.items()} for r in csv.DictReader(f)]
        a=rows[0]
        key=(a['policy'],int(a['seed']),a['delta'])
        assert key not in games
        assert all((r['policy'],r['seed'],r['delta'])==key and r['turn']==i and (not r['lost'] or i==len(rows)) for i,r in enumerate(rows,1))
        cap=500 if key[1]<2000 else 800 if key[1]%2 else 1000
        assert rows[-1]['lost'] or len(rows)==cap
        caps[key[1]]=cap
        games[key]=rows
        total.extend(rows)
        for start,end in windows+[(1,cap)]+[(a,b) for a,b in [(501,800),(801,1000)] if cap>=b]:
            dist.append(dict(policy=key[0],seed=key[1],delta=key[2],window=f'{start}-{end}',alive=int(len(rows)>=end and not rows[end-1]['lost']),**metrics(rows[start-1:end])))
    dump(out/'rounds.csv',total)
    dump(out/'games.csv',dist)
    seeds=sorted({k[1] for k in games})
    candidates=sorted({k[2] for k in games})
    assert len(games)==2*len(seeds)*len(candidates)
    lines=['# ST-019 · 配对分布','',f'每策略 {len(seeds)} 个种子。各局等权，% 按实际到达的回合计。失败轮计入，救场无临危留空。耗时为 1× 模拟秒。800 回合封顶的种子不计入 801–1000 的分母。','',
           '|窗口|策略|δ|有效局/轮|存活局|底三行 P25/50/75|清屏中位|临危中位|救场次数/临危|耗时 P50/95/99|',
           '|---|---|---|---|---|---|---|---|---|---|']
    curves=[]
    summaries=[]
    pairs=[]
    factors=[]
    for d in candidates:
        for seed in seeds:
            h,c=[games[p,seed,d] for p in ['high','casual']]
            pairs.append(dict(seed=seed,delta=d,high_turns=len(h),casual_turns=len(c),survival_gap=(len(h)-h[-1]['lost'])-(len(c)-c[-1]['lost']),score_gap=h[min(len(h),len(c))-1]['score']-c[min(len(h),len(c))-1]['score']))
        for policy in ['high','casual']:
            sample=[games[policy,s,d] for s in seeds]
            for t in range(1,max(map(len,sample))+1):
                exposed=[g[t-1] for g in sample if len(g)>=t]
                assigned=sum(caps[s]>=t for s in seeds)
                curves.append(dict(delta=d,policy=policy,turn=t,assigned=assigned,alive=sum(1-r['lost'] for r in exposed)/assigned,**metrics(exposed)))
            for start,end in windows+[(a,b) for a,b in [(501,800),(801,1000)] if max(caps.values())>=b]:
                window=f'{start}-{end}'
                group=[r for r in dist if r['delta']==d and r['policy']==policy and r['window']==window]
                eligible=[g for g in group if g['rounds']]
                values=lambda k:[g[k] for g in eligible]
                ns=sum(values('rounds'))
                alive=sum(r['alive'] for r in group)
                summary=dict(window=window,policy=policy,delta=d,jobs=len(group),valid=len(eligible),turns=ns,survival=alive/len(group))
                for k in ['bottom','clear','empty','risk','rescue','low']:
                    for p in [25,50,75]:summary[k+str(p)]=q(values(k),p/100)
                pool=[r for s,g in zip(seeds,sample) if caps[s]>=end for r in g[start-1:end]]
                pooled=metrics(pool)
                summary.update({k:v for k,v in pooled.items() if k.startswith(('ticks','tail','solo'))})
                summaries.append(summary)
                bottom='/'.join(fmt(summary['bottom'+str(i)]) for i in (25,50,75))
                times='/'.join(fmt(pooled['ticks'+str(i)]) for i in (50,95,99))
                lines.append(f"|{window}|{policy}|{d}|{len(eligible)}/{ns}|{alive}/{len(group)}|{bottom}|{fmt(summary['clear50'])}|{fmt(summary['risk50'])}|{int(sum(values('saves')))}/{int(sum(values('exposed')))}|{times}|")
                if start==301 and end==500:
                    for k in ['attack','extra','crit','crits','split','freeze','traps']:
                        if not pool:continue
                        cut=q([r[k] for r in pool],.5) if k in ['attack','extra','crit'] else 0
                        for above in [0,1]:
                            sub=[r for r in pool if (r[k]>cut)==above]
                            factors.append(dict(policy=policy,delta=d,factor=k,threshold=cut,above=above,n=len(sub),clear=metrics(sub)['clear']))
    dump(out/'distribution.csv',summaries)
    dump(out/'curves.csv',curves)
    dump(out/'pairs.csv',pairs)
    if factors:dump(out/'factors.csv',factors)
    (out/'summary.md').write_text('\n'.join(lines)+'\n')
if __name__=='__main__':main(*map(Path,sys.argv[1:]))
