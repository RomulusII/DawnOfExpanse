extends Control
## Bilim agaci tuvali: kartlar (Button) mutlak konumda cocuklardir; on kosul
## baglarini kartlarin ARKASINA egri cizgi olarak cizer (docs/14 §4).
##
## edges: [{ "from": Control, "to": Control, "color": Color, "width": float }].
## Cizgi on kosulun sag kenarindan bagimli kartin sol kenarina gider.

var edges: Array = []
## Girintili liste (dar ekran): arastirma id -> ustundeki kart. Bos degilse
## cizgi ust kartin sol altindan iner, dirsekle bagimli karta girer.
var list_parent: Dictionary = {}


func _draw() -> void:
	for e in edges:
		var a: Control = e["from"]
		var b: Control = e["to"]
		var p0 := a.position + Vector2(a.size.x, a.size.y * 0.5)
		var p1 := b.position + Vector2(0, b.size.y * 0.5)
		if not list_parent.is_empty():
			var x := a.position.x + 12.0
			var y := b.position.y + b.size.y * 0.5
			draw_polyline(PackedVector2Array([Vector2(x, a.position.y + a.size.y), Vector2(x, y), Vector2(b.position.x, y)]),
				e["color"], e["width"])
			continue
		var bend := maxf((p1.x - p0.x) * 0.5, 24.0)
		var c0 := p0 + Vector2(bend, 0)
		var c1 := p1 - Vector2(bend, 0)
		var pts := PackedVector2Array()
		for i in 25:
			var t := i / 24.0
			var u := 1.0 - t
			pts.append(p0 * u * u * u + c0 * 3.0 * u * u * t + c1 * 3.0 * u * t * t + p1 * t * t * t)
		var col: Color = e["color"]
		var w: float = e["width"]
		draw_polyline(pts, col, w, true)
		# Ok ucu: bagimli kartin kenarinda kucuk bir uc.
		var s := w * 3.0 + 4.0
		draw_colored_polygon(PackedVector2Array([p1, p1 + Vector2(-s, -s * 0.6), p1 + Vector2(-s, s * 0.6)]), col)
