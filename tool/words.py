#!/usr/bin/env python3
"""Makes words/english.gz, what Ark checks spelling against.

Every English at once (American, British, Canadian, Australian), from SCOWL
(words/LICENCE.txt): `npm pack wordlist-english dictionary-en dictionary-en-au
dictionary-en-ca`, unpacked in folders of their own, given as arguments.
A line is a word in small letters and a sign: 1 to 6, how rare it is, or N for
a name.
"""
import glob, gzip, json, re, sys

words, names = {}, set()
for folder in sys.argv[1:]:
    for f in glob.glob(f'{folder}/**/*-words-*.json', recursive=True):
        kind, size = re.search(r'(\w+)-words-(\d+)\.json$', f).groups()
        size = int(size)
        # The rarest hide more mistakes than they allow words ("calender").
        if size > 60 and kind == 'english':
            continue
        for w in json.load(open(f)):
            if re.fullmatch(r'[a-z]+', w) and (len(w) > 1 or w in 'ai'):
                words[w] = min(words.get(w, 99), size)
    for f in glob.glob(f'{folder}/**/index.dic', recursive=True):
        for line in open(f, encoding='utf8'):
            if re.fullmatch(r'[A-Z][a-z]+', w := line.strip().split('/')[0]):
                names.add(w.lower())
sign = {10: 1, 20: 2, 35: 3, 40: 3, 50: 4, 55: 5, 60: 5, 70: 6}
all = {w: str(sign[n]) for w, n in words.items()} | {w: 'N' for w in names if w not in words}
with open('words/english.gz', 'wb') as out:
    out.write(gzip.compress(''.join(f'{w}{all[w]}\n' for w in sorted(all)).encode(), 9, mtime=0))
print(len(words), 'words,', len(all) - len(words), 'names')
