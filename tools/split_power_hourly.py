"""Split legacy POWER.CSV into firmware-compatible UTC hourly files.

Streams rows without changing field text. Output must be a new directory.
Run: python tools/split_power_hourly.py SOURCE OUTPUT_DIRECTORY
"""
import argparse
import hashlib
import json
from collections import Counter
from datetime import datetime, timezone
from pathlib import Path


def partition(source, destination):
    source, destination = Path(source), Path(destination)
    destination.mkdir(parents=True, exist_ok=False)
    counts = Counter()
    digests = {}
    with source.open('rb') as stream:
        header = stream.readline().rstrip(b'\r\n') + b'\n'
        if not header.startswith(b'unix_ms,'):
            raise ValueError('Expected unix_ms CSV header')
        for line in stream:
            line = line.rstrip(b'\r\n')
            if not line:
                continue
            try:
                timestamp = int(line.split(b',', 1)[0])
            except ValueError:
                timestamp = 0
            name = (f'H{timestamp // 3600000:07d}.CSV'
                    if 1577836800000 <= timestamp <= 4102444800000
                    else 'UNDATED.CSV')
            record = line + b'\n'
            with (destination / name).open('ab') as out:
                if not counts[name]:
                    out.write(header)
                out.write(record)
            counts[name] += 1
            digests.setdefault(name, hashlib.sha256()).update(record)
    entries = []
    for name, count in sorted(counts.items()):
        # Independently reread outputs: verify counts, hash and hour membership.
        digest = hashlib.sha256()
        actual = 0
        with (destination / name).open('rb') as stream:
            assert stream.readline() == header
            for line in stream:
                digest.update(line)
                actual += 1
                if name != 'UNDATED.CSV':
                    assert int(line.split(b',', 1)[0]) // 3600000 == int(name[1:8])
        assert actual == count and digest.digest() == digests[name].digest()
        hour = int(name[1:8]) if name != 'UNDATED.CSV' else None
        entries.append(dict(file=name, records=count,
                            utc_start=datetime.fromtimestamp(hour * 3600, timezone.utc).isoformat() if hour else None,
                            bytes=(destination / name).stat().st_size))
    report = dict(source=str(source.resolve()), total_records=sum(counts.values()),
                  undated_records=counts['UNDATED.CSV'], files=entries,
                  verification='All row counts, row hashes and UTC hour memberships verified')
    (destination / 'manifest.json').write_text(json.dumps(report, indent=2))
    return report


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('source')
    parser.add_argument('destination')
    args = parser.parse_args()
    print(json.dumps(partition(args.source, args.destination), indent=2))
