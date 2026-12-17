#!/usr/bin/env python3
"""Fail when NeedService's widened internals are used outside its own files.

SHOPPING-435 split NeedService across Shopping/Persistence/NeedService*.swift, so its
writer, readers, persistence and the helpers that skip command validation became
internal. Swift cannot keep them file-private across files; this check stands in.

It reads source text, not types, so it is a heuristic: a receiver counts as a
NeedService when the same file declares it with that type (`x: NeedService`,
`x = NeedService(`). An `extension NeedService` in app code outside the allowed
files fails outright; a test extension fails when it calls the writer or readers.
"""
from pathlib import Path
import re
import sys

ROOT = Path(__file__).resolve().parents[2]
SOURCE_DIRECTORIES = ('Shopping', 'ShoppingWatch', 'ShoppingTests', 'ShoppingSiriTests', 'ShoppingWatchTests')
APP_DIRECTORIES = ('Shopping', 'ShoppingWatch')
ALLOWED = re.compile(r'^Shopping/Persistence/NeedService[^/]*\.swift$')
INTERNALS = ('write', 'readOnWriter', 'readCommitted', 'persistence', 'encoder', 'decoder', 'commandAuthority',
             'insert', 'insertCatalogItem', 'route', 'setArchived', 'remove', 'transition', 'recordEdit',
             'advanceRevision', 'editNeed', 'makeNeed', 'setCartedState', 'renewLegacyCartFlag')
ACCESSORS = ('write', 'readOnWriter', 'readCommitted')
DECLARED = re.compile(r'\b(\w+)\s*(?::\s*NeedService\b|=\s*NeedService\s*\()')
EXTENSION = re.compile(r'^\s*extension\s+NeedService\b', re.MULTILINE)
BARE_ACCESSOR = re.compile(r'(?<![.\w])(?:self\.)?(%s)\s*[({]' % '|'.join(ACCESSORS))


def violations(path, text):
    """Returns `line: reason` strings for one file, given its repository-relative path."""
    if ALLOWED.match(path):
        return []
    found = []
    names = set(DECLARED.findall(text))
    if names:
        use = re.compile(r'\b(%s)\s*[?!]?\s*\.\s*(%s)\b' % ('|'.join(map(re.escape, sorted(names))),
                                                           '|'.join(INTERNALS)))
        for number, line in enumerate(text.splitlines(), 1):
            for match in use.finditer(line):
                found.append(f'{path}:{number}: {match.group(1)}.{match.group(2)} is internal to NeedService')
    if EXTENSION.search(text):
        if path.split('/', 1)[0] in APP_DIRECTORIES:
            found.append(f'{path}: extension NeedService belongs in Shopping/Persistence/NeedService*.swift')
        else:
            for number, line in enumerate(text.splitlines(), 1):
                for match in BARE_ACCESSOR.finditer(line):
                    found.append(f'{path}:{number}: {match.group(1)} is internal to NeedService')
    return found


def main(root=ROOT):
    found = []
    for directory in SOURCE_DIRECTORIES:
        for file in sorted((root / directory).rglob('*.swift')):
            found += violations(file.relative_to(root).as_posix(), file.read_text(encoding='utf-8'))
    for line in found:
        print(line, file=sys.stderr)
    if found:
        print('Use NeedService commands and projections; see Shopping/Persistence/NeedService.swift.', file=sys.stderr)
        return 1
    print('NeedService internals are used only in its own files.')
    return 0


if __name__ == '__main__':
    sys.exit(main())
