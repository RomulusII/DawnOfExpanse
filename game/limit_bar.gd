extends Control
## Doluluk cubugu: her kaynak alt alta bir serit (her serit kendi kapasitesine
## gore tam genislik), ustlerinde ORTAK dikey sinir cizgileri: alis (turuncu;
## altina dusunce siparis), istenirse "madenden iste" (mavi) ve satis (yesil;
## ustu satilir). Degerler kapasitenin yuzdesi: alis <= satis ve alis <= iste
## (iste 0 = kapali). Iste satisin ustune cikabilir: madenden gelenin fazlasi
## satilir. Satis min_sell'in altina inmez. Birakinca limits_changed yayilir.

signal limits_changed(buy: int, sell: int, req: int)

const C_BG := Color(1, 1, 1, 0.08)
const C_FILL := Color(0.55, 0.62, 0.72)
const C_INCOMING := Color(0.55, 0.62, 0.72, 0.35)
const C_BUY := Color(1.0, 0.62, 0.25)
const C_SELL := Color(0.35, 0.85, 0.5)
const C_REQ := Color(0.4, 0.75, 1.0)
const GRAB := 44.0                    ## bu yaricaptaki cizgi atlamadan tutulur (px)
const ROW_H := 12.0
const ROW_GAP := 5.0
const PAD := 16.0                     ## ust ve altta tutamak payi (dokunma alani)

var rows: Array = []                  ## [[cap, amount, incoming], ...]
var buy := 0                          ## yuzde
var sell := 100                       ## yuzde
var min_sell := 0                     ## satis cizgisinin inebilecegi en alt yuzde
var buy_on := true                    ## kapaliyken cizgi soluk
var sell_on := true
var req := 0                          ## yuzde; 0 = kapali
var show_req := false                 ## Safak: "madenden iste" cizgisi
var show_buy := true                  ## false: satin alinamayan malzeme
var show_sell := true                 ## false: satis cizgisi yok (asteroit istasyonu)
var dragging := ""                    ## "", "buy", "req", "sell"


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	set_meta("own_drag", true)    # DragScroll bu cubukta listeyi kaydirmaz
	mouse_default_cursor_shape = Control.CURSOR_HSIZE
	_fit()


func _fit() -> void:
	var n := maxi(rows.size(), 1)
	custom_minimum_size = Vector2(0, PAD * 2 + n * ROW_H + (n - 1) * ROW_GAP)


## Surukleme yokken disaridan gelen degerler. r: [[cap, amount, incoming], ...];
## b, s: yuzde.
func set_values(r: Array, b: int, s: int, b_on: bool, s_on: bool, q := 0) -> void:
	rows = r
	buy_on = b_on
	sell_on = s_on
	if dragging == "":
		buy = b
		sell = s
		req = q
	_fit()
	queue_redraw()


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
	if show_buy:
		_draw_line_at(_x_of(buy), C_BUY if buy_on else Color(C_BUY, 0.35), true)
	if show_req:
		var c := C_REQ if req > 0 else Color(C_REQ, 0.35)
		var x := _x_of(req)
		draw_line(Vector2(x, 4), Vector2(x, size.y - 4), c, 3.0)
		draw_circle(Vector2(x, size.y * 0.5), 7.0, c)
	if show_sell:
		_draw_line_at(_x_of(sell), C_SELL if sell_on else Color(C_SELL, 0.35), false)


## Dikey cizgi ve tutamak: alis ustte, satis altta ucgen (ust uste binse de secilsin).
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
		# Ust uste binmisse tutamagin yerine gore: alis ustte, iste ortada, satis altta.
		var tied: Array = _lines().filter(func(e: Array) -> bool:
			return absf(p.x - _x_of(int(e[1]))) < near + 2.0)
		if tied.is_empty():
			return
		dragging = tied[clampi(int(p.y / maxf(size.y, 1.0) * tied.size()), 0, tied.size() - 1)][0]
		if near > GRAB:
			_move_to(p.x)
		accept_event()


## Gorunen cizgiler, yukaridan asagi: [ad, yuzde].
func _lines() -> Array:
	var out: Array = []
	if show_buy:
		out.append(["buy", buy])
	if show_req:
		out.append(["req", req])
	if show_sell:
		out.append(["sell", sell])
	return out


func _input(event: InputEvent) -> void:
	if dragging == "":
		return
	if event is InputEventMouseMotion:
		_move_to((make_input_local(event) as InputEventMouseMotion).position.x)
		get_viewport().set_input_as_handled()
	elif (event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and not event.pressed) \
			or (event is InputEventScreenTouch and not event.pressed):
		# Alis cizgisinin altinda birakilan "iste" kapanir.
		if dragging == "req" and req < buy:
			req = 0
		dragging = ""
		queue_redraw()
		limits_changed.emit(buy, sell, req)
		get_viewport().set_input_as_handled()
	elif event is InputEventScreenDrag or event is InputEventScreenTouch:
		# Kaydirma kutusu surukleme sirasinda listeyi kaydirmasin.
		get_viewport().set_input_as_handled()


func _move_to(x: float) -> void:
	var v := _value_at(x)
	match dragging:
		"buy":
			buy = mini(v, sell) if show_sell else v
			if show_req and req > 0:
				buy = mini(buy, req)
		"req":
			req = v
		_:
			sell = maxi(maxi(v, buy), min_sell)
	queue_redraw()
