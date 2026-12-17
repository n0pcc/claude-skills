"""Set-diff two pytest junit XMLs by (classname, name) -> outcome.

An identity can carry several outcomes (pytest writes a teardown error beside
a call failure, or two errors for a setup error plus a failing finalizer);
every occurrence is counted, so a new failure or error next to a recorded one
still shows as OUTCOME-CHANGED. Label: outcomes joined with '+', a repeated
one as 'error*2'.

Identity-level gate validation: summary totals can balance out while cases
appear, vanish, or flip. Usage: junit_setdiff.py <baseline.xml> <new.xml>
"""
import sys
import xml.etree.ElementTree as ET
from collections import Counter


def load(path):
    outcomes = {}
    for tc in ET.parse(path).getroot().iter('testcase'):
        key = (tc.get('classname'), tc.get('name'))
        found = outcomes.setdefault(key, Counter())
        for child in tc:
            if child.tag == 'failure':
                found['failed'] += 1
            elif child.tag == 'error':
                found['error'] += 1
            elif child.tag == 'skipped':
                msg = (child.get('message') or '')
                found['xfailed'
                      if child.get('type') == 'pytest.xfail'
                      or 'expected test failure' in msg
                      else 'skipped'] += 1
    return {k: label(v) for k, v in outcomes.items()}


def label(counts):
    parts = [o if n == 1 else f'{o}*{n}' for o, n in sorted(counts.items())]
    return '+'.join(parts) or 'passed'


def main():
    base = load(sys.argv[1])
    new = load(sys.argv[2])

    removed = sorted(k for k in base if k not in new)
    added = sorted(k for k in new if k not in base)
    changed = sorted((k, base[k], new[k])
                     for k in base if k in new and base[k] != new[k])

    print(f'base: {len(base)} cases {dict(Counter(base.values()))}')
    print(f'new:  {len(new)} cases {dict(Counter(new.values()))}')
    print(f'\nREMOVED ({len(removed)}):')
    for k in removed[:100]:
        print(f'  {k[0]}::{k[1]}')
    print(f'\nADDED ({len(added)}):')
    for k in added[:100]:
        print(f'  {k[0]}::{k[1]}')
    print(f'\nOUTCOME-CHANGED ({len(changed)}):')
    for k, b, n in changed[:100]:
        print(f'  {b} -> {n}: {k[0]}::{k[1]}')


if __name__ == '__main__':
    main()
