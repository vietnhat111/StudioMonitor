import cairocffi as cairo, math, sys
S = 1024

def lerp(a, b, t): return a + (b - a) * t
def hexc(h): return tuple(int(h[i:i+2], 16) / 255 for i in (1, 3, 5))
STOPS = [(0.0, hexc("#36E0F5")), (0.5, hexc("#7C6CF7")), (1.0, hexc("#F472B6"))]
def grad(t):
    for (t0, c0), (t1, c1) in zip(STOPS, STOPS[1:]):
        if t <= t1:
            u = (t - t0) / (t1 - t0)
            return tuple(lerp(x, y, u) for x, y in zip(c0, c1))
    return STOPS[-1][1]

def squircle(ctx, x, y, w, h, r):
    # góc liên tục kiểu Apple (xấp xỉ bằng bezier)
    k = 0.55 * 1.28
    ctx.new_path()
    ctx.move_to(x + r, y)
    ctx.line_to(x + w - r, y)
    ctx.curve_to(x + w - r + r * k, y, x + w, y + r - r * k, x + w, y + r)
    ctx.line_to(x + w, y + h - r)
    ctx.curve_to(x + w, y + h - r + r * k, x + w - r + r * k, y + h, x + w - r, y + h)
    ctx.line_to(x + r, y + h)
    ctx.curve_to(x + r - r * k, y + h, x, y + h - r + r * k, x, y + h - r)
    ctx.line_to(x, y + r)
    ctx.curve_to(x, y + r - r * k, x + r - r * k, y, x + r, y)
    ctx.close_path()

surf = cairo.ImageSurface(cairo.FORMAT_ARGB32, S, S)
c = cairo.Context(surf)
M = 100; W = S - 2 * M; R = 190

# bóng đổ
for i in range(18, 0, -1):
    c.save()
    squircle(c, M, M + 14, W, W, R)
    c.set_source_rgba(0, 0, 0, 0.0045)
    c.set_line_width(i * 2.2)
    c.stroke()
    c.restore()

# nền
squircle(c, M, M, W, W, R)
g = cairo.LinearGradient(0, M, 0, M + W)
g.add_color_stop_rgb(0, *hexc("#22348A"))
g.add_color_stop_rgb(1, *hexc("#0A0F2E"))
c.set_source(g); c.fill_preserve()
c.save(); c.clip()
rg = cairo.RadialGradient(512, 430, 0, 512, 430, 520)
rg.add_color_stop_rgba(0, 0.45, 0.55, 1.0, 0.28)
rg.add_color_stop_rgba(1, 0.45, 0.55, 1.0, 0.0)
c.set_source(rg); c.paint()
# viền sáng mảnh phía trên
c.restore()
squircle(c, M + 2, M + 2, W - 4, W - 4, R - 2)
lg = cairo.LinearGradient(0, M, 0, M + W)
lg.add_color_stop_rgba(0, 1, 1, 1, 0.22); lg.add_color_stop_rgba(0.4, 1, 1, 1, 0.0)
c.set_source(lg); c.set_line_width(4); c.stroke()

# vòng đo
cx, cy, rad, lw = 512, 520, 268, 66
start, sweep = math.radians(135), math.radians(270)
c.set_line_cap(cairo.LINE_CAP_ROUND)
c.set_line_width(lw)
c.set_source_rgba(1, 1, 1, 0.10)
c.arc(cx, cy, rad, start, start + sweep); c.stroke()
fill = 0.74
steps = 300
c.set_line_cap(cairo.LINE_CAP_BUTT)
for i in range(steps):
    t0, t1 = i / steps * fill, (i + 1.6) / steps * fill
    c.set_source_rgb(*grad(i / steps))
    c.arc(cx, cy, rad, start + sweep * t0, start + sweep * min(t1, fill)); c.stroke()
# đầu tròn hai đầu
c.set_line_cap(cairo.LINE_CAP_ROUND)
for t, col in ((0.0, grad(0)), (fill, grad(1))):
    a = start + sweep * t
    c.set_source_rgb(*col)
    c.arc(cx + rad * math.cos(a), cy + rad * math.sin(a), lw / 2, 0, 2 * math.pi); c.fill()
# chấm phát sáng ở đầu kim
a = start + sweep * fill
ex, ey = cx + rad * math.cos(a), cy + rad * math.sin(a)
glow = cairo.RadialGradient(ex, ey, 0, ex, ey, 70)
glow.add_color_stop_rgba(0, 1, 0.75, 0.9, 0.55); glow.add_color_stop_rgba(1, 1, 0.75, 0.9, 0)
c.set_source(glow); c.arc(ex, ey, 70, 0, 2 * math.pi); c.fill()
c.set_source_rgb(1, 1, 1); c.arc(ex, ey, 15, 0, 2 * math.pi); c.fill()

# cột biểu đồ ở giữa
bars = [0.38, 0.62, 0.46, 0.85, 0.66]
bw, gap, base, hmax = 44, 22, cy + 120, 230
x0 = cx - (len(bars) * bw + (len(bars) - 1) * gap) / 2
for i, v in enumerate(bars):
    x = x0 + i * (bw + gap); h = hmax * v
    bg = cairo.LinearGradient(0, base - h, 0, base)
    bg.add_color_stop_rgba(0, 1, 1, 1, 0.98); bg.add_color_stop_rgba(1, 0.75, 0.88, 1, 0.55)
    c.set_source(bg)
    r = bw / 2
    c.new_path(); c.move_to(x, base); c.line_to(x, base - h + r)
    c.arc(x + r, base - h + r, r, math.pi, 0); c.line_to(x + bw, base); c.close_path(); c.fill()

surf.write_to_png(sys.argv[1])
