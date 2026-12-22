#!/usr/bin/env python3
"""works.json の作品ごとに Wikipedia からポスター画像を取って out/covers/<Wikidata ID>.<ext> に置く。
順番: 調査ファイルの poster_page（File: ページ）→ 英語版記事の先頭画像 → 日本語版記事の先頭画像。
縦長で 2MiB 以下の JPEG/PNG/WebP だけ残す。1 秒に 1 回まで。"""
import glob, json, os, re, sys, time, urllib.error, urllib.parse, urllib.request

ROOT = os.path.abspath(sys.argv[1]) if len(sys.argv) > 1 else os.getcwd()
OUT = os.path.join(ROOT, 'out', 'covers'); os.makedirs(OUT, exist_ok=True)
UA = 'yomigoro-import/1.0 (personal media diary; python-urllib)'
WIDTH = 600
_last = 0.0

def get(url, binary=False):
    global _last
    wait = 1.0 - (time.time() - _last)
    if wait > 0: time.sleep(wait)
    _last = time.time()
    req = urllib.request.Request(url, headers={'User-Agent': UA, 'Accept': '*/*'})
    for attempt in range(4):
        try:
            with urllib.request.urlopen(req, timeout=30) as r:
                data = r.read()
                ctype = r.headers.get('Content-Type', '')
            return data if binary else (json.loads(data.decode('utf-8')), ctype)
        except urllib.error.HTTPError as e:
            if e.code == 429 and attempt < 3:
                time.sleep(60 * (attempt + 1)); _last = time.time(); continue
            raise

def api(host, **params):
    params.update(action='query', format='json', formatversion='2')
    url = f'https://{host}/w/api.php?' + urllib.parse.urlencode(params)
    return get(url)[0]

def file_thumb(page_url):
    m = re.match(r'https?://(\w+)\.wikipedia\.org/wiki/(.+)', page_url)
    if not m: return None
    host, title = m.group(1) + '.wikipedia.org', urllib.parse.unquote(m.group(2))
    q = api(host, titles=title, prop='imageinfo', iiprop='url|size|mime', iiurlwidth=str(WIDTH))
    for p in q.get('query', {}).get('pages', []):
        for ii in p.get('imageinfo', []):
            return ii.get('thumburl') or ii.get('url'), ii.get('thumbwidth') or ii.get('width'), ii.get('thumbheight') or ii.get('height'), ii.get('mime')
    return None

def page_image(host, title):
    q = api(host, titles=title, prop='pageimages', piprop='thumbnail|name', pithumbsize=str(WIDTH))
    for p in q.get('query', {}).get('pages', []):
        t = p.get('thumbnail')
        if t: return t['source'], t.get('width'), t.get('height'), None
    return None

def sitelinks(qid):
    d, _ = get(f'https://www.wikidata.org/wiki/Special:EntityData/{qid}.json')
    return d['entities'][qid].get('sitelinks', {})

def portrait(w, h): return w and h and h >= w * 1.15

def save(qid, url):
    data = get(url, binary=True)
    if len(data) > 2 * 1024 * 1024: return None
    if data[:3] == b'\xff\xd8\xff': ext = 'jpg'
    elif data[:8] == b'\x89PNG\r\n\x1a\n': ext = 'png'
    elif data[:4] == b'RIFF' and data[8:12] == b'WEBP': ext = 'webp'
    else: return None
    path = os.path.join(OUT, f'{qid}.{ext}')
    open(path, 'wb').write(data)
    return path

def main():
    works = json.load(open(os.path.join(ROOT, 'out', 'works.json'), encoding='utf-8'))['works']
    pages = {}
    for f in glob.glob(os.path.join(ROOT, 'films-*.json')) + glob.glob(os.path.join(ROOT, 'anime-*.json')):
        for r in json.load(open(f, encoding='utf-8')):
            if r.get('wikidata') and r.get('poster_page'): pages[str(r['wikidata'])] = r['poster_page']
    log = open(os.path.join(ROOT, 'out', 'posters.log'), 'a', encoding='utf-8')
    done = {os.path.splitext(f)[0] for f in os.listdir(OUT)}
    got = 0
    for w in works:
        qid = (w.get('external_ids') or {}).get('wikidata')
        if not qid or qid in done: continue
        found = None
        try:
            steps = []
            if qid in pages: steps.append(('file', lambda: file_thumb(pages[qid])))
            links = None
            def en():
                nonlocal links
                links = links or sitelinks(qid)
                t = links.get('enwiki', {}).get('title'); return page_image('en.wikipedia.org', t) if t else None
            def ja():
                nonlocal links
                links = links or sitelinks(qid)
                t = links.get('jawiki', {}).get('title'); return page_image('ja.wikipedia.org', t) if t else None
            steps += [('en', en), ('ja', ja)]
            for name, fn in steps:
                r = fn()
                if r and portrait(r[1], r[2]):
                    path = save(qid, r[0])
                    if path: found = (name, path); break
        except Exception as e:
            log.write(f'{qid}\t{w["title"]}\tERROR\t{e}\n'); log.flush(); continue
        if found:
            got += 1; log.write(f'{qid}\t{w["title"]}\t{found[0]}\t{os.path.basename(found[1])}\n')
        else:
            log.write(f'{qid}\t{w["title"]}\tnone\n')
        log.flush()
    print(f'{got} 枚を保存。log: out/posters.log')

if __name__ == '__main__':
    main()
