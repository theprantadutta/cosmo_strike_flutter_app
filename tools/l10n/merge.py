"""Numbered texts for translators, and their work back into assets/l10n.

  python tools/l10n/merge.py split        # build/l10n/en_1.txt ... (only texts some language lacks)
  python tools/l10n/merge.py merge [de]   # build/l10n/de_*.txt -> assets/l10n/de.json, and complain

A line is `number<TAB>text<TAB>file`; the translator writes `number<TAB>translation`.
Line breaks inside a text are written as \\n.
"""
import glob, json, os, re, sys
sys.stdout.reconfigure(encoding='utf-8')
OUT, L10N = 'build/l10n', 'assets/l10n'
keys = json.load(open('tools/l10n/keys.json', encoding='utf-8'))
order = list(keys)
holes = lambda s: sorted(set(re.findall(r'\{\w+\}', s)))
load = lambda c: json.load(open(f'{L10N}/{c}.json', encoding='utf-8'))
codes = [os.path.basename(f)[:-5] for f in glob.glob(f'{L10N}/*.json')]

if sys.argv[1] == 'split':
    os.makedirs(OUT, exist_ok=True)
    have = set.intersection(*[set(load(c)) for c in codes])
    todo = [k for k in order if k not in have]
    json.dump(todo, open(f'{OUT}/order.json', 'w', encoding='utf-8'), ensure_ascii=False)
    for i in range(0, len(todo), 340):
        with open(f'{OUT}/en_{i // 340 + 1}.txt', 'w', encoding='utf-8', newline='\n') as f:
            for n in range(i, min(i + 340, len(todo))):
                f.write(f"{n}\t{todo[n]!s}\t{keys[todo[n]].split('/')[-1]}".replace('\n', '\\n') + '\n')
    print(len(todo), 'texts')
else:
    todo = json.load(open(f'{OUT}/order.json', encoding='utf-8'))
    bad = 0
    for c in sys.argv[2:] or codes:
        texts = {k: v for k, v in load(c).items() if k in keys}
        for f in sorted(glob.glob(f'{OUT}/{c}_*.txt')):
            for line in open(f, encoding='utf-8'):
                line = line.rstrip('\r\n')
                if not line.strip(): continue
                n, _, v = line.partition('\t')
                k, v = todo[int(n)], v.split('\t')[0].replace('\\n', '\n')
                # Pieces of a split headline keep their own ending.
                if k.endswith((' ', '\n')): v = v.rstrip() + k[len(k.rstrip()):]
                problem = 'empty' if not v.strip() else 'holes' if holes(k) != holes(v) else 'em dash' if '\u2014' in v else None
                if problem: bad += 1; print(f'{c} {n} {problem}: {k!r} -> {v!r}'); continue
                texts[k] = v
        missing = [k for k in order if k not in texts]
        long = [(k, texts[k]) for k in texts if len(k) <= 14 and len(texts[k]) > max(len(k) * 1.6, len(k) + 4)]
        json.dump({k: texts[k] for k in order if k in texts}, open(f'{L10N}/{c}.json', 'w', encoding='utf-8', newline='\n'), ensure_ascii=False, indent=1)
        print(f'{c}: {len(texts)} done, {len(missing)} missing, {len(long)} short labels grew a lot')
        for k, v in long[:400]: print(f'   long: {todo.index(k) if k in todo else "?"} {k!r} -> {v!r}')
    print('problems:', bad)
