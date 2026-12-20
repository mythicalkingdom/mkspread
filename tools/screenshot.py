#!/usr/bin/env python3
"""Screenshots of mkspread for the README: runs the program in a pty, sends keys, and draws
the screen (text and the cyan highlight) into a PNG with the DejaVu Sans Mono font.

usage: tools/screenshot.py        (writes docs/images/*.png; needs Pillow and a built build/mkspreadt)
"""
import os, sys, tempfile, shutil
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', 'tests'))
from term import Session
from PIL import Image, ImageDraw, ImageFont

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), '..')
BIN = os.path.join(ROOT, 'build', 'mkspreadt')
FONT = '/usr/share/fonts/truetype/dejavu/DejaVuSansMono.ttf'
BG, FG, CYAN, DARK = (0, 0, 0), (222, 222, 222), (0, 170, 170), (0, 0, 0)


def draw(screen, path, scale=1.0):
    size = int(18 * scale)
    font = ImageFont.truetype(FONT, size)
    cw = round(font.getlength('M'))
    ch = int(size * 1.25)
    rows, cols = screen.rows, screen.cols
    img = Image.new('RGB', (cols * cw + 16, rows * ch + 16), BG)
    d = ImageDraw.Draw(img)
    for y in range(rows):
        for x in range(cols):
            c = screen.ch[y][x]
            hi = screen.at[y][x]
            px, py = 8 + x * cw, 8 + y * ch
            if hi:
                d.rectangle([px, py, px + cw - 1, py + ch - 1], fill=CYAN)
            if c != ' ':
                d.text((px, py), c, font=font, fill=DARK if hi else FG)
    img.save(path)


def scene(name, args, keys):
    state = tempfile.mkdtemp(prefix='mkspread_shot_')
    os.environ['XDG_STATE_HOME'] = state
    os.environ['XDG_CONFIG_HOME'] = state
    s = Session([BIN] + args, 25, 80)
    for k in keys:
        s.send(k, 0.4)
    out = os.path.join(ROOT, 'docs', 'images', name + '.png')
    draw(s.screen, out)
    s.send('\x1b\x1b\x1b\x1b', 0.2)
    s.send('/qy', 0.3)
    s.close()
    shutil.rmtree(state, ignore_errors=True)
    print('wrote', out)


if __name__ == '__main__':
    os.makedirs(os.path.join(ROOT, 'docs', 'images'), exist_ok=True)
    scene('worksheet', ['--demo'], ['\x1b[B\x1b[B'])
    scene('menu', ['--demo'], ['/', 'r', 'f'])
    scene('help', [], ['\x1bOP', '\x1bOP'])
