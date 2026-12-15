#!/usr/bin/env python3
"""aj-diff.py - compare two aj-compare.sh result folders, ignoring values that change on their own.

Usage: python3 aj-diff.py aj-test/1.3.2 aj-test/1.4.0-rc1

Reports per file:
  same     identical after ignoring volatile fields
  TYPE     a value changed type (e.g. number -> text): most likely a library change, check these first
  KEYS     fields added or missing
  values   only values differ (listed, at most 15 per file)
"""
import json, os, re, sys

# fields whose values change between two runs on their own
VOLATILE = re.compile(r'(duration|uptime|octets|pkts|lastchange|counter|age$|timestamp)', re.I)
# list entries that come and go (MAC tables, ARP caches): compared as sets
SETLIKE = ('macs', 'arp')


def walk(a, b, path, out, setlike):
    if isinstance(a, dict) and isinstance(b, dict):
        for k in sorted(set(a) | set(b), key=str):
            p = f'{path}/{k}'
            if VOLATILE.search(str(k)):
                continue
            if k not in a:
                out.append(('KEYS', p, 'only in new'))
            elif k not in b:
                out.append(('KEYS', p, 'only in old'))
            else:
                walk(a[k], b[k], p, out, setlike)
    elif isinstance(a, list) and isinstance(b, list):
        if setlike:
            sa = {json.dumps(strip(x), sort_keys=True) for x in a}
            sb = {json.dumps(strip(x), sort_keys=True) for x in b}
            if sa != sb:
                out.append(('values', path, f'{len(a)} vs {len(b)} entries, {len(sa & sb)} identical, '
                                            f'{len(sa - sb)} only in old, {len(sb - sa)} only in new'))
            # still check types on a common shape
            if a and b and isinstance(a[0], dict) and isinstance(b[0], dict):
                types(a[0], b[0], path + '[0]', out)
        else:
            if len(a) != len(b):
                out.append(('values', path, f'list length {len(a)} vs {len(b)}'))
            for i, (x, y) in enumerate(zip(a, b)):
                walk(x, y, f'{path}[{i}]', out, setlike)
    elif type(a) is not type(b) and not (isinstance(a, (int, float)) and isinstance(b, (int, float))):
        out.append(('TYPE', path, f'{type(a).__name__} {short(a)} -> {type(b).__name__} {short(b)}'))
    elif a != b:
        out.append(('values', path, f'{short(a)} -> {short(b)}'))


def types(a, b, path, out):
    for k in set(a) & set(b):
        if VOLATILE.search(str(k)):
            continue
        x, y = a[k], b[k]
        if type(x) is not type(y) and not (isinstance(x, (int, float)) and isinstance(y, (int, float))) \
                and x is not None and y is not None:
            out.append(('TYPE', f'{path}/{k}', f'{type(x).__name__} {short(x)} -> {type(y).__name__} {short(y)}'))


def strip(x):
    if isinstance(x, dict):
        return {k: strip(v) for k, v in x.items() if not VOLATILE.search(str(k))}
    if isinstance(x, list):
        return [strip(v) for v in x]
    return x


def short(v):
    s = json.dumps(v)
    return s if len(s) <= 60 else s[:57] + '...'


old, new = sys.argv[1], sys.argv[2]
totals = {}
for name in sorted(os.listdir(old)):
    if not name.endswith('.json'):
        continue
    try:
        a = json.load(open(os.path.join(old, name)))
        b = json.load(open(os.path.join(new, name)))
    except (ValueError, OSError) as e:
        print(f'{name}: not comparable as JSON ({e})')
        continue
    out = []
    walk(a, b, '', out, any(s in name for s in SETLIKE))
    kinds = sorted({k for k, _, _ in out}, key=['TYPE', 'KEYS', 'values'].index)
    print(f'{name}: {", ".join(kinds) if kinds else "same"}')
    shown = 0
    for kind in ('TYPE', 'KEYS', 'values'):
        for k, p, msg in out:
            if k == kind and (kind != 'values' or shown < 15):
                print(f'    {k:6} {p or "/"}: {msg}')
                shown += kind == 'values'
    if sum(k == 'values' for k, _, _ in out) > 15:
        print(f'    ... {sum(k == "values" for k, _, _ in out) - 15} more value differences')
    for k in kinds:
        totals[k] = totals.get(k, 0) + 1
print('\nfiles with:', totals or 'no differences')
