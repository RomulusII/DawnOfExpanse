extends Control
## Doluluk cubugu: her kaynak alt alta bir serit (her serit kendi kapasitesine
## gore tam genislik), ustlerinde ORTAK dikey sinir cizgileri. Yalniz ACIK
## kuralin cizgisi gorunur ve suruklenir:
##   buy  alt sinir: Safak'ta "Dunya'dan satin al" (turuncu), madende
##        "Safak'tan iste" (mavi); altina inince istenir. Kapali = 0.
##   req  Safak'ta "Madenlerden iste" (mavi, yuvarlak tutamak). Kapali = 0.
##   sell ust sinir: Safak'ta "Dunya'ya sat" (yesil), madende "Safak'a gonder"
##        (mor); ustu gider. Kapali = 100.
## Kural dugmeyle acilir ve kapanir (main._logi_toggle); surukleme cizgiyi
## kapatmaz (alt >= 1, ust <= 99). Degerler kapasitenin yuzdesi: alt <= ust ve
## alt <= iste. Iste ustun de ustune cikabilir: madenden gelenin fazlasi
## satilir. Birakinca limits_changed yayilir.

signal limits_changed(buy: int, sell: int, req: int)

const C_BG := Color(1, 1, 1, 0.08)
const C_FILL := Color(0.55, 0.62, 0.72)
const C_INCOMING := Color(0.55, 0.62, 0.72, 0.35)
const C_BUY := Color(1.0, 0.62, 0.25)     ## Dunya'dan satin al
const C_SELL := Color(0.35, 0.85, 0.5)    ## Dunya'ya sat
const C_REQ := Color(0.4, 0.75, 1.0)      ## baska usten iste
const C_SEND := Color(0.84, 0.62, 1.0)    ## baska usse gonder
const GRAB := 44.0                    ## bu yaricaptaki cizgi atlamadan tutulur (px)
const ROW_H := 12.0
const ROW_GAP := 5.0
const PAD := 16.0                     ## ust ve altta tutamak payi (dokunma alani)
const LINES: Array[String] = ["buy", "req", "sell"]

var rows: Array = []                  ## [[cap, amount, incoming], ...]
var buy := 0                          ## yuzde; 0 = kapali
var sell := 100                       ## yuzde; 100 = kapali
var min_sell := 0                     ## satis cizgisinin inebilecegi en alt yuzde
var req := 0                          ## yuzde; 0 = kapali
var show_req := false                 ## Safak: "madenlerden iste" kurali var
var show_buy := true                  ## false: satin alinamayan malzeme
var show_sell := true                 ## false: ust sinir kurali yok
var c_lo := C_BUY                     ## alt sinir cizgisinin rengi
var c_hi := C_SELL                    ## ust sinir cizgisinin rengi
var dragging := ""                    ## "", "buy", "req", "sell"


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	_fit()


func _fit() -> void:
	var n := maxi(rows.size(), 1)
	custom_minimum_size = Vector2(0, PAD * 2 + n * ROW_H + (n - 1) * ROW_GAP)


## Surukleme yokken disaridan gelen degerler. r: [[cap, amount, incoming], ...];
## b, s, q: yuzde.
func set_values(r: Array, b: int, s: int, q := 0) -> void:
	rows = r
	if dragging == "":
		buy = b
		sell = s
		req = q
	# Cizgisi olmayan cubuk listeyi kaydirmaya engel olmaz (DragScroll).
	var any := not _lines().is_empty()
	if any != has_meta("own_drag"):
		if any:
			set_meta("own_drag", true)
		else:
			remove_meta("own_drag")
		mouse_default_cursor_shape = Control.CURSOR_HSIZE if any else Control.CURSOR_ARROW
	_fit()
	queue_redraw()


## Bu cubukta bu kural var mi (dugmesi gosterilir mi)?
func has_line(line: String) -> bool:
	match line:
		"buy":
			return show_buy
		"req":
			return show_req
	return show_sell


## Kural acik mi (cizgisi gorunur mu)?
func is_on(line: String) -> bool:
	if not has_line(line):
		return false
	match line:
		"buy":
			return buy > 0
		"req":
			return req > 0
	return sell < 100


func value_of(line: String) -> int:
	match line:
		"buy":
			return buy
		"req":
			return req
	return sell


func color_of(line: String) -> Color:
	match line:
		"buy":
			return c_lo
		"req":
			return C_REQ
	return c_hi


## Yuzdenin x'i.
func _x_of(pct: int) -> float:
	return clampf(pct / 100.0, 0.0, 1.0) * size.x


## Bir seritte miktarin x'i (kendi kapasitesine gore).
func _x_amount(v: int, cap: int) -> float:
	return clampf(float(v) / maxi(cap, 1), 0.0, 1.0) * size.x


func _value_at(x: float) -> int:
	return clampi(roundi(x / maxf(size.x, 1.0) * 100.0), 0, 100)


func _draw() -> void:
	for i in rows.size():
		var e: Array = rows[i]
		var cap := int(e[0])
		var y := PAD + i * (ROW_H + ROW_GAP)
		draw_rect(Rect2(0, y, size.x if cap > 0 else 0.0, ROW_H), C_BG)
		var a := _x_amount(int(e[1]), cap)
		draw_rect(Rect2(0, y, a, ROW_H), C_FILL)
		var inc_end := _x_amount(int(e[1]) + int(e[2]), cap)
		if inc_end > a:
			draw_rect(Rect2(a, y, inc_end - a, ROW_H), C_INCOMING)
	if is_on("buy"):
		_draw_line_at(_x_of(buy), c_lo, true)
	if is_on("req"):
		var x := _x_of(req)
		draw_line(Vector2(x, 4), Vector2(x, size.y - 4), C_REQ, 3.0)
		draw_circle(Vector2(x, size.y * 0.5), 7.0, C_REQ)
	if is_on("sell"):
		_draw_line_at(_x_of(sell), c_hi, false)


## Dikey cizgi ve tutamak: alt sinir ustte, ust sinir altta ucgen (ust uste
## binse de secilsin).
func _draw_line_at(x: float, c: Color, top: bool) -> void:
	draw_line(Vector2(x, 4), Vector2(x, size.y - 4), c, 3.0)
	var y := 0.0 if top else size.y
	var d := 10.0 if top else -10.0
	draw_colored_polygon(PackedVector2Array([Vector2(x - 9, y), Vector2(x + 9, y), Vector2(x, y + d)]), c)


## Basis cubugun herhangi bir yerinde olabilir: en yakin cizgi tutulur (uzaksa
## oraya atlar). Surukleme _input ile izlenir: parmak/fare cubuktan cikinca ya
## da kaydirma kutusu hareketi kapmaya calisinca da birakilana kadar surer.
func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		var p: Vector2 = event.position
		var near := INF
		for e in _lines():
			near = minf(near, absf(p.x - _x_of(int(e[1]))))
		# Ust uste binmisse tutamagin yerine gore: alt ustte, iste ortada, ust altta.
		var tied: Array = _lines().filter(func(e: Array) -> bool:
			return absf(p.x - _x_of(int(e[1]))) < near + 2.0)
		if tied.is_empty():
			return
		dragging = tied[clampi(int(p.y / maxf(size.y, 1.0) * tied.size()), 0, tied.size() - 1)][0]
		if near > GRAB:
			_move_to(p.x)
		accept_event()


## Acik kurallarin cizgileri, yukaridan asagi: [ad, yuzde].
func _lines() -> Array:
	var out: Array = []
	for line in LINES:
		if is_on(line):
			out.append([line, value_of(line)])
	return out


func _input(event: InputEvent) -> void:
	if dragging == "":
		return
	if event is InputEventMouseMotion:
		_move_to((make_input_local(event) as InputEventMouseMotion).position.x)
		get_viewport().set_input_as_handled()
	elif (event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and not event.pressed) \
			or (event is InputEventScreenTouch and not event.pressed):
		dragging = ""
		queue_redraw()
		limits_changed.emit(buy, sell, req)
		get_viewport().set_input_as_handled()
	elif event is InputEventScreenDrag or event is InputEventScreenTouch:
		# Kaydirma kutusu surukleme sirasinda listeyi kaydirmasin.
		get_viewport().set_input_as_handled()


## Surukleme kurali kapatmaz: kapali degerlere (alt 0, iste 0, ust 100) inmez.
func _move_to(x: float) -> void:
	var v := _value_at(x)
	match dragging:
		"buy":
			buy = maxi(v, 1)
			if show_sell:
				buy = mini(buy, sell)
			if is_on("req"):
				buy = mini(buy, req)
		"req":
			req = maxi(v, maxi(buy if show_buy else 0, 1))
		_:
			sell = mini(maxi(maxi(v, buy if show_buy else 0), min_sell), 99)
	queue_redraw()
