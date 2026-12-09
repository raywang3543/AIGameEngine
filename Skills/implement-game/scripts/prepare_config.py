#!/usr/bin/env python3
"""Validate hand-authored JSON and register its asset directories; no code generation."""
import argparse
import os
import sys
import tempfile
from pathlib import Path

from json_config import END, ROOT, START, config_directory, read_sources


def prepare(project):
    source = config_directory(project)
    records = read_sources(source)
    pubspec = source.parents[1] / 'pubspec.yaml'
    if pubspec.is_symlink():
        raise ValueError(f'Package manifest must not be a symlink: {pubspec}')
    text = pubspec.read_text(encoding='utf-8')
    if text.count(START) != 1 or text.count(END) != 1 or text.index(START) > text.index(END):
        raise ValueError(f'{pubspec}: missing or invalid CONFIG ASSETS markers')
    directories = sorted({'assets/configs/'} | {
        'assets/configs/' + path.relative_to(source).parent.as_posix() + '/'
        for _, path, _ in records if path.parent != source
    })
    before, rest = text.split(START)
    _, after = rest.split(END)
    updated = before + START + '\n' + ''.join(f'    - {name}\n' for name in directories) + END + after
    if updated != text:
        # Validate all sources before changing anything; replace the pubspec atomically.
        temporary = None
        try:
            with tempfile.NamedTemporaryFile(mode='w', encoding='utf-8', dir=pubspec.parent,
                                             prefix='.config-assets-', delete=False) as handle:
                temporary = Path(handle.name)
                handle.write(updated)
            temporary.chmod(pubspec.stat().st_mode)
            os.replace(temporary, pubspec)
        finally:
            if temporary is not None:
                temporary.unlink(missing_ok=True)
    print(f'Validated {len(records)} JSON configuration files: {source}')


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--project', type=Path, default=ROOT / 'project')
    args = parser.parse_args()
    try:
        prepare(args.project)
    except (OSError, ValueError) as error:
        print(f'Configuration preparation failed: {error}', file=sys.stderr)
        return 1
    return 0


if __name__ == '__main__':
    sys.exit(main())
