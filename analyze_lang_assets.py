"""Step 1 analysis: placeholders, whitespace-sensitive values, file style, flag shape."""
import json
import os
import re

from PIL import Image

BASE = r'c:\Users\user\Desktop\flutter\biteboxx-user'
LANG_DIR = os.path.join(BASE, 'assets', 'language')
IMG_DIR = os.path.join(BASE, 'assets', 'image')

with open(os.path.join(LANG_DIR, 'en.json'), encoding='utf-8') as f:
    en = json.load(f)
print('en keys:', len(en))

patterns = {
    'percent_fmt': re.compile(r'%[-+ #0]*\d*(\.\d+)?[sdfeEgGxXo%]'),
    'curly': re.compile(r'\{[^{}]*\}'),
    'html_tag': re.compile(r'<[^>]+>'),
    'html_entity': re.compile(r'&[a-zA-Z#0-9]+;'),
}
for name, pattern in patterns.items():
    hits = [(k, v) for k, v in en.items() if isinstance(v, str) and pattern.search(v)]
    print(f'{name}: {len(hits)}')
    for k, v in hits[:10]:
        print('   ', k, '=', repr(v))

ws_values = [(k, v) for k, v in en.items()
             if isinstance(v, str) and (v != v.strip() or '\n' in v)]
print('values with edge whitespace or newlines:', len(ws_values))
for k, v in ws_values:
    print('   ', k, '=', repr(v))

print('empty en values:', [k for k, v in en.items() if not str(v).strip()])

for lang in ['ar', 'bn', 'es', 'hi']:
    raw = open(os.path.join(LANG_DIR, lang + '.json'), encoding='utf-8').read()
    print(lang, '| backslash-u escapes:', '\\u' in raw,
          '| starts:', repr(raw[:30]), '| ends with newline:', raw.endswith('\n'))

for name in ['english.png', 'arabic.png', 'spanish.png', 'bangla.png', 'hindi.png']:
    path = os.path.join(IMG_DIR, name)
    image = Image.open(path).convert('RGBA')
    w, h = image.size
    px = image.load()
    corners = [px[0, 0][3], px[w - 1, 0][3], px[0, h - 1][3], px[w - 1, h - 1][3]]
    mid_edges = [px[w // 2, 0][3], px[0, h // 2][3], px[w - 1, h // 2][3], px[w // 2, h - 1][3]]
    center = px[w // 2, h // 2]
    transparent = sum(1 for y in range(h) for x in range(w) if px[x, y][3] < 10)
    print(name, image.size, 'corner_alpha=', corners, 'mid_edge_alpha=', mid_edges,
          'center_rgb=', center[:3], 'transparent_pct=', round(100 * transparent / (w * h), 1))