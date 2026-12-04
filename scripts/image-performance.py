#!/usr/bin/env python3
"""Opt-in release benchmark. Baselines are only overwritten with --record."""
import argparse
import json
import math
import os
from pathlib import Path
import statistics
import subprocess
import tempfile

ROOT = Path(__file__).resolve().parents[1]
BASELINE = ROOT / 'Benchmarks/image-preview-baseline.json'


def validate(report):
    samples = report.get('samplesMilliseconds', {})
    expected = {f'{name}.{stage}{suffix}' for name in report.get('fixtures', {})
                for stage in ('load', 'ocr', 'liveText') for suffix in ('', '.first')}
    errors = []
    if not expected or set(samples) != expected:
        errors.append('Missing or unexpected measurements')
    for key, values in samples.items():
        count = 1 if key.endswith('.first') else 5
        if len(values) != count or any(not isinstance(x, (int, float)) or
                                      not math.isfinite(x) or x <= 0 for x in values):
            errors.append(f'{key}: invalid samples')
    return errors


def compare(reference, current):
    errors = validate(reference) + validate(current)
    if errors:
        return errors
    for key in ('schema', 'environment', 'fixtures'):
        if reference.get(key) != current.get(key):
            errors.append(f'{key} changed; establish a reviewed baseline for this environment')
    old = reference['samplesMilliseconds']
    new = current['samplesMilliseconds']
    if old.keys() != new.keys():
        errors.append('Missing or unexpected measurements')
    for key in old.keys() & new.keys():
        if key.endswith('.first'):
            continue  # diagnostic only: framework startup is too variable for a gate
        a, b = old[key], new[key]
        if len(a) < 5 or len(b) < 5 or any(x <= 0 for x in a + b):
            errors.append(f'{key}: invalid samples')
            continue
        # A relative threshold plus a floor avoids failing on millisecond noise.
        limit = statistics.median(a) * 1.30 + 5
        if statistics.median(b) > limit:
            errors.append(f'{key}: median {statistics.median(b):.1f} ms exceeds {limit:.1f} ms')
    return errors


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--record', action='store_true')
    args = parser.parse_args()
    with tempfile.TemporaryDirectory(prefix='concopy-performance-') as directory:
        report = Path(directory) / 'report.json'
        env = dict(os.environ, CONCOPY_IMAGE_PERFORMANCE_OUTPUT=str(report))
        subprocess.run(['swift', 'test', '-c', 'release', '--filter', 'ImagePreviewPerformanceTests'],
                       cwd=ROOT, env=env, check=True)
        current = json.loads(report.read_text())
    errors = validate(current)
    if errors:
        raise SystemExit('\n'.join(errors))
    for key, values in sorted(current['samplesMilliseconds'].items()):
        print(f'{key}: median={statistics.median(values):.2f} ms max={max(values):.2f} ms n={len(values)}')
    if args.record:
        BASELINE.write_text(json.dumps(current, indent=2, sort_keys=True) + '\n')
        print(f'Baseline recorded: {BASELINE}')
    else:
        errors = compare(json.loads(BASELINE.read_text()), current)
        if errors:
            raise SystemExit('\n'.join(errors))
        print('Performance baseline passed')


if __name__ == '__main__':
    main()
