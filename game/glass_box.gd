extends StyleBox
## Cam gorunumlu bolum kutusu: yari saydam zemin, ince acik kenar, yuvarlak
## kose ve ustten asagi solan hafif parilti. Arka plan bulaniklastirilmaz
## (telefonda pahali); parilti tek bir renkli cokgendir.

const RADIUS := 18
const SHEEN_H := 64.0
const SHEEN := Color(0.75, 0.87, 1.0, 0.09)
const ARC := 6

var _flat := StyleBoxFlat.new()


func _init() -> void:
	_flat.bg_color = Color(0.13, 0.18, 0.27, 0.55)
	_flat.border_color = Color(0.72, 0.84, 1.0, 0.2)
	_flat.set_border_width_all(2)
	_flat.set_corner_radius_all(RADIUS)
	content_margin_left = 12
	content_margin_right = 12
	content_margin_top = 12
	content_margin_bottom = 14


func _draw(ci: RID, rect: Rect2) -> void:
	_flat.draw(ci, rect)
	var r := rect.grow(-2.0)
	var rad := minf(RADIUS - 2.0, minf(r.size.x, r.size.y) * 0.5)
	var h := minf(SHEEN_H, r.size.y - rad)
	if rad <= 0.0 or h <= rad:
		return
	# Renk yalniz y'ye dogrusal bagli: ucgenleme nasil olursa olsun gecis duzgun.
	var pts := PackedVector2Array()
	for i in ARC + 1:
		var a := PI + PI * 0.5 * i / ARC
		pts.append(r.position + Vector2(rad + cos(a) * rad, rad + sin(a) * rad))
	for i in ARC + 1:
		var a := PI * 1.5 + PI * 0.5 * i / ARC
		pts.append(Vector2(r.end.x - rad + cos(a) * rad, r.position.y + rad + sin(a) * rad))
	pts.append(Vector2(r.end.x, r.position.y + h))
	pts.append(Vector2(r.position.x, r.position.y + h))
	var cols := PackedColorArray()
	for p in pts:
		cols.append(Color(SHEEN, SHEEN.a * (1.0 - (p.y - r.position.y) / h)))
	RenderingServer.canvas_item_add_polygon(ci, pts, cols)
