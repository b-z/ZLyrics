#!/usr/bin/env python3
"""Builds Resources/jyutping.tsv from rime-cantonese (CC BY 4.0, https://github.com/rime/rime-cantonese).

Usage: scripts/make-jyutping.py <dir with jyut6ping3.chars.dict.yaml and jyut6ping3.words.dict.yaml>

Output: one "text<TAB>jyutping" per line.
- Every character with its most common reading.
- Words (2+ characters) only where the reading differs from reading each character on its own,
  so the app can segment by longest match and still get polyphones right (銀行 ngan4 hong4).
"""
import os, re, sys

src = sys.argv[1]

def entries(name):
    started = False
    for line in open(os.path.join(src, name), encoding='utf-8'):
        line = line.rstrip('\n')
        if not started:
            started = line == '...'
            continue
        if not line or line.startswith('#'):
            continue
        parts = line.split('\t')
        if len(parts) < 2:
            continue
        text, reading = parts[0], parts[1]
        weight = parts[2] if len(parts) > 2 else ''
        w = float(weight.rstrip('%')) if weight.endswith('%') else (float(weight) if re.match(r'^\d+(\.\d+)?$', weight) else 100.0)
        yield text, reading.strip(), w

def is_han(c):
    o = ord(c)
    return 0x3400 <= o <= 0x9FFF or 0xF900 <= o <= 0xFAFF or 0x20000 <= o <= 0x3134F

chars = {}
for text, reading, w in entries('jyut6ping3.chars.dict.yaml'):
    if len(text) != 1 or not is_han(text):
        continue
    if text not in chars or w > chars[text][1]:
        chars[text] = (reading, w)

words = {}
for text, reading, w in entries('jyut6ping3.words.dict.yaml'):
    if len(text) < 2 or len(text) > 6 or not all(is_han(c) for c in text):
        continue
    syllables = reading.split()
    if len(syllables) != len(text):
        continue
    default = [chars.get(c, ('',))[0] for c in text]
    if syllables == default:
        continue
    if text not in words or w > words[text][1]:
        words[text] = (reading, w)

out = os.path.join(os.path.dirname(__file__), '..', 'Resources', 'jyutping.tsv')
with open(out, 'w', encoding='utf-8') as f:
    f.write('# Jyutping from rime-cantonese (https://github.com/rime/rime-cantonese), CC BY 4.0, by CanCLID.\n')
    for text in sorted(chars):
        f.write(f'{text}\t{chars[text][0]}\n')
    for text in sorted(words):
        f.write(f'{text}\t{words[text][0]}\n')
print(f'{len(chars)} characters, {len(words)} words -> {os.path.getsize(out) // 1024} KB')
