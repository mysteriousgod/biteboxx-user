#!/usr/bin/env python3
"""Translation & asset tooling for the BiteBoxx user-app language files.

Subcommands:
  audit             Compare every language file against en.json.
  fill <codes...>   Translate keys missing from existing language files and
                    re-translate keys left in English (see RETRANSLATE map).
  build <codes...>  Create a brand-new <code>.json from en.json values.
  flags             Download IT/DE/NL flags and render 78x78 circular PNGs.
  validate          Full integrity check across all language files.

Translation source: public Google Translate `translate_a/single` (gtx) endpoint.
Requests are batched (newline-joined) with recursive split-on-mismatch so every
source string maps to exactly one translation.

Safety rules baked in:
  * en.json contains no %s / {placeholder} / HTML tokens (verified), but embedded
    newlines and leading/trailing spaces DO occur and are UI-significant:
    newlines travel through a private-use sentinel and edge whitespace is stripped
    before translation and re-attached afterwards.
  * Brand/acronym values (BiteBoxx, OTP, TIN, NID, Whatsapp) are copied verbatim.
  * Output style matches existing files: 2-space indent, raw UTF-8, no trailing NL.
"""
import argparse
import io
import json
import os
import sys
import time
import urllib.parse
import urllib.request

if hasattr(sys.stdout, 'reconfigure'):
    sys.stdout.reconfigure(encoding='utf-8', errors='replace')

BASE_DIR = os.path.dirname(os.path.abspath(__file__))
LANG_DIR = os.path.join(BASE_DIR, 'assets', 'language')
IMAGE_DIR = os.path.join(BASE_DIR, 'assets', 'image')
EN_PATH = os.path.join(LANG_DIR, 'en.json')

TRANSLATE_URL = ('https://translate.googleapis.com/translate_a/single'
                 '?client=gtx&sl=en&tl={tl}&dt=t&q={q}')
USER_AGENT = ('Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 '
              '(KHTML, like Gecko) Chrome/124.0 Safari/537.36')

SENTINEL = '\ue001'          # stands in for embedded newlines inside a batch line
BATCH_CHAR_BUDGET = 1200     # keeps quoted URLs small (~4 KB)
REQUEST_DELAY = 0.25         # polite pacing between successful requests
MAX_ATTEMPTS = 5

# Keys whose value is a brand name and must never be translated.
PROTECT_KEYS = {'your_business_name'}
# Values that are universal acronyms/brands; copied verbatim in every language.
PROTECT_VALUES = {'BiteBoxx', 'Whatsapp', 'OTP', 'TIN', 'NID'}

# Existing language files that contain these English strings and need retranslation.
RETRANSLATE = {
    'ar': ['add_a_location', 'choose_location', 'current', 'current_location',
           'no_saved_address'],
    'bn': ['add_a_location', 'choose_location', 'current', 'current_location',
           'no_saved_address'],
    'es': ['add_a_location', 'choose_location', 'current', 'current_location',
           'no_saved_address', 'your_order_is_arriving_soon'],
    'hi': [],
}

# Newline-structure quirks that exist in the original vendor translations
# (verified identical to git HEAD). Left untouched on purpose; listed here so
# `validate` treats them as known cosmetic deviations, not regressions.
KNOWN_VENDOR_NEWLINE_QUIRKS = {
    'ar': {'cash_back'},
    'bn': {'choose_your_interests', 'now_you_are_in_guest_mode',
           'not_available_now_break', 'your_registration_has_been_completed_successfully',
           'you_want_to_delete', 'upload_deliveryman_photo',
           'please_add_your_address_for_your_better_experience',
           'find_restaurants_near_you', 'upload_jpg_png_gif_maximum_2_mb',
           'currently_the_restaurant_is_unavailable_the_restaurant_will_be_available_at',
           'cash_back'},
    'es': {'upload_deliveryman_photo'},
    'hi': {'choose_your_interests', 'not_available_now_break',
           'please_add_your_address_for_your_better_experience', 'cash_back'},
}

# Keys whose newline structure broke during build and need strict fragment
# re-translation (each en newline-separated fragment translated separately).
REPAIR_NEWLINE_KEYS = {
    'de': ['your_registration_has_been_completed_successfully', 'cash_back'],
    'it': ['your_registration_has_been_completed_successfully'],
    'nl': [],
}

# New languages: code -> (display name, flag file, flagcdn country code)
NEW_LANGUAGES = {
    'it': ('Italian', 'italian.png', 'it'),
    'nl': ('Dutch', 'dutch.png', 'nl'),
    'de': ('German', 'german.png', 'de'),
}

FLAG_SIZE = 78              # canvas size, matches english/arabic/spanish.png
# Existing flags are 78x56 rounded-rect flag images centered on a 78x78 canvas
# (measured from spanish.png: opaque rows 11..66, full width, corner radius ~8).
FLAG_RECT_HEIGHT = 56
FLAG_RECT_TOP = 11
FLAG_CORNER_RADIUS = 8


def load_json(path):
    with open(path, encoding='utf-8') as f:
        return json.load(f)


def save_json(path, data):
    """Match existing file style: 2-space indent, raw unicode, no trailing newline."""
    with open(path, 'w', encoding='utf-8', newline='\n') as f:
        f.write(json.dumps(data, indent=2, ensure_ascii=False))


# ----------------------------------------------------------------- translation

def _request(text, target_lang):
    """Single GET; returns data[0] (list of sentence groups) or None after retries."""
    url = TRANSLATE_URL.format(tl=target_lang, q=urllib.parse.quote(text))
    req = urllib.request.Request(url, headers={'User-Agent': USER_AGENT})
    for attempt in range(MAX_ATTEMPTS):
        try:
            with urllib.request.urlopen(req, timeout=30) as resp:
                data = json.loads(resp.read().decode('utf-8'))
            time.sleep(REQUEST_DELAY)
            return data[0]
        except Exception as exc:  # network, HTTP 429/5xx, JSON parse
            wait = 2 ** attempt
            print(f'    request failed ({exc}); retry {attempt + 1}/{MAX_ATTEMPTS} in {wait}s')
            time.sleep(wait)
    return None


def _group_text(group):
    """Each sentence group is a flat list [translated, original, null, ...] or,
    in the chunked variant, a list of such chunks. Extract translation only."""
    if isinstance(group, str):
        return group
    if not group:
        return ''
    first = group[0]
    if isinstance(first, str):
        return first
    if isinstance(first, (list, tuple)) and first and isinstance(first[0], str):
        return ''.join(p[0] for p in group
                       if isinstance(p, (list, tuple)) and p and isinstance(p[0], str))
    return ''


def translate_lines(lines, target_lang):
    """Translate one-line strings 1:1. Entry is None when translation failed.

    A multi-line query normally returns one sentence group per line. When the
    count mismatches (Google splits/merges sentences) the batch is halved
    recursively; a single line always concatenates to its full translation.
    """
    if not lines:
        return []
    sentences = _request('\n'.join(lines), target_lang)
    if sentences is None:
        return [None] * len(lines)
    texts = [_group_text(group).strip('\n') for group in sentences]
    if len(texts) == len(lines):
        return texts
    if len(lines) == 1:
        # A single line may come back as several sentence groups; they are
        # contiguous fragments of the same translation.
        return [''.join(texts)]
    mid = len(lines) // 2
    return (translate_lines(lines[:mid], target_lang)
            + translate_lines(lines[mid:], target_lang))


def _split_edges(value):
    lead = value[:len(value) - len(value.lstrip(' \t'))]
    trail = value[len(value.rstrip(' \t')):]
    return lead, trail, value.strip(' \t')


def translate_values(values, target_lang):
    """Translate raw values (may contain newlines and edge whitespace).

    Returns (translations, failed_indexes). Never raises: a failed value falls
    back to the English source so the output file stays complete.
    """
    prepared = []  # (lead, trail, sentinel_line, newline_count)
    for value in values:
        lead, trail, core = _split_edges(value)
        prepared.append((lead, trail, core.replace('\n', SENTINEL), core.count('\n')))

    results = [None] * len(values)

    def flush(chunk, chunk_start):
        if not chunk:
            return
        texts = translate_lines([p[2] for p in chunk], target_lang)
        for i, text in enumerate(texts):
            idx = chunk_start + i
            lead, trail, sentinel_line, nl_count = chunk[i]
            if text is None or text.count(SENTINEL) != nl_count:
                # Google dropped/mangled the newline sentinel: fall back to
                # translating each newline-separated fragment individually.
                fragments = sentinel_line.replace(SENTINEL, '\n').split('\n')
                frag_texts = translate_lines(fragments, target_lang)
                if len(frag_texts) == len(fragments) and all(t is not None for t in frag_texts):
                    text = '\n'.join(frag_texts)
                elif text is None:
                    continue  # leave None -> caller falls back to English
            text = text.replace(SENTINEL, '\n')
            if text.count('\n') != nl_count:
                text = text.replace('\n', ' ')  # best effort; never crash
            text = text.strip()
            if text:
                results[idx] = lead + text + trail

    chunk, chunk_len, chunk_start = [], 0, 0
    for i, item in enumerate(prepared):
        size = len(item[2]) + 1
        if chunk and chunk_len + size > BATCH_CHAR_BUDGET:
            flush(chunk, chunk_start)
            chunk, chunk_len = [], 0
            chunk_start = i
        chunk.append(item)
        chunk_len += size
    flush(chunk, chunk_start)

    translations, failed = [], []
    for i, value in enumerate(values):
        if results[i] is None:
            failed.append(i)
            translations.append(value)  # safe fallback: English source
        else:
            translations.append(results[i])
    return translations, failed


# ------------------------------------------------------------------- commands

def cmd_audit(_args):
    en = load_json(EN_PATH)
    print(f'en.json: {len(en)} keys')
    print(f"en your_business_name = {en.get('your_business_name')!r}")
    for lang_file in sorted(os.listdir(LANG_DIR)):
        if not lang_file.endswith('.json') or lang_file == 'en.json':
            continue
        code = lang_file[:-5]
        data = load_json(os.path.join(LANG_DIR, lang_file))
        missing = [k for k in en if k not in data]
        extra = [k for k in data if k not in en]
        empty = [k for k, v in data.items() if not str(v).strip()]
        identical = [k for k, v in data.items() if k in en and v == en[k]]
        print(f'\n{code}: {len(data)} keys | missing={len(missing)} extra={len(extra)} '
              f'empty={len(empty)} identical_to_en={len(identical)}')
        if missing:
            print('  missing sample:', missing[:8])
        if extra:
            print('  extra:', extra)
        if identical:
            print('  identical:', identical[:20])


def cmd_fill(args):
    en = load_json(EN_PATH)
    for code in args.codes:
        path = os.path.join(LANG_DIR, f'{code}.json')
        if not os.path.exists(path):
            print(f'{code}: file not found, use `build` instead')
            continue
        data = load_json(path)
        missing = [k for k in en if k not in data]
        retranslate = [k for k in RETRANSLATE.get(code, []) if k in data and k in en]
        jobs = missing + retranslate
        if not jobs:
            print(f'{code}: nothing to fill')
            continue
        print(f'{code}: translating {len(jobs)} keys '
              f'({len(missing)} missing, {len(retranslate)} retranslated)')
        translations, failed = translate_values([str(en[k]) for k in jobs], code)
        for key, text in zip(jobs, translations):
            data[key] = text
        save_json(path, data)
        status = 'OK' if not failed else f'{len(failed)} FAILED (kept English)'
        print(f'{code}: done [{status}]')
        if failed:
            print('  failed keys:', [jobs[i] for i in failed])


def cmd_build(args):
    en = load_json(EN_PATH)
    keys = list(en)
    for code in args.codes:
        if code not in NEW_LANGUAGES:
            print(f'{code}: not a registered new language {list(NEW_LANGUAGES)}')
            continue
        path = os.path.join(LANG_DIR, f'{code}.json')
        print(f'{code}: building {len(keys)} keys -> {os.path.basename(path)}')
        out = {}
        pending = []
        for key in keys:
            value = str(en[key])
            if key in PROTECT_KEYS or value.strip() in PROTECT_VALUES:
                out[key] = en[key]
            else:
                pending.append((key, value))
        translations, failed = translate_values([v for _, v in pending], code)
        for (key, _), text in zip(pending, translations):
            out[key] = text
        ordered = {key: out[key] for key in keys}  # preserve en.json key order
        save_json(path, ordered)
        status = 'OK' if not failed else f'{len(failed)} FAILED (kept English)'
        print(f'{code}: done [{status}]')
        if failed:
            print('  failed keys:', [pending[i][0] for i in failed][:20])


def cmd_repair(_args):
    """Fix the two deviation classes validate() reports:
    1. edge-whitespace loss (mechanical, no re-translation): en values with
       leading/trailing spaces are concatenated with runtime data, so the
       target value must keep the same edges.
    2. newline-structure loss in built files (REPAIR_NEWLINE_KEYS): strict
       fragment re-translation guarantees the exact en newline count.
    Vendor newline quirks (KNOWN_VENDOR_NEWLINE_QUIRKS) are left untouched.
    """
    en = load_json(EN_PATH)

    for filename in sorted(os.listdir(LANG_DIR)):
        if not filename.endswith('.json') or filename == 'en.json':
            continue
        code = filename[:-5]
        path = os.path.join(LANG_DIR, filename)
        data = load_json(path)
        changed = False
        for key, value in data.items():
            if key not in en:
                continue
            env = str(en[key])
            if env == env.strip() or str(value) != str(value).strip():
                continue
            lead = env[:len(env) - len(env.lstrip(' \t'))]
            trail = env[len(env.rstrip(' \t')):]
            data[key] = lead + str(value).strip() + trail
            changed = True
            print(f'  {code}.{key}: reattached edge whitespace')
        if changed:
            save_json(path, data)

    for code, keys in REPAIR_NEWLINE_KEYS.items():
        if not keys:
            continue
        path = os.path.join(LANG_DIR, f'{code}.json')
        data = load_json(path)
        fragments_jobs = [(key, fragment)
                          for key in keys
                          for fragment in str(en[key]).split('\n')]
        texts, failed = translate_values([f for _, f in fragments_jobs], code)
        if failed:
            print(f'  {code}: {len(failed)} fragment(s) failed, file untouched')
            continue
        joined = {}
        for (key, _fragment), text in zip(fragments_jobs, texts):
            joined.setdefault(key, []).append(text)
        for key, fragments in joined.items():
            data[key] = '\n'.join(fragments)
            print(f'  {code}.{key}: strict re-translation -> {data[key]!r}')
        save_json(path, data)
    print('repair complete')


def cmd_flags(_args):
    from PIL import Image, ImageDraw

    for code, (_name, filename, country) in NEW_LANGUAGES.items():
        url = f'https://flagcdn.com/w320/{country}.png'
        print(f'{code}: downloading {url}')
        req = urllib.request.Request(url, headers={'User-Agent': USER_AGENT})
        with urllib.request.urlopen(req, timeout=30) as resp:
            raw = resp.read()
        flag = Image.open(io.BytesIO(raw)).convert('RGBA')
        flag = flag.resize((FLAG_SIZE, FLAG_RECT_HEIGHT), Image.LANCZOS)

        # Rounded-rect mask supersampled 4x for anti-aliased edges, matching the
        # measured silhouette of the existing english/arabic/spanish flags.
        scale = 4
        mask = Image.new('L', (FLAG_SIZE * scale, FLAG_SIZE * scale), 0)
        draw = ImageDraw.Draw(mask)
        draw.rounded_rectangle(
            [0, FLAG_RECT_TOP * scale,
             FLAG_SIZE * scale - 1, (FLAG_RECT_TOP + FLAG_RECT_HEIGHT) * scale - 1],
            radius=FLAG_CORNER_RADIUS * scale, fill=255)
        mask = mask.resize((FLAG_SIZE, FLAG_SIZE), Image.LANCZOS)
        # paste() requires a mask matching the source (78x56), not the canvas.
        rect_mask = mask.crop((0, FLAG_RECT_TOP, FLAG_SIZE, FLAG_RECT_TOP + FLAG_RECT_HEIGHT))

        canvas = Image.new('RGBA', (FLAG_SIZE, FLAG_SIZE), (0, 0, 0, 0))
        canvas.paste(flag, (0, FLAG_RECT_TOP), rect_mask)
        canvas.putalpha(mask)  # enforce crisp mask alpha on the whole canvas

        out_path = os.path.join(IMAGE_DIR, filename)
        canvas.save(out_path, 'PNG')
        print(f'{code}: saved {out_path} ({os.path.getsize(out_path)} bytes)')


def cmd_validate(_args):
    en = load_json(EN_PATH)
    en_keys = set(en)
    all_files = sorted(f for f in os.listdir(LANG_DIR) if f.endswith('.json'))
    problems = 0
    print(f'{"lang":6} {"keys":>5} {"missing":>8} {"empty":>6} {"nl-mismatch":>12} '
          f'{"sp-mismatch":>12} {"sentinel":>9} {"identical":>10}')
    for filename in all_files:
        code = filename[:-5]
        data = load_json(os.path.join(LANG_DIR, filename))
        missing = en_keys - set(data)
        empty = [k for k, v in data.items() if not str(v).strip()]
        nl_bad = [k for k, v in data.items()
                  if k in en and str(v).count('\n') != str(en[k]).count('\n')]
        vendor_quirks = [k for k in nl_bad
                         if k in KNOWN_VENDOR_NEWLINE_QUIRKS.get(code, set())]
        nl_bad = [k for k in nl_bad if k not in vendor_quirks]
        sp_bad = [k for k, v in data.items()
                  if k in en and str(en[k]) != str(en[k]).strip()
                  and str(v) == str(v).strip()]
        sentinel = [k for k, v in data.items() if SENTINEL in str(v)]
        identical = [k for k, v in data.items() if k in en and v == en[k]
                     and str(en[k]).strip() not in PROTECT_VALUES]
        problems += len(missing) + len(empty) + len(nl_bad) + len(sp_bad) + len(sentinel)
        print(f'{code:6} {len(data):>5} {len(missing):>8} {len(empty):>6} {len(nl_bad):>12} '
              f'{len(sp_bad):>12} {len(sentinel):>9} {len(identical):>10}')
        if missing:
            print('   missing:', sorted(missing)[:10])
        if nl_bad:
            print('   newline-mismatch:', nl_bad[:10])
        if vendor_quirks:
            print(f'   vendor newline quirks (pre-existing, whitelisted): '
                  f'{len(vendor_quirks)}')
        if sp_bad:
            print('   space-mismatch:', sp_bad[:10])
        if sentinel:
            print('   sentinel-leak:', sentinel[:10])
        if identical:
            print('   identical-to-en (review):', identical[:15])
    for code, (_name, filename, _c) in NEW_LANGUAGES.items():
        path = os.path.join(IMAGE_DIR, filename)
        ok = os.path.exists(path)
        detail = 'MISSING'
        if ok:
            from PIL import Image
            with Image.open(path) as img:
                detail = f'{img.size} {img.mode}'
                ok = img.size == (FLAG_SIZE, FLAG_SIZE) and img.mode == 'RGBA'
        print(f'flag {code}: {"OK " + detail if ok else "BAD " + filename + " (" + detail + ")"}')
        if not ok:
            problems += 1
    print(f'\n{"ALL CHECKS PASSED" if problems == 0 else str(problems) + " PROBLEMS"}')
    return 0 if problems == 0 else 1


def main():
    parser = argparse.ArgumentParser(description='Language file tooling')
    sub = parser.add_subparsers(dest='command', required=True)
    sub.add_parser('audit')
    sub.add_parser('repair')
    p_fill = sub.add_parser('fill')
    p_fill.add_argument('codes', nargs='+')
    p_build = sub.add_parser('build')
    p_build.add_argument('codes', nargs='+')
    sub.add_parser('flags')
    sub.add_parser('validate')
    args = parser.parse_args()
    {'audit': cmd_audit, 'fill': cmd_fill, 'build': cmd_build, 'repair': cmd_repair,
     'flags': cmd_flags, 'validate': cmd_validate}[args.command](args)


if __name__ == '__main__':
    main()