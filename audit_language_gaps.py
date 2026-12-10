"""One-off audit: compare each language JSON against en.json for missing keys."""
import json
import os

BASE = os.path.join(os.path.dirname(os.path.abspath(__file__)), 'assets', 'language')


def load(name):
    with open(os.path.join(BASE, name + '.json'), encoding='utf-8') as f:
        return json.load(f)


def main():
    en = load('en')
    en_keys = set(en.keys())
    print('en keys:', len(en_keys))

    for lang in ['ar', 'bn', 'es', 'hi']:
        data = load(lang)
        keys = set(data.keys())
        missing = sorted(en_keys - keys)
        extra = sorted(keys - en_keys)
        empty = [k for k, v in data.items() if isinstance(v, str) and not v.strip()]
        identical = [k for k, v in data.items() if k in en and v == en[k]]
        print(f'{lang}: total={len(keys)} missing_vs_en={len(missing)} extra={len(extra)} '
              f'empty_values={len(empty)} identical_to_en={len(identical)}')
        if missing:
            print('   missing sample:', missing[:20])
        if extra:
            print('   extra sample:', extra[:10])


if __name__ == '__main__':
    main()