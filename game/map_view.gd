class_name MapView
extends Control
## [3] Delta-v haritasi (docs/09 §4, docs/05 B4/B6). Yalnizca CIZER ve dokunusu
## bildirir; durum main.gd'den gelir (set_state). Simulasyona dokunmaz.
##
## Dugumler: Dunya (yuzey, tedarikci), oyuncunun istasyonu (alcak yorunge),
## Ay (tedarikci), C-tipi asteroit adaylari (docs/10; "kind": "nea") ve
## gemiler ("kind": "ship"; istasyonun yaninda ya da hattin uzerinde).
## Hatlar Δv ve yolculuk suresiyle etiketlenir.

signal node_tapped(id: String)

const C_BG := Color(0.012, 0.02, 0.04)
const C_TEXT := Color(0.91, 0.93, 0.96)
const C_DIM := Color(0.62, 0.68, 0.76)
const C_ACCENT := Color(1.0, 0.48, 0.1)
const C_OK := Color(0.5, 0.89, 0.66)
const C_LOCKED := Color(0.62, 0.68, 0.76, 0.35)
const FONT_NODE := 30
const FONT_EDGE := 24
## Dokunma payi: parmak kucuk dugumu de rahat secebilsin.
const TOUCH_PAD := 40.0
## Asteroit adaylarinin yeri (ekran orani): sag ustte, hiz dugmelerinin solunda.
const NEA_POS := [Vector2(0.7, 0.13), Vector2(0.79, 0.285), Vector2(0.79, 0.42)]

## id -> { label, sub, state }   state: "open" | "window" | "locked" | "home"
var _nodes: Dictionary = {}
## [{ a, b, label, state }]
var _edges: Array = []
var selected := ""
var _stars: PackedVector2Array = PackedVector2Array()


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	# Yildizlar yalnizca suslemedir: sabit tohumla, her acilista ayni.
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	for i in 140:
		_stars.append(Vector2(rng.randf(), rng.randf()))
	resized.connect(queue_redraw)


func set_state(nodes: Dictionary, edges: Array, sel: String) -> void:
	_nodes = nodes
	_edges = edges
	selected = sel
	queue_redraw()


## Dugumun ekran konumu ve yaricapi. Yerlesim dikey telefon ekranina gore:
## Dunya altta, istasyon onun yorungesinde, Ay yukarida.
func node_rect(id: String) -> Array:
	var w := size.x
	var h := size.y
	var earth := Vector2(w * 0.5, h * 0.66)
	var r_earth := w * 0.2
	var n: Dictionary = _nodes.get(id, {})
	match String(n.get("kind", "")):
		"nea":
			var slot := clampi(int(n.get("slot", 0)), 0, NEA_POS.size() - 1)
			var f: Vector2 = NEA_POS[slot]
			return [Vector2(w * f.x, h * f.y), w * 0.032]
		"ship":
			return [_ship_pos(n), w * 0.016]
	match id:
		"earth":
			return [earth, r_earth]
		"station":
			var ring := r_earth * 1.45
			return [earth + Vector2(cos(-1.05), sin(-1.05)) * ring, w * 0.035]
		"moon":
			# Sol ustteki istasyon panelinin altinda kalmasin.
			return [Vector2(w * 0.36, h * 0.31), w * 0.075]
	return [Vector2(w * 0.8, h * 0.2), w * 0.05]


## Gemi: yoldaysa iki dugum arasinda (t), duraktaysa dugumun solunda sirayla.
func _ship_pos(n: Dictionary) -> Vector2:
	var a: Array = node_rect(String(n.get("at", "station")))
	if n.has("to"):
		var b: Array = node_rect(String(n["to"]))
		var dir: Vector2 = (b[0] - a[0]).normalized()
		return (a[0] as Vector2).lerp(b[0], float(n.get("t", 0.0))) + Vector2(dir.y, -dir.x) * 22.0
	var slot := int(n.get("slot", 0))
	return (a[0] as Vector2) + Vector2(-(float(a[1]) + 34.0 + slot * 44.0), 0.0)


func _draw() -> void:
	var w := size.x
	var h := size.y
	draw_rect(Rect2(Vector2.ZERO, size), C_BG)
	for s in _stars:
		draw_circle(Vector2(s.x * w, s.y * h), 1.6, Color(0.75, 0.8, 1.0, 0.55))
	var font := get_theme_default_font()

	# Alcak yorunge halkasi
	var e: Array = node_rect("earth")
	draw_arc(e[0], float(e[1]) * 1.45, 0.0, TAU, 96, Color(0.45, 0.7, 1.0, 0.25), 2.0, true)

	for edge in _edges:
		_draw_edge(font, edge)
	for id in _nodes.keys():
		if String(_nodes[id].get("kind", "")) != "ship":
			_draw_node(font, String(id))
	for id in _nodes.keys():
		if String(_nodes[id].get("kind", "")) == "ship":
			_draw_ship(font, String(id))


func _draw_edge(font: Font, edge: Dictionary) -> void:
	var a: Array = node_rect(String(edge["a"]))
	var b: Array = node_rect(String(edge["b"]))
	var dir: Vector2 = (b[0] - a[0]).normalized()
	var p0: Vector2 = a[0] + dir * (float(a[1]) + 10.0)
	var p1: Vector2 = b[0] - dir * (float(b[1]) + 10.0)
	var state := String(edge["state"])
	var col := C_OK if state == "open" else (C_ACCENT if state == "window" else C_LOCKED)
	if state == "open" or state == "home":
		draw_line(p0, p1, col, 4.0, true)
	else:
		draw_dashed_line(p0, p1, col, 4.0, 16.0, true)
	# Etiket hattin ortasinda, hep SOL yaninda (sag yanda istasyonun adi durur);
	# metin hatta degmesin diye sonu orta noktaya hizalanir.
	var perp := Vector2(-dir.y, dir.x)
	if perp.x > 0.0:
		perp = -perp
	var mid := (p0 + p1) * 0.5 + perp * 18.0
	var text := String(edge["label"])
	if text == "":
		return
	var tw := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_EDGE).x
	draw_string(font, mid + Vector2(-tw, 8.0), text, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_EDGE,
		C_DIM if state != "window" else C_ACCENT)


func _draw_node(font: Font, id: String) -> void:
	var n: Dictionary = _nodes[id]
	var r: Array = node_rect(id)
	var c: Vector2 = r[0]
	var rad := float(r[1])
	match id:
		"earth":
			draw_circle(c, rad, Color(0.06, 0.2, 0.42))
			draw_circle(c + Vector2(-rad * 0.3, -rad * 0.2), rad * 0.35, Color(0.12, 0.3, 0.16))
			draw_circle(c + Vector2(rad * 0.35, rad * 0.25), rad * 0.25, Color(0.14, 0.32, 0.18))
			draw_arc(c, rad, 0.0, TAU, 96, Color(0.5, 0.75, 1.0, 0.6), 3.0, true)
		"station":
			var pts := PackedVector2Array([c + Vector2(0, -rad), c + Vector2(rad, 0),
				c + Vector2(0, rad), c + Vector2(-rad, 0)])
			draw_colored_polygon(pts, C_ACCENT)
		_ when String(n.get("kind", "")) == "nea":
			_draw_rock(c, rad, String(n["state"]))
		"moon":
			var dim := String(n["state"]) == "locked"
			draw_circle(c, rad, Color(0.55, 0.56, 0.58) if not dim else Color(0.3, 0.31, 0.33))
			draw_circle(c + Vector2(-rad * 0.3, -rad * 0.25), rad * 0.2, Color(0.42, 0.43, 0.45))
			draw_circle(c + Vector2(rad * 0.35, rad * 0.3), rad * 0.15, Color(0.45, 0.46, 0.48))
		_:
			draw_circle(c, rad, Color(0.5, 0.5, 0.5))
	if id == selected:
		draw_arc(c, rad + 12.0, 0.0, TAU, 64, C_ACCENT, 3.0, true)

	# Ad ve alt satir: dugumun altinda; Dunya'da icinde; istasyonda saginda
	# (Dunya'ya cok yakin, alti hat etiketine ve Dunya'ya carpar).
	var label := String(n["label"])
	var sub := String(n.get("sub", ""))
	var col := C_OK if String(n["state"]) == "open" else (C_ACCENT if String(n["state"]) == "window" else C_DIM)
	if id == "station":
		var at := Vector2(c.x + rad + 16.0, c.y + 4.0)
		draw_string(font, at, label, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_NODE, C_TEXT)
		if sub != "":
			draw_string(font, at + Vector2(0, 32.0), sub, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_EDGE, C_DIM)
		return
	var y := c.y + rad + 40.0 if id != "earth" else c.y + 10.0
	_centered(font, label, Vector2(c.x, y), FONT_NODE, C_TEXT)
	if sub != "":
		_centered(font, sub, Vector2(c.x, y + 34.0), FONT_EDGE, col)


## Duzensiz kahverengi kaya; istasyon kuruluysa ustunde turuncu bir elmas.
func _draw_rock(c: Vector2, rad: float, state: String) -> void:
	var pts := PackedVector2Array()
	var bumps := [1.0, 0.82, 0.95, 0.74, 1.05, 0.86, 0.98, 0.78, 0.92]
	for i in bumps.size():
		var a := TAU * i / bumps.size()
		pts.append(c + Vector2(cos(a), sin(a)) * rad * float(bumps[i]))
	var dim := state == "locked"
	draw_colored_polygon(pts, Color(0.36, 0.29, 0.22) if not dim else Color(0.26, 0.22, 0.18))
	draw_circle(c + Vector2(-rad * 0.25, -rad * 0.2), rad * 0.18, Color(0.27, 0.22, 0.17))
	draw_circle(c + Vector2(rad * 0.3, rad * 0.25), rad * 0.13, Color(0.29, 0.24, 0.18))
	if state == "home":
		var d := rad * 0.45
		draw_colored_polygon(PackedVector2Array([c + Vector2(0, -d), c + Vector2(d, 0),
			c + Vector2(0, d), c + Vector2(-d, 0)]), C_ACCENT)


## Gemi: kucuk ucgen, yoldaysa gidis yonune bakar. Adi yalnizca seciliyken.
func _draw_ship(font: Font, id: String) -> void:
	var n: Dictionary = _nodes[id]
	var r: Array = node_rect(id)
	var c: Vector2 = r[0]
	var rad := float(r[1])
	var dir := Vector2.UP
	if n.has("to"):
		var a: Array = node_rect(String(n["at"]))
		var b: Array = node_rect(String(n["to"]))
		dir = ((b[0] as Vector2) - (a[0] as Vector2)).normalized()
	var side := Vector2(-dir.y, dir.x)
	var pts := PackedVector2Array([c + dir * rad * 1.4, c - dir * rad + side * rad, c - dir * rad - side * rad])
	draw_colored_polygon(pts, C_TEXT if id != selected else C_ACCENT)
	if id == selected:
		draw_arc(c, rad + 12.0, 0.0, TAU, 48, C_ACCENT, 3.0, true)
		var label := String(n["label"])
		var tw := font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_EDGE).x
		draw_string(font, c + Vector2(-tw * 0.5, -rad - 22.0), label, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_EDGE, C_ACCENT)


func _centered(font: Font, text: String, at: Vector2, font_size: int, col: Color) -> void:
	var tw := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	draw_string(font, Vector2(at.x - tw * 0.5, at.y), text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, col)


## Dokunulan dugum: en yakin, payi icinde olan. Hicbiri degilse "".
func node_at(p: Vector2) -> String:
	var best := ""
	var best_d := INF
	for id in _nodes.keys():
		var r: Array = node_rect(String(id))
		var d: float = p.distance_to(r[0])
		if d <= float(r[1]) + TOUCH_PAD and d < best_d:
			best = String(id)
			best_d = d
	return best


## Yalnizca fare dugmesi dinlenir: dokunmatik ekranda Godot dokunusu fareye de
## cevirir (emulate_mouse_from_touch); ikisini birden dinlemek cift tetikler.
func _gui_input(event: InputEvent) -> void:
	var mb := event as InputEventMouseButton
	if mb == null or not mb.pressed or mb.button_index != MOUSE_BUTTON_LEFT:
		return
	accept_event()
	var id := node_at(mb.position)
	if id != "":
		node_tapped.emit(id)
