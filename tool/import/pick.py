#!/usr/bin/env python3
"""候補リストから読んだ・観たものを選ぶ。使い方: python3 pick.py <候補.txt>
1行1件の候補を読み、同じ場所の <候補>.chosen.txt に「題名<TAB>状態<TAB>メモ」を書く。
状態: x=最後まで  ~=途中まで  (空)=未読・未見。メモには巻数やシーズンを書く。"""
import curses, sys, os

HELP = 'j/k n/p 移動  space 最後まで  h 途中まで  m メモ(巻・シーズン)  a 全部  enter 保存  q 保存せず終了'

def load(out, items):
    state, note = {}, {}
    if os.path.exists(out):
        for l in open(out, encoding='utf-8'):
            f = l.rstrip('\n').split('\t')
            if not f[0]: continue
            if f[0] in items:
                i = items.index(f[0])
                state[i] = f[1] if len(f) > 1 and f[1] else 'x'
                if len(f) > 2 and f[2]: note[i] = f[2]
    return state, note

def ask(stdscr, prompt, old):
    h, w = stdscr.getmaxyx()
    stdscr.addnstr(h - 1, 0, (prompt + ' [' + old + '] > ').ljust(w - 1), w - 1)
    curses.echo(); curses.curs_set(1)
    try:
        s = stdscr.getstr(h - 1, min(len(prompt) + len(old) + 6, w - 2)).decode('utf-8', 'replace').strip()
    except Exception:
        s = ''
    curses.noecho(); curses.curs_set(0)
    return s if s else old

def main(stdscr, src):
    name = os.path.splitext(os.path.basename(src))[0]
    out = os.path.splitext(src)[0] + '.chosen.txt'
    items = [l.rstrip('\n') for l in open(src, encoding='utf-8') if l.strip()]
    state, note = load(out, items)
    cur, top = 0, 0
    curses.curs_set(0)
    while True:
        h, w = stdscr.getmaxyx()
        rows = h - 4
        if cur < top: top = cur
        if cur >= top + rows: top = cur - rows + 1
        stdscr.erase()
        done = sum(1 for v in state.values() if v == 'x'); part = sum(1 for v in state.values() if v == '~')
        stdscr.addnstr(0, 0, f'{name}  最後まで {done}  途中 {part}  全 {len(items)}', w - 1, curses.A_BOLD)
        stdscr.addnstr(1, 0, HELP, w - 1)
        for r in range(rows):
            i = top + r
            if i >= len(items): break
            mark = {'x': '[x]', '~': '[~]'}.get(state.get(i), '[ ]')
            attr = curses.A_REVERSE if i == cur else curses.A_NORMAL
            line = f'{mark} {i+1:3d}. {items[i]}' + (f'   ({note[i]})' if i in note else '')
            stdscr.addnstr(r + 3, 0, line, w - 1, attr)
        stdscr.refresh()
        k = stdscr.getch()
        if k in (ord('j'), ord('n'), curses.KEY_DOWN): cur = min(cur + 1, len(items) - 1)
        elif k in (ord('k'), ord('p'), curses.KEY_UP): cur = max(cur - 1, 0)
        elif k == curses.KEY_NPAGE: cur = min(cur + rows, len(items) - 1)
        elif k == curses.KEY_PPAGE: cur = max(cur - rows, 0)
        elif k == ord('g'): cur = 0
        elif k == ord('G'): cur = len(items) - 1
        elif k == ord(' '):
            if state.get(cur) == 'x': state.pop(cur)
            else: state[cur] = 'x'
            cur = min(cur + 1, len(items) - 1)
        elif k == ord('h'):
            if state.get(cur) == '~': state.pop(cur)
            else: state[cur] = '~'
            cur = min(cur + 1, len(items) - 1)
        elif k == ord('m'):
            s = ask(stdscr, f'{items[cur]} のメモ（例: 3巻まで / S2まで）', note.get(cur, ''))
            if s: note[cur] = s
            if cur not in state: state[cur] = '~'
        elif k == ord('a'):
            state = {i: 'x' for i in range(len(items))} if len(state) < len(items) else {}
        elif k in (10, 13, curses.KEY_ENTER):
            with open(out, 'w', encoding='utf-8') as f:
                for i in sorted(state): f.write(f'{items[i]}\t{state[i]}\t{note.get(i, "")}\n')
            return out, len(state)
        elif k == ord('q'): return None, 0

if __name__ == '__main__':
    if len(sys.argv) != 2:
        print(__doc__); sys.exit(1)
    out, n = curses.wrapper(main, sys.argv[1])
    print(f'{n} 件を {out} に保存' if out else '保存せず終了')
