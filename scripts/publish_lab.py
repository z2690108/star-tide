"""复用两批 CI 汇总和本地独立复核，不导出正式站首页。"""
import csv
import json
import shutil
import sys
import zipfile
from pathlib import Path

def read(path):
    with path.open() as f:
        return list(csv.DictReader(f))

def series(curves, row):
    graph = {k: [] for k in ['bottom', 'alive', 'clear', 'risk']}
    for end in range(20, 501, 20):
        group = curves[end-20:end]
        graph['alive'].append([end, round(100*float(group[-1]['alive']), 3) if len(group)==20 else 0])
        n = sum(int(r['rounds']) for r in group)
        if n:
            for k in ('bottom', 'clear', 'risk'):
                graph[k].append([end, round(sum(int(r['rounds'])*float(r[k]) for r in group)/n, 3)])
    graph['stats'] = [row['valid']+'/'+row['jobs']]
    for k in ('bottom50','risk50','ticks95'):
        graph['stats'].append(('%.2f'%float(row[k])+('%' if k!='ticks95' else '')) if row[k] else '—')
    return graph

def build(data, dest):
    dest.mkdir(exist_ok=True, parents=True)
    train = data/'trainstats'
    curves = read(train/'curves.csv')
    result = {'high':{},'casual':{}}
    for row in read(train/'distribution.csv'):
        if row['window']!='301-500':continue
        p,d = row['policy'],row['delta']
        result[p][d] = series([v for v in curves if v['policy']==p and v['delta']==d],row)
    assert all(len(v)==5 for v in result.values())
    (dest/'curves.json').write_text(json.dumps(result))
    shutil.copy('lab/compare.html',dest)
    with zipfile.ZipFile(dest/'report.zip','w',zipfile.ZIP_DEFLATED) as z:
        for group in ('trainstats','holdstats','local'):
            folder = data/group
            assert (folder/('high-1006-linear.path' if group=='local' else 'rounds.csv')).is_file()
            for path in sorted(folder.iterdir()):
                if path.suffix in ('.csv','.md','.hits','.path','.dat'):
                    z.write(path,path.relative_to(data))
        for name in ('200.dat','400.dat'):
            z.write(Path('tests/fixtures')/name,'saves/'+name)
        for file in sorted(Path('lab/evidence').iterdir()):
            z.write(file,'evidence/'+file.name)
        z.write('lab/REPORT.md','README.md')

if __name__=='__main__':
    build(*map(Path,sys.argv[1:]))
