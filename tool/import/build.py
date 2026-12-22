#!/usr/bin/env python3
"""調査結果 (books-*.json, manga-*.json, films-*.json, anime-*.json) から
out/books.csv（Openreads の CSV）、out/works.json（鑑賞記録の取り込み）、
out/works.yomigoro-works.zip（works.json とポスター）を作る。
使い方: python3 build.py <データのフォルダ>（省略すると今いる場所）
ポスターは posters.py が out/covers/ に置き、build.py は在るものだけ cover に書く。"""
import csv, glob, json, os, re, sys, datetime, unicodedata, zipfile

ROOT = os.path.abspath(sys.argv[1]) if len(sys.argv) > 1 else os.getcwd()
OUT = os.path.join(ROOT, 'out')
NOW = datetime.datetime.now(datetime.timezone.utc).strftime('%Y-%m-%dT%H:%M:%S.000Z')

def load(pattern):
    rows = []
    for f in sorted(glob.glob(os.path.join(ROOT, pattern)),
                    key=lambda s: [int(x) if x.isdigit() else x for x in re.split(r'(\d+)', s)]):
        try:
            data = json.load(open(f, encoding='utf-8'))
        except Exception as e:
            print('skip', f, e, file=sys.stderr); continue
        for r in data:
            r['_file'] = os.path.basename(f); rows.append(r)
    return rows

def s(v): return '' if v is None else str(v).strip()
def digits(v): return re.sub(r'\D', '', s(v))
def fold(t): return re.sub(r'[\s　・:：!！?？、。「」『』（）()\-－—~〜]', '', unicodedata.normalize('NFKC', s(t))).lower()

# ---- 本と漫画 → books.csv
HEADER = ['title','subtitle','author','description','status','favourite','deleted','rating','pages',
          'publisher','publication_year','original_publication_year','isbn','ol_work_id','ol_edition_id',
          'language','tags','my_review','notes','book_format','readings','date_added','date_modified',
          'title_reading','author_reading','label','publication_date','series_name','series_volume',
          'current_page','pinned']

def book_row(r, tag):
    isbn = digits(r.get('isbn'))
    pub = s(r.get('publication_date'))
    year = pub[:4] if re.match(r'^\d{4}', pub) else ''
    olid = s(r.get('olid'))
    ol_work = olid if re.match(r'^OL\d+W$', olid) else ''
    ol_ed = olid if re.match(r'^OL\d+M$', olid) else ''
    vols = r.get('volumes')
    notes = ''
    if tag == '漫画' and vols: notes = f'全{vols}巻' if str(vols).isdigit() else s(vols)
    fp = r.get('first_published')
    return [s(r.get('title')), '', s(r.get('author')), '', 'read', 'false', 'false', '', s(r.get('pages')),
            s(r.get('publisher')), year, s(fp) if fp else '', isbn, ol_work, ol_ed, 'ja', tag, '', notes,
            'paperback', '', NOW, NOW, s(r.get('title_reading')), s(r.get('author_reading')), '', pub,
            '', '', '', '']

def build_books():
    rows, seen, dup = [], set(), []
    for tag, pat in (('本', 'books*.json'), ('漫画', 'manga-*.json')):
        for r in load(pat):
            key = digits(r.get('isbn')) or fold(r.get('title'))
            if key in seen: dup.append((s(r.get('title')), r['_file'])); continue
            seen.add(key); rows.append(book_row(r, tag))
    path = os.path.join(OUT, 'books.csv')
    with open(path, 'w', newline='', encoding='utf-8') as f:
        w = csv.writer(f, lineterminator='\r\n'); w.writerow(HEADER); w.writerows(rows)
    print(f'books.csv: {len(rows)} 行（本 {sum(1 for r in rows if r[16]=="本")}、漫画 {sum(1 for r in rows if r[16]=="漫画")}）、重複 {len(dup)}')
    for d in dup: print('  重複:', *d)
    return rows

# ---- 映画とアニメ → works.json
def ids_of(r, kind):
    ids = {}
    for k in ('wikidata', 'imdb', 'tmdb_movie', 'mal', 'tvmaze'):
        v = s(r.get(k))
        if v and v.lower() not in ('none', 'null'): ids[k] = v
    return ids

def build_works(covers):
    works, seen_id, seen_title, dup, seasons = [], {}, {}, [], []
    for kind, pat in (('movie', 'films-*.json'), ('anime', 'anime-*.json')):
        for r in load(pat):
            if kind == 'anime' and (r.get('season') not in (None, '', 1, '1', 'S1')):
                seasons.append(r); continue
            title = s(r.get('title'))
            if not title: continue
            ids = ids_of(r, kind)
            year = r.get('year') if isinstance(r.get('year'), int) else (int(s(r.get('year'))[:4]) if re.match(r'^\d{4}', s(r.get('year'))) else None)
            key_ids = [f'{k}={v}' for k, v in ids.items()]
            hit = next((seen_id[k] for k in key_ids if k in seen_id), None)
            if hit is None:
                tk = (fold(title), year)
                hit = seen_title.get(tk)
            if hit is not None:
                dup.append((title, r['_file'], hit['title'])); 
                for k, v in ids.items(): hit['external_ids'].setdefault(k, v)
                continue
            creators = r.get('creators')
            if isinstance(creators, list): creators = '、'.join(s(c) for c in creators if s(c))
            w = {'kind': kind, 'title': title}
            if s(r.get('original_title')) and s(r.get('original_title')) != title: w['original_title'] = s(r.get('original_title'))
            if year: w['year'] = year
            if s(creators): w['creators'] = s(creators)
            w['external_ids'] = ids
            cover = covers.get(ids.get('wikidata')) or covers.get(fold(title))
            if cover: w['cover'] = 'covers/' + cover
            works.append(w)
            for k in key_ids: seen_id[k] = w
            seen_title[(fold(title), year)] = w
    for w in works:
        if not w['external_ids']: del w['external_ids']
    path = os.path.join(OUT, 'works.json')
    json.dump({'version': 1, 'works': works}, open(path, 'w', encoding='utf-8'), ensure_ascii=False, indent=1)
    json.dump(seasons, open(os.path.join(OUT, 'seasons.json'), 'w', encoding='utf-8'), ensure_ascii=False, indent=1)
    n_cov = sum(1 for w in works if 'cover' in w)
    print(f'works.json: {len(works)} 作品（映画 {sum(1 for w in works if w["kind"]=="movie")}、アニメ {sum(1 for w in works if w["kind"]=="anime")}）、ポスター {n_cov}、重複 {len(dup)}、続きのシーズン {len(seasons)}（seasons.json に退避）')
    for d in dup: print('  重複:', *d)
    return works

def covers_index():
    idx = {}
    d = os.path.join(OUT, 'covers')
    if not os.path.isdir(d): return idx
    for f in os.listdir(d):
        stem = os.path.splitext(f)[0]
        idx[stem] = f
    return idx

def pack(works):
    path = os.path.join(OUT, 'works.yomigoro-works.zip')
    with zipfile.ZipFile(path, 'w', zipfile.ZIP_DEFLATED) as z:
        z.write(os.path.join(OUT, 'works.json'), 'works.json')
        for w in works:
            if 'cover' in w:
                z.write(os.path.join(OUT, 'covers', os.path.basename(w['cover'])), w['cover'])
    print(f'{os.path.basename(path)}: {os.path.getsize(path) // 1024} KiB')

if __name__ == '__main__':
    os.makedirs(OUT, exist_ok=True)
    build_books()
    pack(build_works(covers_index()))
