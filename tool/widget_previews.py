# Regenerates the widget-picker previews (android/app/src/main/res/drawable-nodpi/widget_preview_*.png).
# Usage (Chrome installed, online for the fonts):
#   python tool/widget_previews.py build/previews
#   then for each printed "name w h":
#   chrome --headless=new --hide-scrollbars --default-background-color=00000000 --force-device-scale-factor=3
#          --virtual-time-budget=8000 --window-size=w,h --screenshot=widget_preview_name.png build/previews/name.html
# Sizes and colours follow res/layout/widget_*.xml and Widgets.kt.
import pathlib, sys

out = pathlib.Path(sys.argv[1])
FIELD, ALT, BRIGHT, INK = '#2F2458', '#3A2D6B', '#CBBCFF', '#1D1030'

head = """<!doctype html><html><head><meta charset="utf-8">
<link rel="stylesheet" href="https://fonts.googleapis.com/css2?family=Roboto:wght@700;900&display=block">
<link rel="stylesheet" href="https://unpkg.com/@phosphor-icons/web@2.1.1/src/regular/style.css">
<style>html,body{margin:0;background:transparent;font:700 14px/1.2 Roboto;color:#F6F0FF}
div{box-sizing:border-box;white-space:nowrap}
.t{position:relative;overflow:hidden;border-radius:28px}
.f{position:absolute;inset:0 auto 0 0;background:#4B3B8C}
.c{position:relative;height:100%;display:flex;flex-direction:column;justify-content:space-between}
.r{display:flex;align-items:center;gap:8px}
.s{justify-content:space-between}
.b{font-weight:900;line-height:1;letter-spacing:-.035em;color:#D9CEFF}
.h{display:flex;align-items:center;justify-content:center;flex:none;width:48px;height:48px;border-radius:24px;font-size:24px}
</style></head><body>"""


def tile(w, h, pct, body, pad='16px', ground=FIELD, r=28, extra=''):
    ink = f'color:{INK};' if ground == BRIGHT else ''
    return (f'<div class="t" style="width:{w};height:{h};background:{ground};border-radius:{r}px;{ink}{extra}">'
            f'<div class="f" style="width:{pct}%"></div><div class="c" style="padding:{pad}">{body}</div></div>')


def name(icon, text, size=15, glyph=20):
    return f'<div class="r" style="font-size:{size}px"><i class="ph ph-{icon}" style="font-size:{glyph}px"></i>{text}</div>'


def big(text, size, past=False):
    return f'<div class="b" style="font-size:{size}px{";color:" + INK if past else ""}">{text}</div>'


def hand(past=False):
    a, b = (INK, BRIGHT) if past else (BRIGHT, INK)
    return f'<div class="h" style="background:{a};color:{b}"><i class="ph ph-hand-palm"></i></div>'


def row(icon, text, time, status, pct, ground):
    past = ground == BRIGHT
    left = f'<div style="display:grid;gap:6px">{name(icon, text)}{big(time, 36, past)}<div>{status}</div></div>'
    return tile('100%', 'auto', pct, f'<div class="r s" style="height:100%">{left}{hand(past)}</div>', '0 14px', ground, 22, 'flex:1')


pages = {
    'ring': (160, 160, tile('160px', '160px', 69, name('cookie', 'Sugar') + big('1d 9h', 44) + '<div>15h 00m to go</div>')),
    'streak': (160, 160, tile('160px', '160px', 0, name('cigarette', 'Smoking')
               + f'<div class="r" style="align-items:flex-end">{big("6", 68, True)}<div style="font-size:15px;padding-bottom:7px">in a<br>row</div></div>'
               + '<div>9h 00m past best</div>', ground=BRIGHT)),
    'quick': (344, 160, tile('344px', '160px', 69, f'<div class="r s">{name("cookie", "Sugar", 17, 22)}{hand()}</div>'
              + big('1d 9h', 52) + '<div class="r s"><span>15h 00m to a new best</span><span>Best 2d 0h</span></div>', '14px 14px 18px 20px')),
    'list': (344, 372, '<div style="width:344px;height:372px;padding:6px;border-radius:28px;background:#120B1E;display:flex;flex-direction:column;gap:4px">'
             f'<div class="r s" style="padding:10px 14px 4px;font-size:15px"><span>Bad habits</span><span style="color:{BRIGHT}">1 of 3 past best</span></div>'
             + row('cookie', 'Sugar', '1d 9h', '15h 00m to go', 69, FIELD)
             + row('device-mobile', 'Phone in bed', '9h 14m', '12h 46m to go', 42, ALT)
             + row('cigarette', 'Smoking', '5d 3h', '9h 00m past best', 0, BRIGHT) + '</div>'),
}

out.mkdir(parents=True, exist_ok=True)
for k, (w, h, body) in pages.items():
    (out / f'{k}.html').write_text(head + body + '</body></html>', encoding='utf-8')
    print(k, w, h)
