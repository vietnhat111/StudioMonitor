import cairocffi as cairo, math, sys
W, H, K = 660, 420, 2
surf = cairo.ImageSurface(cairo.FORMAT_ARGB32, W * K, H * K)
c = cairo.Context(surf); c.scale(K, K)
g = cairo.LinearGradient(0, 0, 0, H)
g.add_color_stop_rgb(0, 0.965, 0.97, 0.99); g.add_color_stop_rgb(1, 0.90, 0.92, 0.97)
c.set_source(g); c.paint()
# vệt màu nhẹ
rg = cairo.RadialGradient(W * 0.5, -40, 0, W * 0.5, -40, 420)
rg.add_color_stop_rgba(0, 0.49, 0.42, 0.97, 0.16); rg.add_color_stop_rgba(1, 0.49, 0.42, 0.97, 0)
c.set_source(rg); c.paint()

def text(s, size, y, weight=cairo.FONT_WEIGHT_BOLD, rgba=(0.1, 0.12, 0.2, 1)):
    c.select_font_face("Inter", cairo.FONT_SLANT_NORMAL, weight)
    c.set_font_size(size)
    ext = c.text_extents(s)
    c.move_to((W - ext[4]) / 2, y)
    c.set_source_rgba(*rgba); c.show_text(s)

text("Studio Monitor", 26, 62)
text("Kéo biểu tượng vào thư mục Applications để cài đặt", 13.5, 88, cairo.FONT_WEIGHT_NORMAL, (0.35, 0.38, 0.48, 1))

# mũi tên gradient từ icon app (165,215) tới Applications (495,215)
y = 215; x0, x1 = 250, 410
ag = cairo.LinearGradient(x0, 0, x1, 0)
ag.add_color_stop_rgb(0, 0.21, 0.88, 0.96); ag.add_color_stop_rgb(0.5, 0.49, 0.42, 0.97); ag.add_color_stop_rgb(1, 0.96, 0.45, 0.71)
c.set_source(ag)
c.set_line_width(6); c.set_line_cap(cairo.LINE_CAP_ROUND)
c.move_to(x0, y); c.line_to(x1 - 14, y); c.stroke()
c.move_to(x1 + 4, y); c.line_to(x1 - 20, y - 16); c.line_to(x1 - 20, y + 16); c.close_path(); c.fill()
# chấm dẫn
for i, x in enumerate(range(int(x0) - 34, int(x0) - 8, 12)):
    c.set_source_rgba(0.21, 0.88, 0.96, 0.25 + 0.2 * i)
    c.arc(x, y, 3, 0, 2 * math.pi); c.fill()

text("Lần sau app tự cập nhật — không cần làm lại bước này.", 11.5, H - 34, cairo.FONT_WEIGHT_NORMAL, (0.45, 0.48, 0.58, 1))
surf.write_to_png(sys.argv[1])
