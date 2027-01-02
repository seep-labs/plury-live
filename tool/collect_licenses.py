#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
"""Writes assets/engine_licenses.txt: the licences of everything compiled into the native engine, for the app's licence
page. Run it after tool/fetch_engine.sh when a component changes."""
import re
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
THIRD_PARTY = ROOT / 'third_party'
BERGAMOT = THIRD_PARTY / 'translations'
MARIAN = BERGAMOT / 'inference/marian-fork'
LIBS = MARIAN / 'src/3rd_party'
SPM = LIBS / 'sentencepiece'

# Name -> licence file. Those with a header instead carry their licence in the first comment of a source file.
FILES = {
    'TinyTranslate': THIRD_PARTY / 'tinytranslate/LICENSE',
    'Bergamot Translator (Mozilla)': BERGAMOT / 'LICENSE',
    'Marian': MARIAN / 'LICENSE.md',
    'PCRE2': THIRD_PARTY / 'pcre2/LICENCE.md',
    'ssplit-cpp': BERGAMOT / 'inference/3rd_party/ssplit-cpp/LICENSE.md',
    'SentencePiece': SPM / 'LICENSE',
    'Abseil': SPM / 'third_party/absl/LICENSE',
    'Darts-clone': SPM / 'third_party/darts_clone/LICENSE',
    'esaxx': SPM / 'third_party/esaxx/LICENSE',
    'Protocol Buffers': SPM / 'third_party/protobuf-lite/LICENSE',
    'ruy': LIBS / 'ruy/LICENSE',
    'cpuinfo': LIBS / 'ruy/third_party/cpuinfo/LICENSE',
    'simd_utils': LIBS / 'simd_utils/LICENSE',
    'CLI11': LIBS / 'CLI/LICENSE',
    'cnpy': LIBS / 'cnpy/LICENSE',
    'Faiss': LIBS / 'faiss/LICENSE',
    'mio': LIBS / 'mio/LICENSE',
    'Pathie': LIBS / 'pathie-cpp/LICENSE',
    'phf': LIBS / 'phf/LICENSE',
    'spdlog': LIBS / 'spdlog/LICENSE',
    'yaml-cpp': LIBS / 'yaml-cpp/LICENSE',
    'zstr': LIBS / 'zstr/LICENSE',
}
HEADERS = {
    'umHalf': LIBS / 'half_float/umHalf.h',
    'zlib': LIBS / 'zlib/zlib.h',
    'ThreadPool': LIBS / 'threadpool.h',
}


def first_comment(path: Path) -> str:
    comment = re.search(r'/\*(.*?)\*/', path.read_text('utf-8', 'replace'), re.S).group(1)
    return '\n'.join(re.sub(r'^\s*\*? ?', '', line) for line in comment.strip().splitlines())


sections = {name: path.read_text('utf-8', 'replace') for name, path in FILES.items()}
sections |= {name: first_comment(path) for name, path in HEADERS.items()}
out = ''.join(f'\n==== {name}\n{sections[name].strip()}\n' for name in sorted(sections, key=str.lower))
(ROOT / 'assets/engine_licenses.txt').write_text(out.lstrip(), 'utf-8')
print(f'{len(sections)} licences, {len(out) // 1000} kB')
