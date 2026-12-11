"""Check tracked Markdown relative links and embedded images (no network)."""
from pathlib import Path
import re
import subprocess
import sys
from urllib.parse import unquote

ROOT = Path(__file__).resolve().parents[1]


def main():
    files = subprocess.check_output(['git', 'ls-files', '--cached', '--others', '--exclude-standard'],
                                    cwd=ROOT, text=True).splitlines()
    errors = []
    for name in sorted(set(files)):
        if not name.endswith('.md'):
            continue
        source = ROOT / name
        if not source.is_file():
            continue
        text = source.read_text(encoding='utf-8')
        targets = re.findall(r'!?\[[^\]]*\]\(([^)]+)\)', text)
        targets += re.findall(r'<img\b[^>]*\bsrc=["\']([^"\']+)["\']', text)
        for link in targets:
            target = link.strip('<>').split('#', 1)[0]
            if not target or re.match(r'[a-zA-Z][a-zA-Z0-9+.-]*:', target):
                continue
            if not (source.parent / unquote(target)).is_file():
                errors.append(f'{name}: missing local target {target}')
    if errors:
        print('\n'.join(errors))
        return 1
    print('Markdown file links and images resolve.')
    return 0


if __name__ == '__main__':
    sys.exit(main())
