"""Compare two sets of three verified boots. Usage: compare_builds.py OLD1 OLD2 OLD3 NEW1 NEW2 NEW3"""
import csv
import io
from pathlib import Path
import re
from statistics import median
import sys
from compare import compare
from plan import profiles


def one(pattern, text):
    matches = re.findall(pattern, text, re.M)
    if len(matches) != 1:
        raise ValueError(f'expected one match for {pattern}')
    return matches[0]


def load(roots):
    compare(roots, io.StringIO())  # same build, three distinct successful boots, ordered profiles
    data = {}
    regions = set()
    for root in roots:
        text = (root/'console.log').read_text(errors='replace')
        regions.add(one(r'^HOST_REGION ([a-f0-9]{64})$', text))
        for metric, pattern in [('wall_s', r'^Wallclock Time Elapsed: ([0-9.]+) s$'),
                                ('fmr', r'^FMR: ([0-9.]+)$')]:
            data.setdefault(('boot', metric), []).append(float(one(pattern, text)))
        with (root/'recheck/runs.csv').open() as f:
            rows = {r['profile']: r for r in csv.DictReader(f)}
        for p in profiles('timed'):
            for metric in ('iops','lat_us','guest_irqs','median_payload','median_residence','waits'):
                vals = [float(rows[f'b{b}_{p}'][metric]) for b in (1, 2, 3)]
                data.setdefault((p, metric), []).append(median(vals))
    if len(regions) != 1:
        raise ValueError('inconsistent disk regions')
    return data, regions


def report(roots):
    if len(roots) != 6 or len(set(r.name for r in roots)) != 6:
        raise ValueError('supply three original and three optimized boot directories')
    a, b = roots[0], roots[3]
    if (a/'hardware.sha256').read_bytes() != (b/'hardware.sha256').read_bytes():
        raise ValueError('hardware changed')
    def software(root):
        return {name: digest for digest, name in (line.split() for line in
                (root/'software.sha256').read_text().splitlines())}
    left, right = software(a), software(b)
    if {k for k in left.keys() | right.keys() if left.get(k) != right.get(k)} != {'bar'}:
        raise ValueError('expected only the host binary to differ')
    old, r1 = load(roots[:3])
    new, r2 = load(roots[3:])
    if r1 != r2:
        raise ValueError('disk contents changed')
    out = csv.writer(sys.stdout)
    out.writerow(['profile','metric','old1','old2','old3','new1','new2','new3','new_median_minus_old_median'])
    for k in old:
        out.writerow([*k,*old[k],*new[k],median(new[k])-median(old[k])])


if __name__ == '__main__':
    report([Path(p) for p in sys.argv[1:]])
