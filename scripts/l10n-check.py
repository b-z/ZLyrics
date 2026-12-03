#!/usr/bin/env python3
"""Lists UI strings missing from en/ja Localizable.strings. Run after scripts/build.sh."""
import glob, json, os, re, sys
os.chdir(os.path.join(os.path.dirname(__file__), '..'))
keys = {}
# Newest copy per source file: Debug and Release builds leave their own, possibly stale.
newest = {}
for f in glob.glob('build/Build/Intermediates.noindex/ZLyrics.build/*/ZLyrics.build/Objects-normal/*/*.stringsdata'):
    name = os.path.basename(f)
    if name not in newest or os.path.getmtime(f) > os.path.getmtime(newest[name]): newest[name] = f
for f in newest.values():
    d = json.load(open(f))
    if d['source'].endswith('Diagnostics.swift'): continue
    for items in d.get('tables', {}).values():
        for it in items: keys.setdefault(it['key'], os.path.basename(d['source']))
han = re.compile(r'[一-鿿　-〿＀-￯]')
bad = 0
for lang in ('en', 'ja'):
    have = set(re.findall(r'^"((?:[^"\\]|\\.)*)" = ', open(f'Resources/{lang}.lproj/Localizable.strings').read(), re.M))
    have = {json.loads(f'"{k}"') for k in have}
    for k, src in sorted(keys.items()):
        if han.search(k) and k not in have:
            print(f'{lang}: {src}: {json.dumps(k, ensure_ascii=False)}'); bad += 1
print('全部已翻译' if not bad else f'缺 {bad} 条')
sys.exit(1 if bad else 0)
