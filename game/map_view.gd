class_name MapView
extends Control
## [3] Harita (docs/09 §4): Gunes sistemi modeli, dort yakinlik seviyesi.
## Yalnizca CIZER ve dokunusu bildirir; durum main.gd'den gelir (set_state,
## set_level, set_clock). Simulasyona dokunmaz.
##
## Seviyeler oyunun asamasiyla acilir (hangisinin acik oldugunu main bilir):
##   EARTH  — Dunya buyuk, istasyon alcak yorungede doner (golgeye girer).
##   MOON   — Dunya ve Ay gercek oranlarinda ve uzakliginda (Ay kontrati).
##   BELT   — ic Gunes sistemi ve asteroit kusagi; Dunya'nin yerinde istasyon,
##            Dunya ve Ay icin dokunulabilir simgeler; asteroit adaylari.
##   SYSTEM — butun gezegenler.
## Gezegenlerin yeri oyun tarihinden Kepler ogeleriyle hesaplanir; Gunes
## gercekten kucuk, gezegenler buyuk cizilir (modellerde oldugu gibi).
##
## Dugumler: "earth", "station", "moon" (tedarikci), C/M-tipi adaylar
## ("kind": "nea"), gemiler ("kind": "ship").

signal node_tapped(id: String)
## Fare tekerlegi ya da parmak hareketi seviye degistirdi.
signal level_changed(level: int)
## Gosterilen tarih oyun/gercek arasinda degisti (bilgi kutusu yazisi icin).
signal date_changed(real: bool)
## Surekli yakinlik degisti (kaydirma cubugu icin).
signal zoom_changed(zoom: float)

enum Level { EARTH, MOON, BELT, SYSTEM }
const LEVEL_NAMES := ["Dünya", "Dünya ve Ay", "Asteroit kuşağı", "Güneş sistemi"]
## Seviyenin gorunur yaricapi (AU, ekranin dar kenarinda); EARTH ve MOON km
## ile cizilir. SYSTEM'de uzaklik karekokle sikistirilir (Neptun 30 AU).
const LEVEL_AU := [0.0, 0.0, 2.4, 31.5]

const C_BG := Color(0.012, 0.02, 0.04)
const C_TEXT := Color(0.91, 0.93, 0.96)
const C_DIM := Color(0.62, 0.68, 0.76)
const C_ACCENT := Color(1.0, 0.48, 0.1)
const C_OK := Color(0.5, 0.89, 0.66)
const C_LOCKED := Color(0.62, 0.68, 0.76, 0.35)
const C_ORBIT := Color(0.55, 0.65, 0.85, 0.22)
const FONT_NODE := 30
const FONT_EDGE := 24
const FONT_TINY := 20
const MONTHS := ["Ocak", "Şubat", "Mart", "Nisan", "Mayıs", "Haziran", "Temmuz", "Ağustos",
	"Eylül", "Ekim", "Kasım", "Aralık"]
## Dokunma payi: parmak kucuk dugumu de rahat secebilsin.
const TOUCH_PAD := 40.0

const EARTH_KM := 6371.0
const MOON_KM := 1737.4
const MOON_DIST_KM := 384400.0
const J2000 := 2451545.0
const AU_KM := 149597870.7
## Tekerlegin bir tiki seviyenin 1/4'u: bir seviyeden digerine 4 tik.
const WHEEL_STEP := 0.25
## Teker ve cubuk hedefe bu hizla yaklasir (~0,1 sn'de buyuk kismi).
const ZOOM_RATE := 22.0
## Iki parmak arasi bu kat acilinca bir seviye yakinlasir (tek hareket).
const PINCH_PER_LEVEL := 2.5
## Bu kadar kayan basis dokunus degil surukleme sayilir.
const DRAG_SLOP := 12.0

## Gezegenler: Kepler ogeleri J2000 ve yuzyillik degisim (JPL, Standish,
## "Approximate Positions of the Planets", 1800–2050): a (AU), e, I, L, ϖ, Ω
## (derece). size: cizim boyu (Dunya = 1; dev gezegenler kuculmus).
const PLANETS := [
	{ "id": "mercury", "name": "Merkür", "color": Color(0.64, 0.6, 0.56), "size": 0.45,
		"el": [0.38709927, 0.20563593, 7.00497902, 252.25032350, 77.45779628, 48.33076593],
		"rate": [0.00000037, 0.00001906, -0.00594749, 149472.67411175, 0.16047689, -0.12534081] },
	{ "id": "venus", "name": "Venüs", "color": Color(0.93, 0.84, 0.6), "size": 0.9,
		"el": [0.72333566, 0.00677672, 3.39467605, 181.97909950, 131.60246718, 76.67984255],
		"rate": [0.00000390, -0.00004107, -0.00078890, 58517.81538729, 0.00268329, -0.27769418] },
	{ "id": "earth", "name": "Dünya", "color": Color(0.25, 0.5, 0.92), "size": 1.0,
		"el": [1.00000261, 0.01671123, -0.00001531, 100.46457166, 102.93768193, 0.0],
		"rate": [0.00000562, -0.00004392, -0.01294668, 35999.37244981, 0.32327364, 0.0] },
	{ "id": "mars", "name": "Mars", "color": Color(0.82, 0.42, 0.27), "size": 0.6,
		"el": [1.52371034, 0.09339410, 1.84969142, -4.55343205, -23.94362959, 49.55953891],
		"rate": [0.00001847, 0.00007882, -0.00813131, 19140.30268499, 0.44441088, -0.29257343] },
	{ "id": "jupiter", "name": "Jüpiter", "color": Color(0.86, 0.73, 0.56), "size": 2.4,
		"el": [5.20288700, 0.04838624, 1.30439695, 34.39644051, 14.72847983, 100.47390909],
		"rate": [-0.00011607, -0.00013253, -0.00183714, 3034.74612775, 0.21252668, 0.20469106] },
	{ "id": "saturn", "name": "Satürn", "color": Color(0.9, 0.82, 0.6), "size": 2.1,
		"el": [9.53667594, 0.05386179, 2.48599187, 49.95424423, 92.59887831, 113.66242448],
		"rate": [-0.00125060, -0.00050991, 0.00193609, 1222.49362201, -0.41897216, -0.28867794] },
	{ "id": "uranus", "name": "Uranüs", "color": Color(0.62, 0.86, 0.9), "size": 1.5,
		"el": [19.18916464, 0.04725744, 0.77263783, 313.23810451, 170.95427630, 74.01692503],
		"rate": [-0.00196176, -0.00004397, -0.00242939, 428.48202785, 0.40805281, 0.04240589] },
	{ "id": "neptune", "name": "Neptün", "color": Color(0.36, 0.52, 0.96), "size": 1.45,
		"el": [30.06992276, 0.00859048, 1.77004347, -55.12002969, 44.96476227, 131.78422574],
		"rate": [0.00026291, 0.00005105, 0.00035372, 218.45945325, -0.32241464, -0.00508664] },
]

## id -> { label, short?, sub, state, kind?, slot?, phase? }
##   state: "open" | "window" | "locked" | "home"
var _nodes: Dictionary = {}
## [{ a, b, label, state }]
var _edges: Array = []
var selected := ""
var level: int = Level.EARTH
## Acik seviyeler (sirali) ve aralarinda surekli yakinlik: zoom bu listede
## kesirli sira (0 = en yakin). Gorunen seviye en yakin tam sira; ara
## degerlerde mag ile buyutulur/kucultulur, pan ile kaydirilir.
var levels: Array = [Level.EARTH]
var zoom := 0.0
var mag := 1.0
## Kullanicinin kaydirmasi (piksel). Seviyenin kendi merkezi (Dunya ya da
## Gunes) _auto_pan ile yakinliktan hesaplanir; pan onun ustune eklenir.
var pan := Vector2.ZERO
var _zoom_goal := -1.0          ## kaydirma cubugu: bu siraya yumusak gecis
var _pan_home := false          ## K: seviyenin merkezine yumusak donus
var _pan_shift := Vector2.ZERO  ## secili dugum panelin altinda kalmasin
var _pressing := false
var _dragged := false
var _press_pos := Vector2.ZERO
var _touches: Dictionary = {}   ## parmak sirasi -> konum
var _pinching := false
var _pinch_d0 := 1.0
var _pinch_z0 := 0.0
## Cizimin sigacagi alan (panellerin arasi); bos ise butun kontrol.
var view_rect := Rect2()
## Oyunun ilk gununun Julyen gunu ve oyun saati (tick, kesirli).
var epoch_jd := J2000
var clock_ticks := 0.0
var _stars: PackedVector2Array = PackedVector2Array()
var _belt: PackedVector2Array = PackedVector2Array()   ## (AU yaricap, aci)
## Bu karede cizilen kucuk etiketler: ust uste binen atlanir.
var _labels: Array[Rect2] = []
## Gezegen adlari dugumlerden sonra: carpisirsa dugumun adi kazanir.
var _late_labels: Array = []
## Ay'a dokununca buyuyen Ay (moon_disc.gdshader): oyun tarihindeki evre.
var _moon_disc: ColorRect
var _moon_cap: Label
## Ay odagi: Ay secilince harita Ay seviyesinden de yakinlasir. Birlesik
## yakinlik u: u >= Ay sirasi normal harita; altinda kamera Ay'a dalar
## (_mz 0..MZ_MAX; 1'de Ay gorunen alani MOON_FILL kadar doldurur).
var _mz := 0.0
var _u_goal := U_NONE
var _moon_shut := false         ## buyuk Ay'a dokunup kapatildi (secim degisene dek)
var _close_after := false       ## odaktan cikis bitince _moon_shut
## Ay yeterince buyukken (ORBIT_MIN) sag tus ya da iki parmakla kamera
## Ay'in etrafinda doner (Ay merkezde); uzaklasirken aci kalir, Ay simge
## olunca sifirlanir. Kullanicinin donusu, temel bakisin ustune (kamera
## cercevesinde).
var _moon_off := Quaternion.IDENTITY
## Buyuk Ay kamerasinin ekran eksenleri (Ay'a sabit cercevede) ve Gunes yonu:
## Gunes ve Dunya oklari bunlarla izdusurulur (bakis donunce onlar da doner).
var _cam_right := Vector3.RIGHT
var _cam_up := Vector3.UP
var _sun_moon := Vector3.FORWARD
## Temel bakis: 0 ustten (harita gibi, kuzeyden; Gunes yandan), 1 Dunya'dan.
var _view_k := 0.0
var _view_goal := 0.0
## Gosterilen tarih: 0 oyun tarihi, 1 gercek (bugunun) tarihi; arasi gecis.
var _date_k := 0.0
var _date_goal := 0.0
const VIEW_SEC := 1.2
const DATE_SEC := 2.0
var _btn_view: Button
var _btn_date: Button
const ORBIT_MIN := 0.25         ## Ay capi / gorunen alanin dar kenari: bundan buyukse cevrilir
const ORBIT_RATE := 0.005       ## piksel basina radyan
var _pinch_mid := Vector2.ZERO
const U_NONE := -100.0
const MZ_K := 0.6               ## bir yakinlik sirasi basina _mz
const MZ_MAX := 1.8             ## en yakin: Ay'in ufkunda, alcak yorunge
const MZ_B0 := 1.15             ## buradan sonra kamera alcalir ve ufka egilir
const MOON_FOV := 50.0          ## Ay kamerasinin dikey gorus acisi (derece)
const MOON_LOW := 1.06          ## en alcak kamera (Ay yaricapi; ~100 km)
## Yakin gorunumde sol tusla/tek parmakla bakis cevrilir.
var _look := Vector2.ZERO        ## (sapma, egim) radyan
const U_RATE := 6.0
const MOON_FILL := 0.62         ## diskin capi / gorunen alanin dar kenari


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	# Yildizlar ve kusak yalnizca suslemedir: sabit tohumla, her acilista ayni.
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	for i in 140:
		_stars.append(Vector2(rng.randf(), rng.randf()))
	for i in 520:
		_belt.append(Vector2(rng.randf_range(2.15, 3.3), rng.randf() * TAU))
	resized.connect(queue_redraw)
	# Gercek tarih her seviyede; Dunya'dan gorunum yalnizca buyuk Ay'da.
	_btn_date = _moon_button(toggle_real_date)
	_btn_date.text = "Gerçek tarih"
	_btn_view = _moon_button(func() -> void: _view_goal = 0.0 if _view_goal > 0.5 else 1.0)
	_btn_view.text = "Dünyadan görünüm"
	visibility_changed.connect(func() -> void:
		if not is_visible_in_tree():
			reset_date())


func set_state(nodes: Dictionary, edges: Array, sel: String) -> void:
	_nodes = nodes
	_edges = edges
	var was := selected
	if sel != selected:
		_moon_shut = false
		_close_after = false
		# Istasyona ya da gemiye gecince oyun tarihine donulur.
		if sel == "station" or String(nodes.get(sel, {}).get("kind", "")) == "ship":
			reset_date()
	selected = sel
	if sel != was:
		if sel == "moon" and _focus_ok():
			# Ay'a dokunus: harita adim adim Ay'a dalar.
			_ensure_moon()
			_zoom_goal = -1.0
			_u_goal = _moon_idx() - 1.0 / MZ_K
		elif was == "moon" and _mz > 0.0:
			_u_goal = _moon_idx()
	queue_redraw()


func _moon_idx() -> int:
	return levels.find(Level.MOON)


func _focus_ok() -> bool:
	return selected == "moon" and (not _moon_shut or _close_after) and _moon_idx() >= 0 and _nodes.has("moon")


## Birlesik yakinlik (Ay odagi dahil).
func _u() -> float:
	return zoom - _mz / MZ_K


## Kistirma: Ay odagi aciksa birlesik yakinlik, degilse harita yakinligi.
func _zoom_to(z: float) -> void:
	if _focus_ok():
		set_u(maxf(z, _moon_idx() - MZ_MAX / MZ_K))
	else:
		apply_zoom(z)


func set_u(u: float) -> void:
	var mi := _moon_idx()
	if mi >= 0 and u < mi and _focus_ok():
		if absf(zoom - mi) > 0.0001:
			apply_zoom(mi)
		_mz = minf((mi - u) * MZ_K, MZ_MAX)
		_ensure_moon()
	else:
		_mz = 0.0
		apply_zoom(u)
	_layout_moon()
	queue_redraw()


## Ay odaginda buyutme: Ay'in gercek boyu _mz=1'de alani MOON_FILL kadar doldurur.
func _moon_mag() -> float:
	if _mz <= 0.0 or level != Level.MOON:
		return 1.0
	return pow(_moon_fill_ratio(), minf(_mz, MZ_B0))


func _moon_fill_ratio() -> float:
	var fill := minf(_rect().size.x, _rect().size.y) * MOON_FILL * 0.5
	return maxf(fill / (MOON_KM * _scale0()), 1.0)


## Yakin gorunum: 0 (uzaktan Ay diski) .. 1 (ufukta, alcakta).
func _moon_q() -> float:
	return smoothstep(MZ_B0, MZ_MAX, _mz)


## Seviyeye hemen gecer: tam sira, buyutme yok, merkezde.
func set_level(l: int) -> void:
	var i := levels.find(l)
	if i < 0:
		return
	_zoom_goal = -1.0
	_u_goal = U_NONE
	_mz = 0.0
	_layout_moon()
	_pan_home = false
	_pan_shift = Vector2.ZERO
	zoom = i
	mag = 1.0
	pan = Vector2.ZERO
	if l != level:
		level = l
	queue_redraw()
	zoom_changed.emit(zoom)


## Acik seviyeler degisti (Ay kontrati, asteroitler): gorunen seviye listede
## kaldiysa yakinlik korunur.
func set_levels(ls: Array) -> void:
	if ls == levels:
		return
	levels = ls.duplicate()
	var i := levels.find(level)
	if i < 0:
		var best := 0
		for k in levels.size():
			if int(levels[k]) <= level:
				best = k
		level = int(levels[best])
		set_level(level)
		return
	zoom = i
	if mag < 1.0 and i + 1 < levels.size():
		zoom = i + minf(-log(mag) / log(_ratio(i)), 0.5)
	elif mag > 1.0 and i > 0:
		zoom = i - minf(log(mag) / log(_ratio(i - 1)), 0.5)
	else:
		mag = 1.0
	queue_redraw()
	zoom_changed.emit(zoom)


## Kaydirma cubugu: o seviyeye yumusakca gider ve merkezler.
func go_level_index(i: int) -> void:
	if _mz > 0.0 or _u_goal > U_NONE:
		_u_goal = clampf(i, 0, levels.size() - 1)
		_pan_home = true
		return
	_zoom_goal = clampf(i, 0, levels.size() - 1)
	_pan_home = true


## K: seviyenin merkezine doner (istasyon ya da Gunes), yakinlik degismez.
func center_home() -> void:
	_pan_home = true
	_pan_shift = Vector2.ZERO


## Dugum alt sinirin (panelin ust kenari) altinda kaliyorsa haritayi yukari kaydirir.
func ensure_visible(id: String, bottom: float) -> void:
	var r: Array = node_rect(id)
	if float(r[1]) <= 0.0:
		return
	var y := (r[0] as Vector2).y + float(r[1]) + 34.0
	var lim := bottom - 12.0
	if y > lim:
		_pan_shift = Vector2(0.0, lim - y)
		_pan_home = false


## Seviyenin 1 km'sinin piksel karsiligi (buyutmesiz; SYSTEM'de 1 AU'da).
func _km_scale(l: int) -> float:
	var s := _base_scale(l)
	return s if l == Level.EARTH or l == Level.MOON else s / AU_KM


## Siradaki iki seviyenin olcek orani (yakin / uzak).
func _ratio(i: int) -> float:
	return maxf(_km_scale(int(levels[i])) / _km_scale(int(levels[i + 1])), 1.0001)


## Surekli yakinligi uygular; ekranin ortasi yerinde kalir (farenin yeri
## degil). Olcek ve seviyenin merkezi yakinlikla surekli degisir: seviye
## gecisinde sicrama olmaz. Yeni seviyeye gecince kaydirma merkeze doner.
func apply_zoom(z: float) -> void:
	z = clampf(z, 0.0, levels.size() - 1.0)
	var old_scale := _scale()
	var old_level := level
	zoom = z
	var i := clampi(roundi(z), 0, levels.size() - 1)
	var m := 1.0
	if z > i:
		m = pow(_ratio(i), -(z - i))
	elif z < i:
		m = pow(_ratio(i - 1), i - z)
	level = int(levels[i])
	mag = m
	pan *= _scale() / old_scale
	if level != old_level:
		_pan_home = true
		_pan_shift = Vector2.ZERO
		level_changed.emit(level)
	queue_redraw()
	zoom_changed.emit(zoom)


## Seviyenin merkezi yakinlikla kayar: Dunya seviyelerinde Dunya, Gunes
## seviyelerinde Gunes ortadadir; aradaki gecis boyunca Dunya ortadan kendi
## yerine yumusakca gider. Doner: Gunes/Dunya merkezinin ekran ortasindan farki.
func _auto_pan() -> Vector2:
	var ie := -1
	for k in levels.size():
		if int(levels[k]) == Level.EARTH or int(levels[k]) == Level.MOON:
			ie = k
	if ie < 0 or ie + 1 >= levels.size() or zoom <= ie or zoom >= ie + 1:
		return Vector2.ZERO
	var ea := planet_pos(2, shown_jd())
	var dir := Vector2(ea.x, -ea.y).normalized()
	var o := dir * ea.length() * _base_scale(int(levels[ie + 1])) * smoothstep(0.0, 1.0, zoom - ie)
	if level == Level.EARTH or level == Level.MOON:
		return o
	return o - dir * _radial(ea.length())


## Gunes seviyelerinde uzaklik ussu: kusakta 1 (gercek), Gunes sisteminde
## 0,5 (karekok); aradaki yakinlikta yumusak gecis.
func _radial_exp() -> float:
	var ib := levels.find(Level.BELT)
	if ib < 0:
		return 0.5
	return 1.0 - 0.5 * smoothstep(0.0, 1.0, clampf(zoom - ib, 0.0, 1.0))


func _process(delta: float) -> void:
	var f := clampf(delta * 9.0, 0.0, 1.0)
	if _u_goal > U_NONE:
		var u := lerpf(_u(), _u_goal, clampf(delta * U_RATE, 0.0, 1.0))
		if absf(u - _u_goal) < 0.003:
			u = _u_goal
			_u_goal = U_NONE
			if _close_after:
				_close_after = false
				_moon_shut = true
		set_u(u)
	elif _mz > 0.0:
		_layout_moon()
	if _mz > 0.0:
		if _moon_q() < 0.02 and _look != Vector2.ZERO:
			_look = _look.lerp(Vector2.ZERO, clampf(delta * 4.0, 0.0, 1.0))
			if _look.length() < 0.002:
				_look = Vector2.ZERO
			_layout_moon()
	if _date_k != _date_goal:
		_date_k = move_toward(_date_k, _date_goal, delta / DATE_SEC)
		if _mz > 0.0:
			_layout_moon()
		queue_redraw()
	if _mz > 0.0 and _view_k != _view_goal:
		_view_k = move_toward(_view_k, _view_goal, delta / VIEW_SEC)
		# Bakis degisirken kullanicinin donusu de sifirlanir.
		_moon_off = Quaternion.IDENTITY if _view_k == _view_goal \
			else _moon_off.slerp(Quaternion.IDENTITY, clampf(delta * 4.0, 0.0, 1.0))
		_layout_moon()
		queue_redraw()
	if _mz <= 0.0:
		_moon_off = Quaternion.IDENTITY
		_view_k = 0.0
		_view_goal = 0.0
		_look = Vector2.ZERO
	_layout_buttons()
	if _zoom_goal >= 0.0:
		var z := lerpf(zoom, _zoom_goal, clampf(delta * ZOOM_RATE, 0.0, 1.0))
		if absf(z - _zoom_goal) < 0.003:
			z = _zoom_goal
			_zoom_goal = -1.0
		apply_zoom(z)
	if _pan_home:
		pan = pan.lerp(Vector2.ZERO, f)
		if pan.length() < 0.5:
			pan = Vector2.ZERO
			_pan_home = _zoom_goal >= 0.0
		queue_redraw()
	if _pan_shift.length() > 0.5:
		var step := _pan_shift * f
		pan += step
		_pan_shift -= step
		queue_redraw()


func set_view_rect(r: Rect2) -> void:
	if r != view_rect:
		view_rect = r
		queue_redraw()


## Oyun saati: istasyon yorungede doner, gezegenler gunden gune ilerler.
func set_clock(ticks: float) -> void:
	clock_ticks = ticks
	queue_redraw()


## "YYYY-AA-GG" -> Julyen gunu (oglen degil, gece yarisi).
static func jd_of(date: String) -> float:
	var p := date.split("-")
	if p.size() != 3:
		return J2000
	var y := int(p[0])
	var m := int(p[1])
	var d := int(p[2])
	if m <= 2:
		y -= 1
		m += 12
	var a := y / 100
	var b := 2 - a + a / 4
	return floorf(365.25 * (y + 4716)) + floorf(30.6001 * (m + 1)) + d + b - 1524.5


func jd_now() -> float:
	return epoch_jd + clock_ticks / 1440.0


## Gezegenin ekliptik konumu (AU, x ve y), Julyen gunune gore.
static func planet_pos(i: int, jd: float) -> Vector2:
	var pl: Dictionary = PLANETS[i]
	var el: Array = pl["el"]
	var rt: Array = pl["rate"]
	var t := (jd - J2000) / 36525.0
	var a: float = el[0] + rt[0] * t
	var e: float = el[1] + rt[1] * t
	var inc := deg_to_rad(el[2] + rt[2] * t)
	var lon: float = el[3] + rt[3] * t
	var peri: float = el[4] + rt[4] * t
	var node := deg_to_rad(el[5] + rt[5] * t)
	var w := deg_to_rad(peri) - node
	var mean := deg_to_rad(fposmod(lon - peri + 180.0, 360.0) - 180.0)
	var ecc := mean + e * sin(mean)
	for _k in 6:
		ecc -= (ecc - e * sin(ecc) - mean) / (1.0 - e * cos(ecc))
	var xp := a * (cos(ecc) - e)
	var yp := a * sqrt(1.0 - e * e) * sin(ecc)
	var x := (cos(w) * cos(node) - sin(w) * sin(node) * cos(inc)) * xp \
		+ (-sin(w) * cos(node) - cos(w) * sin(node) * cos(inc)) * yp
	var y := (cos(w) * sin(node) + sin(w) * cos(node) * cos(inc)) * xp \
		+ (-sin(w) * sin(node) + cos(w) * cos(node) * cos(inc)) * yp
	return Vector2(x, y)


## Ay'in Dunya'dan gorunen evresi. elong: Ay ile Gunes arasindaki ekliptik
## boylam farki (derece, 0 = yeni ay, 180 = dolunay); light: Gunes'in gorus
## uzayindaki yonu (x sag, y yukari, z bakana dogru; kuzey yarimkureden).
static func moon_phase(jd: float) -> Dictionary:
	return phase_of(moon_dir(jd).angle() - sun_lon(jd))


## Gunes'in Dunya'dan ekliptik boylami (radyan).
static func sun_lon(jd: float) -> float:
	var ep := planet_pos(2, jd)
	return atan2(-ep.y, -ep.x)


## Bilgisayarin saatine gore bugunun Julyen gunu.
static func real_jd() -> float:
	return Time.get_unix_time_from_system() / 86400.0 + 2440587.5


## Evre, Ay ile Gunes'in boylam farkindan (radyan).
static func phase_of(elong: float) -> Dictionary:
	var e := fposmod(rad_to_deg(elong), 360.0)
	var er := deg_to_rad(e)
	var name := "Yeni Ay"
	for b in [[6.0, "Yeni Ay"], [84.0, "Büyüyen hilal"], [96.0, "İlk dördün"], [174.0, "Büyüyen şişkin Ay"],
			[186.0, "Dolunay"], [264.0, "Küçülen şişkin Ay"], [276.0, "Son dördün"], [354.0, "Küçülen hilal"]]:
		if e < float(b[0]):
			name = String(b[1])
			break
	const DEG_PER_DAY := 360.0 / 29.530589
	var to_full := fposmod(180.0 - e, 360.0) / DEG_PER_DAY
	var to_new := fposmod(360.0 - e, 360.0) / DEG_PER_DAY
	return { "elong": e, "illum": (1.0 - cos(er)) * 0.5, "name": name,
		"to_full": to_full, "to_new": to_new, "light": Vector3(sin(er), 0.0, -cos(er)) }


## Ay'in Dunya'dan yonu (ekliptik boylam, kaba formul; birim vektor).
static func moon_dir(jd: float) -> Vector2:
	var d := jd - J2000
	var lon := 218.316 + 13.176396 * d + 6.289 * sin(deg_to_rad(134.963 + 13.064993 * d))
	var r := deg_to_rad(lon)
	return Vector2(cos(r), sin(r))


## Gosterilen tarihte Ay'in boylami (radyan): oyun ile gercek tarih arasi gecisli.
func _moon_ang() -> float:
	var g := moon_dir(jd_now()).angle()
	if _date_k <= 0.0:
		return g
	return lerp_angle(g, moon_dir(real_jd()).angle(), smoothstep(0.0, 1.0, _date_k))


## Gosterilen tarihte Gunes'in boylami (radyan).
func _sun_ang() -> float:
	var g := sun_lon(jd_now())
	if _date_k <= 0.0:
		return g
	return lerp_angle(g, sun_lon(real_jd()), smoothstep(0.0, 1.0, _date_k))


func _ensure_moon() -> void:
	if _moon_disc != null:
		return
	var mat := ShaderMaterial.new()
	mat.shader = load("res://game/moon_disc.gdshader")
	mat.set_shader_parameter("color_tex", load("res://game/base3d/space/moon_color.png"))
	mat.set_shader_parameter("height_tex", load("res://game/base3d/space/moon_height.png"))
	mat.set_shader_parameter("star_tex", load("res://game/base3d/space/stars.png"))
	_moon_disc = ColorRect.new()
	_moon_disc.material = mat
	_moon_disc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_moon_disc.visible = false
	add_child(_moon_disc)
	_moon_cap = Label.new()
	_moon_cap.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_moon_cap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_moon_cap.add_theme_font_size_override("font_size", FONT_EDGE)
	_moon_cap.add_theme_color_override("font_color", C_TEXT)
	_moon_cap.add_theme_color_override("font_outline_color", Color.BLACK)
	_moon_cap.add_theme_constant_override("outline_size", 6)
	_moon_cap.visible = false
	add_child(_moon_cap)


## Yapiskan dugme: basiliyken secili gorunur, yazi degismez.
func _moon_button(cb: Callable) -> Button:
	var b := Button.new()
	b.toggle_mode = true
	b.add_theme_font_size_override("font_size", FONT_EDGE)
	b.focus_mode = Control.FOCUS_NONE
	b.pressed.connect(cb)
	add_child(b)
	return b


## Gercek tarih ile oyun tarihi arasinda gecer. YALNIZCA GORUNTU: butun
## gunes sistemi (gezegenler, Ay, Gunes yonu) gosterilen tarihe kayar; oyunun
## saati, yolculuklar ve evre hesabi (main sim.tick'ten) hic etkilenmez.
func toggle_real_date() -> void:
	_date_goal = 0.0 if _date_goal > 0.5 else 1.0
	date_changed.emit(_date_goal > 0.5)


## Bilgisayarin saatine gore bugun: "20 Aralık 2026".
static func real_date_text() -> String:
	var t := Time.get_date_dict_from_system()
	return "%d %s %d" % [t["day"], MONTHS[int(t["month"]) - 1], t["year"]]


func showing_real_date() -> bool:
	return _date_goal > 0.5


## Oyun tarihine hemen doner (istasyona/gemiye gecince, harita kapaninca).
func reset_date() -> void:
	if _date_k == 0.0 and _date_goal == 0.0:
		return
	_date_k = 0.0
	_date_goal = 0.0
	date_changed.emit(false)
	if _mz > 0.0:
		_layout_moon()
	queue_redraw()


## Gosterilen tarih (Julyen gunu): oyun ile gercek tarih arasinda, gecis
## boyunca gezegenler hizla yeni yerlerine akar.
func shown_jd() -> float:
	if _date_k <= 0.0:
		return jd_now()
	return lerpf(jd_now(), real_jd(), smoothstep(0.0, 1.0, _date_k))


## Buyuk Ay: haritadaki yerinden gorunen alanin ortasina buyur; alti evre yazisi.
func _layout_moon() -> void:
	if _moon_disc == null:
		return
	var nr: Array = node_rect("moon")
	var rad := float(nr[1])
	var on := _mz > 0.0 and rad > 3.0
	_moon_disc.visible = on
	_moon_cap.visible = on and _mz >= 0.85
	if not on:
		return
	var r := _rect()
	var c: Vector2 = nr[0]
	# Dortgen butun haritayi kaplar (yakin gorunumde uzay her yerde); izdusum
	# merkezi ve odak gorunen alana (r) gore.
	_moon_disc.position = Vector2.ZERO
	_moon_disc.size = size
	var ph := phase_of(_moon_ang() - _sun_ang())
	var mat := _moon_disc.material as ShaderMaterial
	_moon_camera(mat, r, c, rad)
	# Isik Ay'a sabit cercevede (yakin yuz +z): kamera dondukce gunes yerinde kalir.
	mat.set_shader_parameter("light_dir", ph["light"])
	_sun_moon = ph["light"]
	mat.set_shader_parameter("earthshine", 0.012 + 0.03 * (1.0 - float(ph["illum"])))
	mat.set_shader_parameter("reveal", smoothstep(3.0, 14.0, rad))
	var next := "Dolunaya %s" % _days(float(ph["to_full"])) if float(ph["elong"]) < 180.0 \
		else "Yeni Ay'a %s" % _days(float(ph["to_new"]))
	if String(ph["name"]) == "Dolunay" or String(ph["name"]) == "Yeni Ay":
		next = ""
	_moon_cap.text = "%s · %%%d aydınlık%s" % [ph["name"], roundi(float(ph["illum"]) * 100.0),
		"" if next == "" else "\n" + next]
	if _date_goal > 0.5:
		_moon_cap.text = "Bugün, %s\n%s" % [real_date_text(), _moon_cap.text]
	_moon_cap.size = Vector2(r.size.x, 0.0)
	_moon_cap.position = Vector2(r.position.x, c.y + rad + 14.0)
	# Evre yazisi Dunya'dan gorunen yuz icin: donmusken yazilmaz.
	_moon_cap.visible = _moon_cap.visible and _moon_cap.position.y + 60.0 < r.end.y \
		and _moon_off.get_angle() < 0.15 and _moon_q() <= 0.0
	_layout_buttons()


## Sag ustte: Gercek tarih her zaman, altinda Dunya'dan gorunum yalnizca buyuk Ay'da.
func _layout_buttons() -> void:
	if _btn_date == null:
		return
	var r := _rect()
	var y := r.position.y + 12.0
	_btn_view.visible = _mz > 0.0 and _moon_disc != null and _moon_disc.visible and moon_orbit_ok()
	_btn_date.set_pressed_no_signal(_date_goal > 0.5)
	_btn_view.set_pressed_no_signal(_view_goal > 0.5)
	for b in [_btn_date, _btn_view]:
		var bt := b as Button
		if not bt.visible:
			continue
		bt.size = bt.get_combined_minimum_size()
		bt.position = Vector2(r.end.x - bt.size.x - 12.0, y)
		y += bt.size.y + 8.0


## Ay ekranin yeterince buyuk bir kismini kapliyor mu (etrafinda donulebilir)?
func moon_orbit_ok() -> bool:
	if _mz <= 0.0 or level != Level.MOON or _moon_disc == null or not _moon_disc.visible:
		return false
	var r := _rect()
	return _moon_q() > 0.0 or 2.0 * float(node_rect("moon")[1]) >= ORBIT_MIN * minf(r.size.x, r.size.y)


## Kamerayi Ay'in etrafinda surukleme kadar dondurur (Ay merkezde kalir):
## saga surukleme Ay'i saga, asagi surukleme kuzeyi asagi getirir.
func orbit_moon(rel: Vector2) -> void:
	_moon_off = (_moon_off * Quaternion(Vector3.UP, -rel.x * ORBIT_RATE)
		* Quaternion(Vector3.RIGHT, -rel.y * ORBIT_RATE)).normalized()
	_layout_moon()
	queue_redraw()


## Ay kamerasi (Ay yaricapi birimi, Ay'a sabit cerceve: +z yakin yuz, +y kuzey).
## Uzakta: Ay haritadaki boyuyla, merkezine bakar. Donus basladiginda yorunge
## yonu (dogu) ekranin ustune yuvarlanir. MZ_B0'dan sonra alcalir ve ufka
## egilir: ufuk ekranin ust ucte birinde, Ay altta, ustte uzay.
func _moon_camera(mat: ShaderMaterial, r: Rect2, c: Vector2, rad: float) -> void:
	var focal := r.size.y * 0.5 / tan(deg_to_rad(MOON_FOV) * 0.5)
	var q := _moon_q()
	var rad0 := rad * pow(_moon_fill_ratio(), maxf(MZ_B0 - _mz, 0.0)) if _mz < MZ_B0 else rad
	var d0 := 1.0 / sin(atan(rad0 / focal))
	var d := d0
	if _mz > MZ_B0:
		d = exp(lerpf(log(d0), log(MOON_LOW), q))
	elif _mz < MZ_B0:
		d = 1.0 / sin(atan(rad / focal))
	var tilt := 0.0
	if q > 0.0:
		# Ufuk merkezden FOV/6 yukarida: gorunen alanin ust ucte birinde.
		var target := PI * 0.5 - acos(1.0 / d) - deg_to_rad(MOON_FOV) / 6.0
		tilt = clampf(target, 0.0, PI * 0.5) * smoothstep(0.0, 0.3, q)
	# Ustten bakis: kamera Ay'in kuzeyinde, ekranin sagi/ustu haritanin ekliptik
	# x/y yonu (Ay'a sabit cercevede yalniz Ay'in boylamina bagli). Dunya'dan
	# bakis birim donus. Uzerine kullanicinin donusu.
	var m := _moon_ang()
	var top := Basis(Vector3(sin(m), 0.0, -cos(m)), Vector3(-cos(m), 0.0, -sin(m)), Vector3(0.0, 1.0, 0.0))
	var qb := Quaternion(top).slerp(Quaternion.IDENTITY, smoothstep(0.0, 1.0, _view_k))
	var bas := Basis(qb * _moon_off)
	var right := bas.x
	var up0 := bas.y
	var cdir := bas.z
	var fwd := -cdir * cos(tilt) + up0 * sin(tilt)
	var up := cdir * sin(tilt) + up0 * cos(tilt)
	# Bakis: once yukari ekseni etrafinda sapma, sonra sag eksen etrafinda egim.
	var f1 := fwd * cos(_look.x) + right * sin(_look.x)
	var r1 := right * cos(_look.x) - fwd * sin(_look.x)
	var f2 := f1 * cos(_look.y) + up * sin(_look.y)
	var u2 := up * cos(_look.y) - f1 * sin(_look.y)
	var ctr := c.lerp(r.get_center(), smoothstep(0.0, 0.3, q))
	_cam_right = r1
	_cam_up = u2
	mat.set_shader_parameter("cam_pos", cdir * d)
	mat.set_shader_parameter("earth_tint", smoothstep(0.0, 1.0, _view_k))
	mat.set_shader_parameter("cam_right", r1)
	mat.set_shader_parameter("cam_up", u2)
	mat.set_shader_parameter("cam_fwd", f2)
	mat.set_shader_parameter("focal", focal)
	mat.set_shader_parameter("center_px", ctr)
	mat.set_shader_parameter("rect_px", size)
	mat.set_shader_parameter("space", smoothstep(0.0, 0.35, q))
	mat.set_shader_parameter("detail", smoothstep(0.3, 1.0, q))


static func _days(d: float) -> String:
	if d < 1.0:
		return "%d saat" % maxi(roundi(d * 24.0), 1)
	return "%d gün" % roundi(d)


func _rect() -> Rect2:
	return view_rect if view_rect.size.x > 10.0 and view_rect.size.y > 10.0 else Rect2(Vector2.ZERO, size)


func _center0() -> Vector2:
	return _rect().get_center() + _auto_pan() + pan


func _scale0() -> float:
	return _base_scale(level) * mag


## Ay odaginda harita Ay'in cevresinde buyur ve Ay ortaya kayar.
func _center() -> Vector2:
	var c0 := _center0()
	var m := _moon_mag()
	if m == 1.0:
		return c0
	var ma := _moon_ang()
	var f := c0 + Vector2(cos(ma), -sin(ma)) * MOON_DIST_KM * _scale0()
	var goal := _rect().get_center() - Vector2(0.0, FONT_EDGE * 1.6)
	var g := f.lerp(goal, smoothstep(0.0, 0.35, _mz))
	return g + (c0 - f) * m


func _scale() -> float:
	return _scale0() * _moon_mag()


## Seviyenin olcegi: EARTH/MOON'da km basina, digerlerinde AU basina piksel.
func _base_scale(l: int) -> float:
	var half := minf(_rect().size.x, _rect().size.y) * 0.5
	match l:
		Level.EARTH:
			return half * 0.5 / EARTH_KM
		Level.MOON:
			return half * 0.86 / MOON_DIST_KM
		Level.SYSTEM:
			return half * 0.95 / sqrt(LEVEL_AU[l])
	return half * 0.95 / LEVEL_AU[l]


## Gunes'ten uzaklik (AU) -> ekranda yaricap (piksel).
func _radial(au: float) -> float:
	if level == Level.BELT or level == Level.SYSTEM:
		return pow(au, _radial_exp()) * _scale()
	return au * _scale()


## AU (ekliptik, y yukari) -> ekran.
func _au_to_screen(p: Vector2) -> Vector2:
	var r := p.length()
	if r < 0.000001:
		return _center()
	return _center() + Vector2(p.x, -p.y) / r * _radial(r)


## Ekrandaki simge boyu (dokunulacak kadar buyuk).
func _icon() -> float:
	return clampf(minf(_rect().size.x, _rect().size.y) * 0.03, 11.0, 20.0)


func _planet_px(i: int) -> float:
	return clampf(minf(_rect().size.x, _rect().size.y) / 110.0, 2.5, 7.0) * float(PLANETS[i]["size"])


## Dunya'nin ekrandaki yeri. Gunes sisteminde Gunes'e cok yakin kalirsa
## simgeler okunabilsin diye disari itilir.
func _earth_screen() -> Vector2:
	match level:
		Level.EARTH, Level.MOON:
			return _center()
	var e := _au_to_screen(planet_pos(2, shown_jd()))
	var c := _center()
	var min_d := _icon() * 3.0
	if e.distance_to(c) < min_d:
		e = c + (e - c).normalized() * min_d
	return e


## Istasyonun alcak yorungedeki acisi: Gunes ekranin saginda; yorunge
## dongusunun golge kismi (Fixed: 55 dk gunes, 35 dk golge) Dunya'nin arkasi.
func _station_angle() -> float:
	var period := float(Fixed.ORBIT_TICKS)
	var shade_mid := (Fixed.ORBIT_SUNLIT_TICKS + period) * 0.5
	return TAU * fposmod(clock_ticks, period) / period + PI - TAU * shade_mid / period


## Dugum bu seviyede gorunur mu?
func shown(id: String) -> bool:
	var n: Dictionary = _nodes.get(id, {})
	if n.is_empty():
		return false
	match String(n.get("kind", "")):
		"nea":
			return level == Level.BELT
		"ship":
			if not shown(String(n.get("at", "station"))):
				return false
			return not n.has("to") or shown(String(n["to"]))
	if id == "moon":
		return level != Level.EARTH
	return true


## Dugumun ekran konumu ve yaricapi (gorunmuyorsa yaricap 0).
func node_rect(id: String) -> Array:
	if not shown(id):
		return [Vector2(-9999, -9999), 0.0]
	var n: Dictionary = _nodes.get(id, {})
	var ic := _icon()
	var s := _scale()
	match String(n.get("kind", "")):
		"nea":
			# Aday Dunya yorungesinin biraz disinda; yesil pencerenin ortasinda
			# Dunya'nin hizasinda (phase 0), yarim periyotta Gunes'in ardinda.
			var ph := float(n.get("phase", 0.0))
			var delta := (ph - (1.0 if ph > 0.5 else 0.0)) * TAU
			var ep := planet_pos(2, shown_jd())
			var ang := ep.angle() + delta
			var a := 1.3 + 0.17 * int(n.get("slot", 0))
			return [_au_to_screen(Vector2(cos(ang), sin(ang)) * a), ic * 0.85]
		"ship":
			return [_ship_pos(n), ic * 0.55]
	var e := _earth_screen()
	match id:
		"earth":
			match level:
				Level.EARTH, Level.MOON:
					# Uzaklasirken simge boyunun altina inmez: kusaga geciste boy sicramaz.
					return [e, maxf(EARTH_KM * s, ic)]
			return [e, ic]
		"station":
			match level:
				Level.EARTH:
					var ang := _station_angle()
					return [e + Vector2(cos(ang), -sin(ang)) * maxf(EARTH_KM * s * 1.2, ic * 2.0), maxf(ic * 1.1, 14.0)]
				Level.MOON:
					return [e + Vector2(-1.6, -1.3) * ic * 1.6, ic]
			return [e + Vector2(-2.2, -1.5) * ic, ic * 0.9]
		"moon":
			if level == Level.MOON:
				var ma := _moon_ang()
				return [e + Vector2(cos(ma), -sin(ma)) * MOON_DIST_KM * s, maxf(MOON_KM * s, 2.0)]
			return [e + Vector2(2.4, 0.4) * ic, ic * 0.75]
	return [Vector2(-9999, -9999), 0.0]


## Gemi: yoldaysa iki dugum arasinda (t), duraktaysa dugumun solunda sirayla.
func _ship_pos(n: Dictionary) -> Vector2:
	var a: Array = node_rect(String(n.get("at", "station")))
	if n.has("to"):
		var b: Array = node_rect(String(n["to"]))
		var dir: Vector2 = ((b[0] as Vector2) - (a[0] as Vector2)).normalized()
		return (a[0] as Vector2).lerp(b[0], float(n.get("t", 0.0))) + Vector2(dir.y, -dir.x) * 16.0
	var slot := int(n.get("slot", 0))
	return (a[0] as Vector2) + Vector2(-(float(a[1]) + _icon() * 1.4 + slot * _icon() * 1.6), _icon() * 0.6)


func _draw() -> void:
	var w := size.x
	var h := size.y
	draw_rect(Rect2(Vector2.ZERO, size), C_BG)
	for st in _stars:
		draw_circle(Vector2(st.x * w, st.y * h), 1.6, Color(0.75, 0.8, 1.0, 0.55))
	var font := get_theme_default_font()
	_labels.clear()
	_late_labels.clear()
	# Buyuk Ay Dunya'dan (ya da donmus) bakarken duz harita katmani (yorunge,
	# hatlar, dugumler) o bakisa uymaz: gizlenir; Gunes ve Dunya yonu
	# kameradan izdusurulen oklarla gosterilir.
	if _mz > 0.5 and (_view_k > 0.15 or _moon_off.get_angle() > 0.05):
		_draw_moon_dirs(font)
		return
	match level:
		Level.EARTH:
			_draw_earth_big(font)
		Level.MOON:
			_draw_moon_level(font)
		_:
			_draw_solar(font)
	for edge in _edges:
		_draw_edge(font, edge)
	for id in _nodes.keys():
		var k := String(_nodes[id].get("kind", ""))
		if k != "ship" and shown(String(id)):
			_draw_node(font, String(id))
	for id in _nodes.keys():
		if String(_nodes[id].get("kind", "")) == "ship" and shown(String(id)):
			_draw_ship(font, String(id))
	for l in _late_labels:
		_label(font, String(l[0]), l[1], FONT_TINY, l[2])


## Dunya seviyesi: Gunes sagda; yorunge halkasi, Gunes yonu ve istasyonun
## adi (doner simgenin yaninda Dunya'ya binerdi: sol ustte sabit durur).
func _draw_earth_big(font: Font) -> void:
	var e: Array = node_rect("earth")
	var ring := float(e[1]) * 1.2
	draw_arc(e[0], ring, 0.0, TAU, 128, Color(0.45, 0.7, 1.0, 0.3), 2.0, true)
	var r := _rect()
	var label := "Güneş →"
	var tw := font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_EDGE).x
	draw_string(font, Vector2(r.end.x - tw - 8.0, r.end.y - 12.0), label, HORIZONTAL_ALIGNMENT_LEFT, -1,
		FONT_EDGE, Color(1.0, 0.86, 0.45, 0.85))
	var st: Dictionary = _nodes.get("station", {})
	if st.is_empty():
		return
	var at := r.position + Vector2(16.0, 30.0)
	var d := 9.0
	draw_colored_polygon(PackedVector2Array([at + Vector2(d, -d - 8), at + Vector2(2 * d, -8),
		at + Vector2(d, d - 8), at + Vector2(0, -8)]), C_ACCENT)
	draw_string(font, at + Vector2(2 * d + 10.0, 2.0), String(st["label"]), HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_NODE, C_TEXT)
	var sub := String(st.get("sub", ""))
	if sub != "":
		draw_string(font, at + Vector2(2 * d + 10.0, 32.0), sub, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_EDGE, C_DIM)


## Dunya ve Ay seviyesi: gercek oranlar; Ay'in yorungesi.
func _draw_moon_level(font: Font) -> void:
	var e: Array = node_rect("earth")
	draw_arc(e[0], MOON_DIST_KM * _scale(), 0.0, TAU, 160, C_ORBIT, 1.5, true)
	# Gunes yonu: gorunen alanin kenarinda ok ve yazi (Ay'in aydinlik yuzu bu yana bakar).
	# Ay buyuyunce isigi zaten gosterir; yazi evre yazisiyla cakismasin.
	if _mz > 0.5:
		return
	var sa := _sun_ang()
	_draw_dir_arrow(font, Vector2(cos(sa), -sin(sa)), "Güneş", Color(1.0, 0.86, 0.45, 0.85))


## Buyuk Ay'da Gunes ve Dunya yonleri: Ay'a sabit cercevedeki yon kameranin
## ekran eksenlerine izdusurulur. Yon bakis ekseninde kalirsa (Dunya'dan
## bakista Dunya arkada) ok cizilmez.
func _draw_moon_dirs(font: Font) -> void:
	for e in [[_sun_moon, "Güneş", Color(1.0, 0.86, 0.45, 0.85)],
			[Vector3(0.0, 0.0, 1.0), "Dünya", Color(0.55, 0.78, 1.0, 0.85)]]:
		var v: Vector3 = e[0]
		var d := Vector2(v.dot(_cam_right), -v.dot(_cam_up))
		if d.length() < 0.2:
			continue
		# Gorunen alan dar olabilir (yan cubuklar): oklar haritanin saginin
		# kenarina kadar gider, buyuk Ay'in altinda kalmaz.
		var vr := _rect()
		_draw_dir_arrow(font, d.normalized(), String(e[1]), e[2],
			Rect2(vr.position, Vector2(size.x - vr.position.x - 8.0, vr.size.y)))


## Gorunen alanin kenarinda, merkezden dir yonunde ok ve yazi.
func _draw_dir_arrow(font: Font, dir: Vector2, label: String, col: Color, area := Rect2()) -> void:
	var r := (_rect() if area.size == Vector2.ZERO else area).grow(-34.0)
	var c := r.get_center()
	var t := INF
	if absf(dir.x) > 0.001:
		t = minf(t, (r.size.x * 0.5) / absf(dir.x))
	if absf(dir.y) > 0.001:
		t = minf(t, (r.size.y * 0.5) / absf(dir.y))
	var tip := c + dir * t
	var side := Vector2(-dir.y, dir.x)
	draw_colored_polygon(PackedVector2Array([tip + dir * 12.0, tip - dir * 8.0 + side * 10.0,
		tip - dir * 8.0 - side * 10.0]), col)
	# Yazi okun yaninda (yatay okta ustunde, dikeyde solunda): ortadaki
	# buyuk Ay'in altinda kalmaz.
	var ts := font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_EDGE)
	var mid := tip - dir * 4.0 + (Vector2(0.0, -ts.y) if absf(dir.x) >= absf(dir.y) else Vector2(-ts.x * 0.5 - 22.0, 0.0))
	mid.x = clampf(mid.x, r.position.x + ts.x * 0.5, r.end.x - ts.x * 0.5)
	var lp := mid - ts * 0.5 + Vector2(0.0, ts.y * 0.75)
	draw_string(font, lp, label, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_EDGE, col)


## Gunes sistemi (BELT ve SYSTEM): Gunes, yorungeler, kusak, gezegenler.
func _draw_solar(font: Font) -> void:
	var c := _center()
	var jd := shown_jd()
	for i in PLANETS.size():
		draw_arc(c, _radial(float(PLANETS[i]["el"][0])), 0.0, TAU, 160, C_ORBIT, 1.2, true)
	for b in _belt:
		var p := c + Vector2(cos(b.y), -sin(b.y)) * _radial(b.x)
		if _rect().grow(20.0).has_point(p):
			draw_circle(p, 1.3, Color(0.7, 0.62, 0.5, 0.5))
	# Gunes: gercekten kucuk ama parlak.
	var sun_r := clampf(minf(_rect().size.x, _rect().size.y) * 0.022, 5.0, 12.0)
	draw_circle(c, sun_r * 2.4, Color(1.0, 0.8, 0.3, 0.08))
	draw_circle(c, sun_r * 1.6, Color(1.0, 0.82, 0.35, 0.18))
	draw_circle(c, sun_r, Color(1.0, 0.9, 0.55))
	for i in PLANETS.size():
		if String(PLANETS[i]["id"]) == "earth":
			continue    # Dunya simge kumesiyle cizilir
		var p := _au_to_screen(planet_pos(i, jd))
		if not _rect().grow(40.0).has_point(p):
			continue
		var pr := _planet_px(i)
		if p.distance_to(c) < sun_r + pr + 2.0:
			continue    # Gunes'in icinde kalir
		_draw_planet(i, p, pr)
		if p.distance_to(c) > sun_r + 20.0:
			_late_labels.append([String(PLANETS[i]["name"]), p + Vector2(0, pr + 20.0), C_DIM])
	_late_labels.append(["asteroit kuşağı", c + Vector2(0, -_radial(2.75) + 6.0), Color(0.75, 0.66, 0.52, 0.85)])


func _draw_planet(i: int, p: Vector2, r: float) -> void:
	var col: Color = PLANETS[i]["color"]
	var id := String(PLANETS[i]["id"])
	if id == "saturn":
		draw_set_transform(p, -0.35, Vector2(1.0, 0.38))
		draw_arc(Vector2.ZERO, r * 2.1, 0.0, TAU, 48, Color(0.85, 0.78, 0.6, 0.8), 2.0, true)
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	draw_circle(p, r, col)
	if id == "jupiter":
		for k in [-0.35, 0.1, 0.45]:
			draw_line(p + Vector2(-r * 0.9, r * k), p + Vector2(r * 0.9, r * k), col.darkened(0.25), maxf(r * 0.16, 1.0))
	if id == "mars":
		draw_circle(p + Vector2(0, -r * 0.75), r * 0.3, Color(0.95, 0.92, 0.9))


func _draw_edge(font: Font, edge: Dictionary) -> void:
	if level == Level.EARTH or level == Level.SYSTEM:
		return
	if not shown(String(edge["a"])) or not shown(String(edge["b"])):
		return
	# Ay seviyesinde yalniz Ay hatti, kusakta yalniz aday hatlari: Dunya hatti
	# istasyonun dibinde kalir.
	var to_kind := String(_nodes.get(edge["b"], {}).get("kind", ""))
	if String(edge["b"]) == "earth" or (level == Level.BELT and to_kind != "nea"):
		return
	var a: Array = node_rect(String(edge["a"]))
	var b: Array = node_rect(String(edge["b"]))
	var dir: Vector2 = ((b[0] as Vector2) - (a[0] as Vector2)).normalized()
	var p0: Vector2 = a[0] + dir * (float(a[1]) + 6.0)
	var p1: Vector2 = b[0] - dir * (float(b[1]) + 6.0)
	var state := String(edge["state"])
	var col := C_OK if state == "open" else (C_ACCENT if state == "window" else C_LOCKED)
	if state == "open" or state == "home":
		draw_line(p0, p1, col, 3.0, true)
	else:
		draw_dashed_line(p0, p1, col, 3.0, 14.0, true)
	if level != Level.MOON:
		return
	var text := String(edge["label"])
	if text == "":
		return
	var perp := Vector2(-dir.y, dir.x)
	if perp.y > 0.0:
		perp = -perp
	var mid := (p0 + p1) * 0.5 + perp * 22.0
	_centered(font, text, mid, FONT_EDGE, C_DIM if state != "window" else C_ACCENT)


func _draw_node(font: Font, id: String) -> void:
	var n: Dictionary = _nodes[id]
	var r: Array = node_rect(id)
	var c: Vector2 = r[0]
	var rad := float(r[1])
	# Ay odaginda buyuk Ay (shader) simgenin, halkanin ve adin yerini alir.
	if id == "moon" and _mz > 0.0 and rad > 10.0:
		return
	var big := level == Level.EARTH and id == "earth"
	match id:
		"earth":
			_draw_earth_disc(c, rad, big)
		"station":
			var pts := PackedVector2Array([c + Vector2(0, -rad), c + Vector2(rad, 0),
				c + Vector2(0, rad), c + Vector2(-rad, 0)])
			draw_colored_polygon(pts, C_ACCENT)
			if level == Level.MOON:
				draw_line(c, node_rect("earth")[0], Color(C_ACCENT, 0.5), 1.5, true)
		_ when String(n.get("kind", "")) == "nea":
			_draw_rock(c, rad, String(n["state"]))
		"moon":
			draw_circle(c, rad, Color(0.62, 0.63, 0.65))
			if rad > 6.0:
				draw_circle(c + Vector2(-rad * 0.3, -rad * 0.25), rad * 0.2, Color(0.45, 0.46, 0.48))
				draw_circle(c + Vector2(rad * 0.35, rad * 0.3), rad * 0.15, Color(0.48, 0.49, 0.51))
			if level == Level.MOON:
				draw_arc(c, maxf(rad, 2.0) + 9.0, 0.0, TAU, 32, Color(0.8, 0.82, 0.86, 0.5), 1.5, true)
		_:
			draw_circle(c, rad, Color(0.5, 0.5, 0.5))
	if id == selected:
		draw_arc(c, maxf(rad, 6.0) + 10.0, 0.0, TAU, 64, C_ACCENT, 3.0, true)
	elif level == Level.MOON and id == "earth":
		draw_arc(c, maxf(rad, 3.0) + 9.0, 0.0, TAU, 32, Color(0.5, 0.75, 1.0, 0.5), 1.5, true)

	# Ad ve alt satir. Dunya seviyesinde Dunya'nin adi icinde, istasyonun saginda.
	var label := String(n["label"])
	var sub := String(n.get("sub", ""))
	var col := C_OK if String(n["state"]) == "open" else (C_ACCENT if String(n["state"]) == "window" else C_DIM)
	var fs := FONT_NODE if level <= Level.MOON else FONT_TINY
	if id == "station" and level == Level.EARTH:
		return    # adi sol ustte (_draw_earth_big)
	if big:
		_centered(font, label, c + Vector2(0, 10.0), FONT_NODE, C_TEXT)
		return
	if level >= Level.BELT and (id == "earth" or id == "moon"):
		return    # kume tek etiketle: istasyonun ustu
	if id == "station":
		# Dunya'nin yaninda: ad simgenin ustunde, Dunya'nin adina binmesin.
		_label(font, label, Vector2(c.x, c.y - rad - (12.0 if fs == FONT_TINY else 40.0)), fs, C_TEXT)
		if sub != "" and level <= Level.MOON:
			_label(font, sub, Vector2(c.x, c.y - rad - 12.0), FONT_EDGE, C_DIM)
		return
	var y := c.y + maxf(rad, 3.0) + (30.0 if fs == FONT_NODE else 20.0)
	if not _label(font, label, Vector2(c.x, y), fs, C_TEXT) and id != selected:
		return
	if sub != "" and (level <= Level.MOON or id == selected):
		_label(font, sub, Vector2(c.x, y + fs + 2.0), FONT_EDGE if level <= Level.MOON else FONT_TINY, col)


## Dunya: okyanus, kitalar; buyukken gece yarisi (Gunes sagda) ve atmosfer.
func _draw_earth_disc(c: Vector2, rad: float, big: bool) -> void:
	draw_circle(c, rad, Color(0.07, 0.24, 0.5))
	if rad > 6.0:
		draw_circle(c + Vector2(-rad * 0.3, -rad * 0.2), rad * 0.35, Color(0.14, 0.36, 0.2))
		draw_circle(c + Vector2(rad * 0.35, rad * 0.25), rad * 0.25, Color(0.16, 0.38, 0.22))
	if big:
		var night := PackedVector2Array()
		for i in 33:
			var a := PI * 0.5 + PI * i / 32.0
			night.append(c + Vector2(cos(a), sin(a)) * rad)
		draw_colored_polygon(night, Color(0.0, 0.01, 0.04, 0.55))
		draw_arc(c, rad, 0.0, TAU, 128, Color(0.5, 0.75, 1.0, 0.6), 3.0, true)


## Duzensiz kahverengi kaya; istasyon kuruluysa ustunde turuncu bir elmas.
func _draw_rock(c: Vector2, rad: float, state: String) -> void:
	var pts := PackedVector2Array()
	var bumps := [1.0, 0.82, 0.95, 0.74, 1.05, 0.86, 0.98, 0.78, 0.92]
	for i in bumps.size():
		var a := TAU * i / bumps.size()
		pts.append(c + Vector2(cos(a), sin(a)) * rad * float(bumps[i]))
	var dim := state == "locked"
	draw_colored_polygon(pts, Color(0.5, 0.4, 0.3) if not dim else Color(0.36, 0.3, 0.24))
	draw_circle(c + Vector2(-rad * 0.25, -rad * 0.2), rad * 0.18, Color(0.32, 0.26, 0.2))
	draw_circle(c + Vector2(rad * 0.3, rad * 0.25), rad * 0.13, Color(0.34, 0.28, 0.21))
	if state == "open":
		draw_arc(c, rad + 4.0, 0.0, TAU, 32, Color(C_OK, 0.7), 2.0, true)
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
		draw_arc(c, rad + 10.0, 0.0, TAU, 48, C_ACCENT, 3.0, true)
		var label := String(n["label"])
		_centered(font, label, c + Vector2(0, -rad - 18.0), FONT_EDGE, C_ACCENT)


## Ortali etiket; daha once cizilen bir etikete binerse cizilmez (false).
func _label(font: Font, text: String, at: Vector2, font_size: int, col: Color) -> bool:
	var tw := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	var r := _rect()
	# Kenara yakinsa iceri itilir; cok disaridaysa (Ay odaginda uzaga kayan
	# Dunya) hic cizilmez.
	if at.x < r.position.x - tw or at.x > r.end.x + tw:
		return false
	at.x = clampf(at.x, r.position.x + tw * 0.5 + 4.0, maxf(r.end.x - tw * 0.5 - 4.0, r.position.x + tw * 0.5 + 4.0))
	var box := Rect2(at.x - tw * 0.5, at.y - font_size * 0.8, tw, font_size * 0.95)
	for b in _labels:
		if b.intersects(box):
			return false
	_labels.append(box)
	draw_string(font, Vector2(at.x - tw * 0.5, at.y), text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, col)
	return true


func _centered(font: Font, text: String, at: Vector2, font_size: int, col: Color) -> void:
	var tw := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	draw_string(font, Vector2(at.x - tw * 0.5, at.y), text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, col)


## Dokunulan dugum: en yakin, payi icinde olan. Hicbiri degilse "".
func node_at(p: Vector2) -> String:
	var best := ""
	var best_d := INF
	for id in _nodes.keys():
		if not shown(String(id)):
			continue
		var r: Array = node_rect(String(id))
		var d: float = p.distance_to(r[0])
		if d <= float(r[1]) + TOUCH_PAD and d < best_d:
			best = String(id)
			best_d = d
	return best


## Dokunus ve surukleme fare olaylarindan: dokunmatik ekranda Godot ilk parmagi
## fareye de cevirir (emulate_mouse_from_touch). Iki parmak (kistirma) yalniz
## dokunus olaylarindan; o surerken fare suruklemesi yok sayilir.
func _gui_input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		var st := event as InputEventScreenTouch
		if st.pressed:
			_touches[st.index] = st.position
		else:
			_touches.erase(st.index)
		if _touches.size() >= 2 and not _pinching:
			var ps: Array = _touches.values()
			_pinching = true
			_dragged = true
			_pinch_d0 = maxf((ps[0] as Vector2).distance_to(ps[1]), 1.0)
			_pinch_z0 = _u() if _focus_ok() else zoom
			_pinch_mid = ((ps[0] as Vector2) + (ps[1] as Vector2)) * 0.5
			_zoom_goal = -1.0
			_u_goal = U_NONE
		elif _touches.is_empty():
			_pinching = false
		accept_event()
		return
	if event is InputEventScreenDrag:
		var sd := event as InputEventScreenDrag
		_touches[sd.index] = sd.position
		if _pinching and _touches.size() >= 2:
			var ps: Array = _touches.values()
			var d := maxf((ps[0] as Vector2).distance_to(ps[1]), 1.0)
			_zoom_to(_pinch_z0 - log(d / _pinch_d0) / log(PINCH_PER_LEVEL))
			# Iki parmak birlikte kayinca kamera Ay'in etrafinda doner.
			var mid := ((ps[0] as Vector2) + (ps[1] as Vector2)) * 0.5
			if moon_orbit_ok():
				orbit_moon(mid - _pinch_mid)
			_pinch_mid = mid
		accept_event()
		return
	if event is InputEventMagnifyGesture:
		var mg := event as InputEventMagnifyGesture
		_zoom_goal = -1.0
		_u_goal = U_NONE
		_zoom_to((_u() if _focus_ok() else zoom) - log(maxf(mg.factor, 0.01)) / log(PINCH_PER_LEVEL))
		accept_event()
		return
	var mb := event as InputEventMouseButton
	if mb != null:
		if mb.pressed and (mb.button_index == MOUSE_BUTTON_WHEEL_UP or mb.button_index == MOUSE_BUTTON_WHEEL_DOWN):
			var step := -WHEEL_STEP if mb.button_index == MOUSE_BUTTON_WHEEL_UP else WHEEL_STEP
			if _focus_ok():
				# Ay seciliyken yakinlik Ay'in icine kadar surer.
				var fu := _u_goal if _u_goal > U_NONE else _u()
				_zoom_goal = -1.0
				_u_goal = clampf(fu + step, _moon_idx() - MZ_MAX / MZ_K, levels.size() - 1.0)
				accept_event()
				return
			# Hedef birikir, harita ona ~0,1 sn'de adim adim gider.
			var from := _zoom_goal if _zoom_goal >= 0.0 else zoom
			_zoom_goal = clampf(from + (-WHEEL_STEP if mb.button_index == MOUSE_BUTTON_WHEEL_UP else WHEEL_STEP),
				0.0, levels.size() - 1.0)
			accept_event()
			return
		if mb.button_index == MOUSE_BUTTON_RIGHT:
			if moon_orbit_ok():
				accept_event()
			return
		if mb.button_index != MOUSE_BUTTON_LEFT:
			return
		accept_event()
		if mb.pressed:
			_pressing = true
			_dragged = _pinching
			_press_pos = mb.position
			return
		var tap := _pressing and not _dragged and not _pinching
		_pressing = false
		var mr: Array = node_rect("moon")
		if tap and _mz > 0.2 and _moon_q() <= 0.0 and _moon_disc != null and _moon_disc.visible \
				and mb.position.distance_to(mr[0]) < float(mr[1]):
			# Buyuk Ay'a dokunmak haritaya geri uzaklasir (secim kalir).
			_close_after = true
			_u_goal = _moon_idx()
			return
		if tap:
			var id := node_at(mb.position)
			if id != "":
				node_tapped.emit(id)
		return
	var mm := event as InputEventMouseMotion
	if mm != null and (mm.button_mask & MOUSE_BUTTON_MASK_RIGHT) != 0 and moon_orbit_ok():
		orbit_moon(mm.relative)
		accept_event()
		return
	if mm != null and _pressing and not _pinching:
		if not _dragged and mm.position.distance_to(_press_pos) > DRAG_SLOP:
			_dragged = true
		if _dragged and _moon_q() > 0.02:
			# Yakin Ay gorunumu: surukleme bakisi cevirir.
			_look.x = wrapf(_look.x - mm.relative.x * 0.004, -PI, PI)
			_look.y = clampf(_look.y + mm.relative.y * 0.004, -1.3, 1.3)
			_layout_moon()
		elif _dragged and _mz <= 0.0:
			pan += mm.relative
			_pan_home = false
			_pan_shift = Vector2.ZERO
			queue_redraw()
		accept_event()
