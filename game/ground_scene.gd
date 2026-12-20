## Yer istasyonu: ana menunun arka plani (2B, elle cizilir). Safak vakti bir
## firlatma rampasi, kule, roket ve kontrol binasi. Yeni oyunda roket kalkar,
## kamera onu izler, gok uzaya doner, ekran kararir ve `done` cagrilir.
## Dokunus fırlatmayi atlar.
extends Control

const ACCENT := Color(1.0, 0.48, 0.10)
const IGNITE := 1.6        ## ateslemeden kalkisa saniye
const FADE_AT := 5.6       ## kararma baslar
const FADE_END := 6.4      ## bitis: done cagrilir

var launching := false
var t := 0.0               ## firlatma saati (s)
var done: Callable
var _clock := 0.0          ## bos sahnenin isik kirpmasi
var _stars: Array = []     ## [Vector2 (0..1), parlaklik, boy]
var _smoke: Array = []     ## [pos (dunya), hiz, yaricap, yas, omur]
var _rng := RandomNumberGenerator.new()
var _spawn := 0.0
## Arka plan kipi (Bilim > Dunya): kamera sabit, geri sayim ve kararma yok;
## roket ekranin ustunden cikar, duman dagilinca rampaya yenisi belirir.
var backdrop := false
var _ra := 1.0             ## roketin saydamligi (yenisi belirirken)
const BACK_AGAIN := 2.5    ## roket kadrajdan cikip yenisinin belirmesine (s)
var _gone := -1.0          ## roket kadrajdan ciktigindan beri (s); -1 yolda


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_rng.seed = 7
	for i in 140:
		_stars.append([Vector2(_rng.randf(), _rng.randf() * 0.62), _rng.randf_range(0.25, 1.0), _rng.randf_range(0.8, 2.2)])
	_rng.randomize()


## Firlatmayi baslatir; bitince (ya da dokununca) `on_done` cagrilir.
func start_launch(on_done: Callable) -> void:
	launching = true
	t = 0.0
	done = on_done
	_smoke.clear()
	mouse_filter = Control.MOUSE_FILTER_STOP
	queue_redraw()


func reset() -> void:
	launching = false
	t = 0.0
	_smoke.clear()
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	queue_redraw()


## Arka planda bir kalkis; suruyorsa yok sayilir.
func launch_backdrop() -> bool:
	if launching or _gone >= 0.0 or _ra < 1.0:
		return false
	launching = true
	t = 0.0
	_gone = -1.0
	_smoke.clear()
	return true


func _gui_input(event: InputEvent) -> void:
	if backdrop or not launching:
		return
	if (event is InputEventMouseButton and event.pressed) or (event is InputEventScreenTouch and event.pressed):
		t = maxf(t, FADE_AT)
		accept_event()


func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	_clock += delta
	if backdrop:
		_backdrop_step(minf(delta, 0.05))
		queue_redraw()
		return
	if launching:
		t += minf(delta, 0.05)
		_step_smoke(minf(delta, 0.05))
		if t >= FADE_END:
			launching = false
			mouse_filter = Control.MOUSE_FILTER_IGNORE
			if done.is_valid():
				done.call()
	queue_redraw()


func _backdrop_step(dt: float) -> void:
	if _ra < 1.0:
		_ra = minf(_ra + dt / 0.8, 1.0)
	if not launching:
		return
	t += dt
	_step_smoke(dt)
	var off := _rise() > _ground_y() + _rocket_h() * 1.1 or t > 8.0
	if off and _gone < 0.0:
		_gone = 0.0
	if _gone >= 0.0:
		_gone += dt
		if _gone >= BACK_AGAIN and _smoke.is_empty():
			launching = false
			t = 0.0
			_gone = -1.0
			_ra = 0.0


# ------------------------------------------------------------- yerlesim ---

func _ground_y() -> float:
	return size.y * 0.76


func _rocket_x() -> float:
	# Yatay ekranda menu kutusunun sagina, dikte saga yakin.
	return size.x * (0.86 if size.x > size.y else 0.74)


func _rocket_h() -> float:
	return minf(size.y * 0.30, size.x * 0.42)


## Roketin rampadan yukselisi (piksel).
func _rise() -> float:
	if not launching and t <= 0.0:
		return 0.0
	var s := maxf(t - IGNITE, 0.0)
	return 0.5 * size.y * 0.55 * s * s


## Kamera: roket ekranin ortasini gecince onu izler (sahne asagi kayar).
## Arka plan kipinde kamera sabittir.
func _cam() -> float:
	if backdrop:
		return 0.0
	return maxf(0.0, _rise() - size.y * 0.30)


# ---------------------------------------------------------------- duman ---

func _step_smoke(dt: float) -> void:
	var gy := _ground_y()
	var x := _rocket_x()
	var rh := _rocket_h()
	_spawn += dt
	var firing := t > 0.4 and _gone < 0.0
	while firing and _spawn > 0.018:
		_spawn -= 0.018
		if t < IGNITE + 1.2:
			# Rampadan iki yana yayilan bulut.
			var dir := -1.0 if _rng.randf() < 0.5 else 1.0
			_smoke.append([Vector2(x + _rng.randf_range(-8, 8), gy - 4.0),
				Vector2(dir * _rng.randf_range(60, 260), _rng.randf_range(-40, -5)) * (rh / 300.0),
				_rng.randf_range(10, 22) * rh / 300.0, 0.0, _rng.randf_range(2.0, 3.5)])
		# Kuyruk izi: roketin altindan.
		var tail := Vector2(x + _rng.randf_range(-5, 5), gy - 6.0 - _rise())
		_smoke.append([tail, Vector2(_rng.randf_range(-20, 20), _rng.randf_range(10, 40)),
			_rng.randf_range(8, 14) * rh / 300.0, 0.0, _rng.randf_range(1.2, 2.2)])
	if not firing:
		_spawn = 0.0
	var keep: Array = []
	for p in _smoke:
		p[3] += dt
		p[0] += p[1] * dt
		p[1] *= 1.0 - 1.4 * dt
		p[2] += dt * 26.0 * rh / 300.0
		if p[3] < p[4]:
			keep.append(p)
	_smoke = keep


# ----------------------------------------------------------------- cizim ---

func _draw() -> void:
	var w := size.x
	var h := size.y
	var cam := _cam()
	var space := clampf(cam / (h * 1.6), 0.0, 1.0)    # 1: tamamen uzay
	_draw_sky(w, h, space, _ground_y() + cam)
	_draw_stars(w, h, space)
	var gy := _ground_y() + cam
	# Gunes: ufkun sagindan dogar.
	var sun := Vector2(w * (0.30 if w > h else 0.22), gy + h * 0.01)
	for i in 12:
		var r := h * (0.04 + 0.025 * i)
		draw_circle(sun, r, Color(1.0, 0.62, 0.30, 0.045 * (1.0 - space)))
	draw_circle(sun, h * 0.035, Color(1.0, 0.86, 0.60, 1.0 - space))
	_draw_hills(w, h, gy)
	if gy < h + 4.0:
		draw_rect(Rect2(0, gy, w, h - gy + 4.0), Color(0.05, 0.055, 0.08))
		draw_rect(Rect2(0, gy, w, 3.0), Color(0.55, 0.32, 0.22, 0.6))
	_draw_building(w, h, gy)
	_draw_smoke(cam)
	_draw_tower(gy)
	if _gone < 0.0:
		_draw_rocket(gy - _rise(), gy)
	if launching and t < IGNITE and not backdrop:
		_draw_countdown(w, h)
	if launching and t > FADE_AT and not backdrop:
		var a := clampf((t - FADE_AT) / (FADE_END - FADE_AT), 0.0, 1.0)
		draw_rect(Rect2(Vector2.ZERO, size), Color(0, 0, 0, a))


func _quad(r: Rect2, top: Color, bottom: Color) -> void:
	draw_polygon(PackedVector2Array([r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)]),
		PackedColorArray([top, top, bottom, bottom]))


func _draw_sky(w: float, h: float, space: float, gy: float) -> void:
	var top := Color(0.015, 0.03, 0.09).lerp(Color(0.0, 0.0, 0.01), space)
	var mid := Color(0.10, 0.14, 0.33).lerp(Color(0.0, 0.01, 0.04), space)
	var low := Color(0.98, 0.56, 0.30).lerp(Color(0.02, 0.04, 0.12), space)
	var mid_y := minf(gy * 0.55, h)
	_quad(Rect2(0, 0, w, mid_y), top, mid)
	if gy > mid_y:
		_quad(Rect2(0, mid_y, w, gy - mid_y + 2.0), mid, low)
	if gy < h:
		_quad(Rect2(0, gy, w, h - gy), low, low)


func _draw_stars(w: float, h: float, space: float) -> void:
	for s in _stars:
		var p: Vector2 = s[0]
		var fade := clampf(1.0 - p.y / 0.62, 0.0, 1.0)
		var a: float = s[1] * lerpf(fade * fade, 1.0, space) * (0.75 + 0.25 * sin(_clock * 1.7 + p.x * 40.0))
		draw_circle(Vector2(p.x * w, p.y * h / maxf(1.0 - space * 0.4, 0.6)), s[2] * 0.5 + 0.4, Color(1, 1, 1, a))


func _draw_hills(w: float, h: float, gy: float) -> void:
	var far := PackedVector2Array([Vector2(0, gy)])
	var near := PackedVector2Array([Vector2(0, gy)])
	var n := 14
	for i in n + 1:
		var x := w * i / n
		far.append(Vector2(x, gy - h * (0.05 + 0.035 * sin(i * 1.3) + 0.02 * sin(i * 3.1))))
		near.append(Vector2(x, gy - h * (0.02 + 0.018 * sin(i * 2.1 + 1.0))))
	far.append(Vector2(w, gy))
	near.append(Vector2(w, gy))
	draw_colored_polygon(far, Color(0.14, 0.12, 0.22))
	draw_colored_polygon(near, Color(0.08, 0.075, 0.12))


## Kontrol binasi, anten ve isikli pencereler (solda).
func _draw_building(w: float, h: float, gy: float) -> void:
	var u := _rocket_h() / 300.0
	var bx := w * (0.05 if w > h else 0.04)
	var bw := 230.0 * u
	var bh := 64.0 * u
	draw_rect(Rect2(bx, gy - bh, bw, bh), Color(0.12, 0.13, 0.18))
	draw_rect(Rect2(bx + bw * 0.55, gy - bh * 1.55, bw * 0.30, bh * 0.55), Color(0.13, 0.14, 0.20))
	draw_rect(Rect2(bx, gy - bh, bw, 3.0 * u), Color(0.30, 0.32, 0.40))
	for i in 9:
		var lit := (i * 7 + 3) % 4 != 0
		var col := Color(1.0, 0.82, 0.48, 0.92) if lit else Color(0.22, 0.24, 0.30)
		draw_rect(Rect2(bx + 12.0 * u + i * 23.0 * u, gy - bh * 0.62, 13.0 * u, 12.0 * u), col)
	# Kontrol odasinin genis camı: firlatmayi izleyenler.
	draw_rect(Rect2(bx + bw * 0.58, gy - bh * 1.42, bw * 0.24, bh * 0.22), Color(0.55, 0.75, 1.0, 0.85))
	# Uydu anteni.
	var ax := bx + bw + 46.0 * u
	draw_line(Vector2(ax, gy), Vector2(ax, gy - 46.0 * u), Color(0.35, 0.37, 0.45), 4.0 * u)
	var c := Vector2(ax, gy - 58.0 * u)
	draw_arc(c, 30.0 * u, PI * 0.95, PI * 1.95, 18, Color(0.80, 0.82, 0.88), 6.0 * u)
	draw_line(c, c + Vector2(14, -26) * u, Color(0.60, 0.62, 0.70), 2.0 * u)
	var blink := 1.0 if fmod(_clock, 1.6) < 0.8 else 0.25
	draw_circle(c + Vector2(14, -26) * u, 3.0 * u, Color(1.0, 0.25, 0.2, blink))


## Firlatma kulesi: kafes, tepede isik; kol kalkista roketten ayrilir.
func _draw_tower(gy: float) -> void:
	var rh := _rocket_h()
	var u := rh / 300.0
	var x := _rocket_x() - 44.0 * u
	var tw := 26.0 * u
	var th := rh * 1.12
	var col := Color(0.30, 0.31, 0.38)
	draw_rect(Rect2(_rocket_x() - 70.0 * u, gy - 8.0 * u, 140.0 * u, 8.0 * u), Color(0.20, 0.21, 0.26))
	draw_line(Vector2(x - tw, gy), Vector2(x - tw, gy - th), col, 3.0 * u)
	draw_line(Vector2(x, gy), Vector2(x, gy - th), col, 3.0 * u)
	var step := 22.0 * u
	var y := gy
	var k := 0
	while y > gy - th + step:
		var y2 := y - step
		draw_line(Vector2(x - tw, y), Vector2(x, y2) if k % 2 == 0 else Vector2(x - tw, y2), col, 1.5 * u)
		if k % 2 == 1:
			draw_line(Vector2(x, y), Vector2(x - tw, y2), col, 1.5 * u)
		draw_line(Vector2(x - tw, y2), Vector2(x, y2), col, 1.5 * u)
		y = y2
		k += 1
	# Kol: kalkistan once rokete uzanir, atesleme baslayinca geri doner.
	var swing := clampf(t / 0.8, 0.0, 1.0) if launching or t > 0.0 else 0.0
	var arm_y := gy - rh * 0.78
	var arm_end := Vector2(lerpf(_rocket_x() - 10.0 * u, x + 8.0 * u, swing), arm_y - swing * 30.0 * u)
	draw_line(Vector2(x, arm_y), arm_end, col, 4.0 * u)
	var blink := 1.0 if fmod(_clock + 0.4, 1.2) < 0.6 else 0.2
	draw_circle(Vector2(x - tw * 0.5, gy - th - 4.0 * u), 3.5 * u, Color(1.0, 0.2, 0.15, blink))


## Roket: govde, turuncu bant, burun konisi, kanatlar, motor ve alev.
## base_y: motor nozulunun alt ucu.
func _draw_rocket(base_y: float, gy: float) -> void:
	var rh := _rocket_h()
	var u := rh / 300.0
	var x := _rocket_x()
	var shake := 0.0
	if launching and t > 0.4 and t < IGNITE + 1.5:
		shake = _rng.randf_range(-1.5, 1.5) * u
	x += shake
	var bw := 30.0 * u
	var nozzle := 12.0 * u
	var body_bottom := base_y - nozzle
	var body_top := base_y - rh * 0.80
	var white := Color(0.93, 0.94, 0.97, _ra)
	var shadow := Color(0.74, 0.76, 0.82, _ra)
	# Alev (once, govdenin arkasinda).
	if launching and t > 0.4:
		var power := clampf((t - 0.4) / 1.0, 0.25, 1.0)
		var flick := _rng.randf_range(0.85, 1.15)
		# Rampadayken alev zemine carpip yana dagilir (duman); asagi uzanmaz.
		var fl := minf(rh * 0.42 * power * flick, maxf(gy - base_y, 0.0) + 10.0 * u)
		draw_colored_polygon(PackedVector2Array([Vector2(x - bw * 0.42, base_y), Vector2(x + bw * 0.42, base_y),
			Vector2(x, base_y + fl)]), Color(1.0, 0.45, 0.10, 0.85))
		draw_colored_polygon(PackedVector2Array([Vector2(x - bw * 0.24, base_y), Vector2(x + bw * 0.24, base_y),
			Vector2(x, base_y + fl * 0.6)]), Color(1.0, 0.92, 0.62))
		draw_circle(Vector2(x, base_y + 4.0 * u), bw * 0.9 * power, Color(1.0, 0.7, 0.3, 0.25))
	# Motor nozulu.
	draw_colored_polygon(PackedVector2Array([Vector2(x - bw * 0.30, body_bottom), Vector2(x + bw * 0.30, body_bottom),
		Vector2(x + bw * 0.42, base_y), Vector2(x - bw * 0.42, base_y)]), Color(0.28, 0.29, 0.34, _ra))
	# Kanatlar.
	var fin_h := rh * 0.16
	for s in [-1.0, 1.0]:
		draw_colored_polygon(PackedVector2Array([Vector2(x + s * bw * 0.5, body_bottom - fin_h),
			Vector2(x + s * bw * 1.15, body_bottom + 2.0 * u), Vector2(x + s * bw * 0.5, body_bottom)]), Color(0.20, 0.22, 0.30, _ra))
	# Govde: sol yari aydinlik, sag yari golgede (gunes solda).
	draw_rect(Rect2(x - bw * 0.5, body_top, bw * 0.5, body_bottom - body_top), white)
	draw_rect(Rect2(x, body_top, bw * 0.5, body_bottom - body_top), shadow)
	draw_rect(Rect2(x - bw * 0.5, body_top + (body_bottom - body_top) * 0.58, bw, 12.0 * u), Color(ACCENT, _ra))
	draw_rect(Rect2(x - bw * 0.5, body_top + (body_bottom - body_top) * 0.22, bw, 3.0 * u), Color(0.20, 0.22, 0.30, _ra))
	# Burun konisi.
	var tip := body_top - rh * 0.20
	draw_colored_polygon(PackedVector2Array([Vector2(x - bw * 0.5, body_top), Vector2(x, body_top),
		Vector2(x, tip)]), white)
	draw_colored_polygon(PackedVector2Array([Vector2(x, body_top), Vector2(x + bw * 0.5, body_top),
		Vector2(x, tip)]), shadow)


func _draw_smoke(cam: float) -> void:
	for p in _smoke:
		var life: float = p[3] / p[4]
		var a := 0.55 * (1.0 - life)
		var warm := clampf(1.0 - p[3] * 2.5, 0.0, 1.0)
		var col := Color(0.78, 0.76, 0.74).lerp(Color(1.0, 0.62, 0.32), warm * 0.6)
		col.a = a
		draw_circle(p[0] + Vector2(0, cam), p[2], col)


func _draw_countdown(w: float, h: float) -> void:
	var n := 3 - int(t / (IGNITE / 3.0))
	var font := get_theme_default_font()
	var fs := int(clampf(h * 0.12, 48, 160))
	var text := "%d" % maxi(n, 1)
	var tw := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	var frac := fmod(t, IGNITE / 3.0) / (IGNITE / 3.0)
	draw_string(font, Vector2((w - tw) * 0.5, h * 0.38), text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs,
		Color(1, 1, 1, 1.0 - frac * 0.7))
