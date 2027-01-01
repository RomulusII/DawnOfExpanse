class_name MapView
extends Control
## [3] Harita (docs/09 §4): Gunes sistemi modeli, TEK 3B sahne ve tek kamera.
## Yalnizca CIZER ve dokunusu bildirir; durum main.gd'den gelir (set_state,
## set_level, set_clock). Simulasyona dokunmaz.
##
## Yerler ortak gok hesabindan (Ephem) gelir; Safak ekrani da onu kullanir.
## Yildizlar ve Gunes sabittir, gezegenler doner; yildizlar yalniz oyuncu
## kamerayi cevirince kayar. Kusak dahil butun cisimler 3B'dir; yazilar,
## simgeler ve hatlar ustte 2B cizilir (_draw).
##
## Yakinlik: kameranin merkeze uzakligi (AU). Dort durak vardir, aralari
## sureklidir; duraklar arasinda merkez Dunya'dan Gunes'e kayar:
##   EARTH  — Dunya buyuk, Safak gercek yorungesinde (golgeye girer).
##   MOON   — Dunya ve Ay gercek oranlarinda ve uzakliginda.
##   BELT   — ic Gunes sistemi, asteroit kusagi, adaylar.
##   SYSTEM — butun gezegenler, gercek uzakliklarinda.
## Ay secilince merkez Ay'a kayar ve ufkuna kadar yaklasilir.
##
## Titreme: sahnenin birimi kameraya gore olceklenir (merkez hep UNIT uzakta)
## ve butun yerler merkeze GORE hesaplanir; Dunya'nin cevresindekiler Gunes'in
## uzakligini hic gormez.
##
## Dugumler: "earth", "station", "moon" (tedarikci), C/M-tipi adaylar
## ("kind": "nea"), guc ussu yerleri ("kind": "power", "km": Dunya'dan
## yukseklik), gemiler ("kind": "ship").

signal node_tapped(id: String)
## Teker, kistirma ya da cubuk durak degistirdi.
signal level_changed(level: int)
## Gosterilen tarih oyun/gercek arasinda degisti (bilgi kutusu yazisi icin).
signal date_changed(real: bool)
## Surekli yakinlik degisti (kaydirma cubugu icin).
signal zoom_changed(zoom: float)

enum Level { EARTH, MOON, BELT, SYSTEM }
const LEVEL_NAMES := ["Dünya", "Dünya ve Ay", "Asteroit kuşağı", "Güneş sistemi"]
## Durakta alanin dar kenarinin yarisina sigan uzunluk (AU).
const LEVEL_HALF := [Ephem.EARTH_KM * 2.3 / Ephem.AU_KM, Ephem.MOON_DIST_KM / 0.84 / Ephem.AU_KM, 3.0, 31.0]

const C_TEXT := Color(0.91, 0.93, 0.96)
const C_DIM := Color(0.62, 0.68, 0.76)
const C_ACCENT := Color(1.0, 0.48, 0.1)
const C_OK := Color(0.5, 0.89, 0.66)
const C_LOCKED := Color(0.62, 0.68, 0.76, 0.35)
const C_ORBIT := Color(0.5, 0.62, 0.88, 0.5)
const FONT_NODE := 30
const FONT_EDGE := 24
const FONT_TINY := 20
const MONTHS := ["Ocak", "Şubat", "Mart", "Nisan", "Mayıs", "Haziran", "Temmuz", "Ağustos",
	"Eylül", "Ekim", "Kasım", "Aralık"]
## Dokunma payi: parmak kucuk dugumu de rahat secebilsin.
const TOUCH_PAD := 40.0
const DIR3D := "res://game/map3d/"
const TEX := "res://game/base3d/space/"

## Tekerlegin bir tiki seviyenin 1/4'u: bir seviyeden digerine 4 tik.
const WHEEL_STEP := 0.25
## Teker ve cubuk hedefe bu hizla yaklasir (~0,1 sn'de buyuk kismi).
const ZOOM_RATE := 22.0
## Iki parmak arasi bu kat acilinca bir seviye yakinlasir (tek hareket).
const PINCH_PER_LEVEL := 2.5
## Bu kadar kayan basis dokunus degil surukleme sayilir.
const DRAG_SLOP := 12.0

const FOV := 40.0
const UNIT := 10.0                     ## merkezin kameradan uzakligi, sahne birimi
const FAR := 4000.0
const PITCH_HOME := 0.92               ## bakisin ekliptige egimi (radyan; ~53 derece)
const PITCH_MAX := 1.56
const TURN_RATE := 0.006               ## piksel basina radyan

const U_RATE := 6.0
const U_NONE := -100.0
const MZ_K := 0.6                      ## bir yakinlik sirasi basina _mz
const MZ_MAX := 1.8                    ## en yakin: Ay'in ufkunda, alcak yorunge
const MZ_B0 := 1.15                    ## buradan sonra kamera ufka egilir
const MOON_LOW := 1.06                 ## en alcak kamera (Ay yaricapi; ~100 km)
const MOON_FILL := 0.62                ## diskin capi / gorunen alanin dar kenari
const ORBIT_MIN := 0.25                ## Ay bundan buyukse "buyuk Ay" sayilir
const VIEW_SEC := 1.2
const DATE_SEC := 2.0
const BELT_COUNT := 2200
const SKY_REST := 0.7257               ## hizli oyunda Safak'in halkadaki sabit yeri (BaseView.SKY_A0)

## id -> { label, short?, sub, state, kind?, slot?, period?, offset? }
##   state: "open" | "window" | "locked" | "home"
var _nodes: Dictionary = {}
## [{ a, b, label, state }]
var _edges: Array = []
var selected := ""
var level: int = Level.EARTH
## Acik seviyeler (sirali) ve aralarinda surekli yakinlik: zoom bu listede
## kesirli sira (0 = en yakin). Gorunen seviye en yakin tam sira.
var levels: Array = [Level.EARTH]
var zoom := 0.0
## Kamera: ekliptik kuzeyi yukarida; yaw kuzey ekseni etrafinda.
var yaw := 0.0
var pitch := PITCH_HOME
## Kullanicinin kaydirmasi (piksel).
var pan := Vector2.ZERO
var _zoom_goal := -1.0          ## teker/cubuk: bu siraya yumusak gecis
var _pan_home := false          ## merkeze yumusak donus
var _turn_home := false         ## K: bakis da baslangica doner
var _pan_shift := Vector2.ZERO  ## secili dugum panelin altinda kalmasin
var _pressing := false
var _dragged := false
var _press_pos := Vector2.ZERO
var _touches: Dictionary = {}   ## parmak sirasi -> konum
var _pinching := false
var _pinch_d0 := 1.0
var _pinch_z0 := 0.0
var _pinch_mid := Vector2.ZERO
## Cizimin sigacagi alan (panellerin arasi); bos ise butun kontrol.
var view_rect := Rect2()
## Oyunun ilk gununun Julyen gunu ve oyun saati (tick, kesirli). flow: hizli
## oyun — Safak'in ve Dunya'nin donusu goz yormasin diye izlenmez.
var epoch_jd := Ephem.J2000
var clock_ticks := 0.0
var flow := false
var _orbit_a := SKY_REST
var _spin := 0.0
## Ay odagi: birlesik yakinlik u; u >= Ay sirasi normal harita, altinda
## kamera Ay'a dalar (_mz 0..MZ_MAX; 1'de Ay alani MOON_FILL kadar doldurur).
var _mz := 0.0
var _u_goal := U_NONE
var _moon_shut := false         ## buyuk Ay'a dokunup kapatildi (secim degisene dek)
var _close_after := false       ## odaktan cikis bitince _moon_shut
## Bakis: 0 oyuncunun kamerasi, 1 Dunya'dan Ay'a.
var _view_k := 0.0
var _view_goal := 0.0
## Gosterilen tarih: 0 oyun tarihi, 1 gercek (bugunun) tarihi; arasi gecis.
var _date_k := 0.0
var _date_goal := 0.0
var _btn_view: Button
var _btn_date: Button
var _moon_cap: Label
## Bu karede cizilen kucuk etiketler: ust uste binen atlanir.
var _labels: Array[Rect2] = []
## Gezegen adlari dugumlerden sonra: carpisirsa dugumun adi kazanir.
var _late_labels: Array = []

# --- cozulmus kare (_solve) ---
var _sig: Array = []
var _d := 1.0                   ## kameranin merkeze uzakligi (AU)
var _bas := Basis.IDENTITY      ## kamera eksenleri
var _cam := Vector3.ZERO        ## kameranin yeri (sahne birimi, merkez 0)
var _focal := 1000.0            ## piksel
var _w := 0.0                   ## 0 Dunya cevresi .. 1 Gunes sistemi gorunumu
var _earth := Vector3.RIGHT     ## Dunya, Gunes'e gore (AU)
var _keep := 1.0                ## merkezin Dunya'ya yakinligi: 1 Dunya'da, 0 Gunes'te
var _off := Vector3.ZERO        ## merkezin Dunya'ya gore kaymasi (Ay odagi, AU)
var _moon := Vector3.ZERO       ## Ay, Dunya'ya gore (AU)
var _sun_v := Vector3.RIGHT     ## Gunes'in Dunya'dan yonu
var _planets: Array = []        ## gezegenler, Gunes'e gore (AU)

# --- 3B sahne ---
var _root: Node3D
var _camera: Camera3D
var _back_camera: Camera3D
var _sky: MeshInstance3D
var _helio: Node3D              ## Gunes merkezli, AU birimli: yorungeler ve kusak
var _orbit_mats: Array = []
var _belt: MeshInstance3D
var _balls: Dictionary = {}     ## ad -> MeshInstance3D
var _glow: MeshInstance3D
var _moon_ring: MeshInstance3D
var _station_ring: MeshInstance3D
var _geo_ring: MeshInstance3D       ## Gunes Kusagi: guc ussu yerinin yorungesi
var _rock_mesh: ArrayMesh
var _dirty3d := true


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	# Gercek tarih her seviyede; Dunya'dan gorunum yalnizca buyuk Ay'da.
	_btn_date = _moon_button(toggle_real_date)
	_btn_date.text = "Gerçek tarih"
	_btn_view = _moon_button(func() -> void: _view_goal = 0.0 if _view_goal > 0.5 else 1.0)
	_btn_view.text = "Dünyadan görünüm"
	_moon_cap = Label.new()
	_moon_cap.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_moon_cap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_moon_cap.add_theme_font_size_override("font_size", FONT_EDGE)
	_moon_cap.add_theme_color_override("font_color", C_TEXT)
	_moon_cap.add_theme_color_override("font_outline_color", Color.BLACK)
	_moon_cap.add_theme_constant_override("outline_size", 6)
	_moon_cap.visible = false
	add_child(_moon_cap)
	visibility_changed.connect(_on_shown)
	_on_shown()


## Harita acilinca kendi kamerasi, kapaninca onceki kamera etkin olur.
func _on_shown() -> void:
	if is_visible_in_tree():
		if _root == null:
			_build_3d()
		_root.visible = true
		var now := get_viewport().get_camera_3d()
		if now != _camera:
			_back_camera = now
		_camera.make_current()
		_sig = []
		return
	reset_date()
	if _root != null and _root.visible:
		_root.visible = false
		if _back_camera != null and is_instance_valid(_back_camera):
			_back_camera.make_current()


# ------------------------------------------------------------------ durum ---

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
			# Ay'a dokunus: kamera Ay'a dalar.
			_zoom_goal = -1.0
			_pan_home = true
			_u_goal = _moon_idx() - 1.0 / MZ_K
		elif was == "moon" and _mz > 0.0:
			_u_goal = _moon_idx()
	_sig = []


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
	else:
		_mz = 0.0
		apply_zoom(u)


## Yakin gorunum: 0 (uzaktan Ay diski) .. 1 (ufukta, alcakta).
func _moon_q() -> float:
	return smoothstep(MZ_B0, MZ_MAX, _mz)


## Seviyeye hemen gecer: tam sira, merkezde.
func set_level(l: int) -> void:
	var i := levels.find(l)
	if i < 0:
		return
	_zoom_goal = -1.0
	_u_goal = U_NONE
	_mz = 0.0
	_pan_home = false
	_pan_shift = Vector2.ZERO
	pan = Vector2.ZERO
	zoom = i
	level = l
	zoom_changed.emit(zoom)


## Acik seviyeler degisti: gorunen seviye listede kaldiysa yakinlik korunur.
func set_levels(ls: Array) -> void:
	if ls == levels:
		return
	var frac := zoom - roundi(zoom)
	levels = ls.duplicate()
	var i := levels.find(level)
	if i < 0:
		var best := 0
		for k in levels.size():
			if int(levels[k]) <= level:
				best = k
		set_level(int(levels[best]))
		return
	zoom = clampf(i + frac, 0.0, levels.size() - 1.0)
	zoom_changed.emit(zoom)


## Kaydirma cubugu: o seviyeye yumusakca gider ve merkezler.
func go_level_index(i: int) -> void:
	_pan_home = true
	if _mz > 0.0 or _u_goal > U_NONE:
		_u_goal = clampf(i, 0, levels.size() - 1)
		return
	_zoom_goal = clampf(i, 0, levels.size() - 1)


## K: merkeze ve baslangic bakisina doner, yakinlik degismez.
func center_home() -> void:
	_pan_home = true
	_turn_home = true
	_view_goal = 0.0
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


## Surekli yakinligi uygular; ekranin ortasindaki yer ortada kalir. Yeni
## seviyeye gecince kaydirma merkeze doner.
func apply_zoom(z: float) -> void:
	z = clampf(z, 0.0, levels.size() - 1.0)
	var was := _dist(zoom)
	var old_level := level
	zoom = z
	level = int(levels[clampi(roundi(z), 0, levels.size() - 1)])
	pan = (pan * (was / _dist(z))).limit_length(4000.0)
	if level != old_level:
		_pan_home = true
		_pan_shift = Vector2.ZERO
		level_changed.emit(level)
	zoom_changed.emit(zoom)


func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return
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
	_date_k = move_toward(_date_k, _date_goal, delta / DATE_SEC)
	if _mz <= 0.0:
		_view_goal = 0.0
	_view_k = move_toward(_view_k, _view_goal, delta / VIEW_SEC)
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
	if _turn_home:
		yaw = lerp_angle(yaw, 0.0, f)
		pitch = lerpf(pitch, PITCH_HOME, f)
		if absf(wrapf(yaw, -PI, PI)) < 0.002 and absf(pitch - PITCH_HOME) < 0.002:
			yaw = 0.0
			pitch = PITCH_HOME
			_turn_home = false
	if _pan_shift.length() > 0.5:
		var step := _pan_shift * f
		pan += step
		_pan_shift -= step
	# Hizli oyunda Safak halkada sabit durur, Dunya yavasca doner.
	_orbit_a = lerp_angle(_orbit_a, SKY_REST if flow else Ephem.orbit_angle(clock_ticks), clampf(delta * 8.0, 0.0, 1.0))
	if flow:
		_spin = wrapf(_spin + delta * 0.3, -PI, PI)
	else:
		_spin = lerp_angle(_spin, Ephem.gmst(shown_jd()), clampf(delta * 8.0, 0.0, 1.0))
	_solve()
	if _dirty3d:
		_dirty3d = false
		_place_3d()
		if _warm >= 0:
			_warm_show()
		_layout_moon_cap()
		_layout_buttons()
		queue_redraw()


func set_view_rect(r: Rect2) -> void:
	view_rect = r


## Oyun saati: Safak yorungede doner, gezegenler ilerler.
func set_clock(ticks: float, fast := false) -> void:
	clock_ticks = ticks
	flow = fast


func jd_now() -> float:
	return epoch_jd + clock_ticks / 1440.0


# ------------------------------------------------------------------ tarih ---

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


## Gosterilen tarih (Julyen gunu): oyun ile gercek tarih arasinda, gecis
## boyunca gezegenler hizla yeni yerlerine akar.
func shown_jd() -> float:
	if _date_k <= 0.0:
		return jd_now()
	return lerpf(jd_now(), Ephem.real_jd(), smoothstep(0.0, 1.0, _date_k))


## Ay'in boylami: tarih gecisinde kisa yoldan (yoksa onlarca tur atardi).
func _moon_ang() -> float:
	var g := Ephem.moon_lon(jd_now())
	if _date_k <= 0.0:
		return g
	return lerp_angle(g, Ephem.moon_lon(Ephem.real_jd()), smoothstep(0.0, 1.0, _date_k))


## Anomali ve dugum de kisa yoldan: gecis yuzlerce gunu iki saniyede tarar,
## tarihten hesaplansalar Ay'in uzakligi ve yorungesi o surede yalpalardi.
func _moon_anom() -> float:
	var g := Ephem.moon_anom(jd_now())
	if _date_k <= 0.0:
		return g
	return lerp_angle(g, Ephem.moon_anom(Ephem.real_jd()), smoothstep(0.0, 1.0, _date_k))


func _moon_node() -> float:
	var g := Ephem.moon_node(jd_now())
	if _date_k <= 0.0:
		return g
	return lerp_angle(g, Ephem.moon_node(Ephem.real_jd()), smoothstep(0.0, 1.0, _date_k))


# ----------------------------------------------------------------- kamera ---

func _rect() -> Rect2:
	return view_rect if view_rect.size.x > 10.0 and view_rect.size.y > 10.0 else Rect2(Vector2.ZERO, size)


func _half() -> float:
	return maxf(minf(_rect().size.x, _rect().size.y) * 0.5, 10.0)


func _focal_px() -> float:
	return maxf(size.y, 10.0) * 0.5 / tan(deg_to_rad(FOV) * 0.5)


## Yakinlik sirasindaki kamera uzakligi (AU): duraklar arasinda ussel.
func _dist(z: float) -> float:
	var i := clampi(floori(z), 0, levels.size() - 1)
	var j := mini(i + 1, levels.size() - 1)
	var k := _focal_px() / _half()
	return k * exp(lerpf(log(float(LEVEL_HALF[int(levels[i])])), log(float(LEVEL_HALF[int(levels[j])])), clampf(z - i, 0.0, 1.0)))


## Ay'i alani MOON_FILL kadar dolduran uzaklik (AU).
func _moon_fill_dist() -> float:
	return Ephem.MOON_KM / Ephem.AU_KM * sqrt(1.0 + pow(_focal_px() / (_half() * MOON_FILL), 2.0))


## Kareyi cozer: merkez, uzaklik, kamera ve cisimlerin yeri. Girdiler
## degismediyse is yapmaz; dugum yerleri (node_rect) de buradan okur.
func _solve() -> void:
	var jd := shown_jd()
	var sig := [jd, clock_ticks, zoom, _mz, yaw, pitch, pan, size, _rect(), _view_k, _orbit_a, _spin, selected, levels.size()]
	if sig == _sig:
		return
	_sig = sig
	_dirty3d = true
	_focal = _focal_px()
	_planets.clear()
	for i in Ephem.PLANETS.size():
		_planets.append(Ephem.planet(i, jd))
	_earth = _planets[Ephem.EARTH]
	_sun_v = Vector3(-_earth.x, 0.0, -_earth.z).normalized()
	_moon = Ephem.moon_km_of(_moon_ang(), _moon_anom(), _moon_node()) / Ephem.AU_KM
	# Merkez: Dunya duraklarinda Dunya, Gunes duraklarinda Gunes. Arada
	# Dunya'nin ekrandaki uzakligi yumusak artar.
	var ie := -1
	for k in levels.size():
		if int(levels[k]) <= Level.MOON:
			ie = k
	_d = _dist(zoom)
	_w = 0.0 if ie >= 0 else 1.0
	if zoom > ie and ie >= 0:
		_w = smoothstep(0.0, 1.0, minf(zoom - ie, 1.0))
	_keep = 1.0
	if zoom >= ie + 1:
		_keep = 0.0
	elif zoom > ie:
		_keep = 1.0 - minf(_w * _d / _dist(ie + 1), 1.0)
	_off = Vector3.ZERO
	var tilt := 0.0
	if _mz > 0.0:
		var d0 := _d
		var d1 := _moon_fill_dist()
		var r := Ephem.MOON_KM / Ephem.AU_KM
		if _mz < 1.0:
			_d = exp(lerpf(log(d0), log(d1), _mz))
		else:
			_d = exp(lerpf(log(d1), log(MOON_LOW * r), smoothstep(1.0, MZ_MAX, _mz)))
		_off = _moon * (1.0 - (1.0 - smoothstep(0.0, 0.35, _mz)) * _d / d0)
		var q := _moon_q()
		if q > 0.0:
			# Ufuk gorunen alanin ust ucte birine gelir.
			tilt = clampf(asin(clampf(r / _d, 0.0, 1.0)) - deg_to_rad(FOV) / 6.0, 0.0, PI * 0.5) * smoothstep(0.0, 0.3, q)
	var look := Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, -pitch)
	if _view_k > 0.0:
		look = Basis(look.get_rotation_quaternion().slerp(_from_earth().get_rotation_quaternion(), smoothstep(0.0, 1.0, _view_k)))
	# Goruntu, gorunen alanin ortasina ve kaydirma kadar oteye gelsin.
	var shift := _rect().get_center() + pan - size * 0.5
	if _mz > 0.0:
		shift.y -= FONT_EDGE * 1.6 * smoothstep(0.0, 0.35, _mz) * (1.0 - _moon_q())
	_cam = look.z * UNIT - look.x * (shift.x * UNIT / _focal) + look.y * (shift.y * UNIT / _focal)
	_bas = look * Basis(Vector3.RIGHT, tilt) if tilt > 0.0 else look


## Dunya'dan Ay'a bakan kamera (kuzey yukarida).
func _from_earth() -> Basis:
	return Basis.looking_at(_moon.normalized(), Vector3.UP)


## Sahne birimi / AU.
func _unit() -> float:
	return UNIT / _d


## Dunya'ya gore yer (AU) -> sahne.
func _near(geo: Vector3) -> Vector3:
	return (geo - _off + _earth * (1.0 - _keep)) * _unit()


## Gunes'e gore yer (AU) -> sahne.
func _far(helio: Vector3) -> Vector3:
	return (helio - _earth * _keep - _off) * _unit()


## Sahne noktasi -> (ekran x, y, derinlik). Derinlik 0: kameranin arkasi.
func _project(p: Vector3) -> Vector3:
	var v := p - _cam
	var z := -v.dot(_bas.z)
	if z < 0.001:
		return Vector3(-9999.0, -9999.0, 0.0)
	return Vector3(size.x * 0.5 + v.dot(_bas.x) * _focal / z, size.y * 0.5 - v.dot(_bas.y) * _focal / z, z)


## Ekran noktasi ve derinlik -> sahne.
func _unproject(p: Vector2, z: float) -> Vector3:
	return _cam + _bas.x * ((p.x - size.x * 0.5) * z / _focal) - _bas.y * ((p.y - size.y * 0.5) * z / _focal) - _bas.z * z


## Kurenin ekrandaki yaricapi (piksel).
func _ball_px(r_km: float, at: Vector3) -> float:
	var r := r_km / Ephem.AU_KM * _unit()
	var dd := at.distance_to(_cam)
	return _focal * r / sqrt(maxf(dd * dd - r * r, 1e-9))


## Gunes'e gore bir nokta (AU) ekranda.
func helio_to_screen(h: Vector3) -> Vector2:
	_solve()
	var p := _project(_far(h))
	return Vector2(p.x, p.y)


## Ekrandaki simge boyu (dokunulacak kadar buyuk).
func _icon() -> float:
	return clampf(minf(_rect().size.x, _rect().size.y) * 0.03, 11.0, 20.0)


## Gezegen simgesi. Butun sistem gorunurken ic gezegenler Gunes'in dibindedir:
## orada kuculurler ki Gunes'i ve birbirlerini ortmesinler.
func _planet_px(i: int) -> float:
	var px := clampf(minf(_rect().size.x, _rect().size.y) / 110.0, 2.5, 7.0) * float(Ephem.PLANETS[i]["size"])
	return px * lerpf(1.0, 0.5, _sys()) if i < 4 else px


## 0 kusak ve yakini .. 1 butun Gunes sistemi.
func _sys() -> float:
	var ib := levels.find(Level.BELT)
	return 0.0 if ib < 0 else smoothstep(0.0, 1.0, clampf(zoom - ib, 0.0, 1.0))


func _earth_px() -> float:
	return lerpf(_icon(), _planet_px(Ephem.EARTH), _sys())


## Dugum bu seviyede gorunur mu?
func shown(id: String) -> bool:
	var n: Dictionary = _nodes.get(id, {})
	if n.is_empty():
		return false
	match String(n.get("kind", "")):
		"nea":
			return level == Level.BELT
		"power":
			return level == Level.MOON
		"ship":
			if not shown(String(n.get("at", "station"))):
				return false
			return not n.has("to") or shown(String(n["to"]))
	if id == "moon":
		return level == Level.MOON or level == Level.BELT
	return true


func _nea_pos(n: Dictionary) -> Vector3:
	return Ephem.nea(shown_jd(), int(n.get("slot", 0)))


## Guc ussu yerinin Dunya'ya gore yeri (AU): ekvator duzleminde, gun dogumu
## cizgisinin ustunde (Dunya'nin golgesine hic girmez; yeri yil icinde yavasca
## doner, gun icinde sabittir).
func _power_geo(n: Dictionary) -> Vector3:
	var pole := Ephem.earth_basis_at(0.0).y
	var dir := pole.cross(_sun_v)
	dir = dir.normalized() if dir.length() > 0.001 else Vector3.RIGHT
	return dir * ((Ephem.EARTH_KM + float(n.get("km", 35786.0))) / Ephem.AU_KM)


## Dugumun ekran konumu ve yaricapi (gorunmuyorsa yaricap 0).
func node_rect(id: String) -> Array:
	var none := [Vector2(-9999, -9999), 0.0]
	if not shown(id):
		return none
	_solve()
	var n: Dictionary = _nodes.get(id, {})
	var ic := _icon()
	match String(n.get("kind", "")):
		"nea":
			var a := _project(_far(_nea_pos(n)))
			return none if a.z <= 0.0 else [Vector2(a.x, a.y), ic * 0.85]
		"power":
			var g := _project(_near(_power_geo(n)))
			var c := _project(_near(Vector3.ZERO))
			if g.z <= 0.0 or c.z <= 0.0:
				return none
			# Dunya'nin ve Safak'in simgesine yapismasin: en az bu kadar acikta.
			var from := Vector2(c.x, c.y)
			var off := Vector2(g.x, g.y) - from
			var least := maxf(_ball_px(Ephem.EARTH_KM, _near(Vector3.ZERO)), _earth_px()) + ic * 3.4
			if off.length() < least:
				off = (off.normalized() if off.length() > 0.01 else Vector2.RIGHT) * least
			return [from + off, ic * 0.8]
		"ship":
			return [_ship_pos(n), ic * 0.55]
	var e3 := _project(_near(Vector3.ZERO))
	if e3.z <= 0.0 and id != "moon":
		return none
	var e := Vector2(e3.x, e3.y)
	match id:
		"earth":
			return [e, maxf(_ball_px(Ephem.EARTH_KM, _near(Vector3.ZERO)), _earth_px())]
		"station":
			# Yakinda gercek yorungesinde, uzakta Dunya'nin yaninda sabit simge.
			var s := _project(_near(_station_geo()))
			var k := smoothstep(ic * 2.0, ic * 4.5, _ring_unit() * _focal / e3.z)
			return [(e + Vector2(-2.3, -1.7) * ic).lerp(Vector2(s.x, s.y), k), ic]
		"moon":
			var m := _project(_near(_moon))
			if m.z <= 0.0:
				return none
			var p := Vector2(m.x, m.y)
			if _w > 0.0:
				# Uzaklasinca Dunya'nin icinde kaybolmaz: yaninda simge kalir.
				var off := p - e
				var dir := off.normalized() if off.length() > 0.01 else Vector2.RIGHT
				p = e + dir * maxf(off.length(), ic * 2.6 * _w)
			return [p, maxf(_ball_px(Ephem.MOON_KM, _near(_moon)), lerpf(2.5, ic * 0.7, _w))]
	return none


## Safak'in yorunge yaricapi (sahne birimi) ve yeri (Dunya'ya gore, AU).
func _ring_unit() -> float:
	return (Ephem.EARTH_KM + Ephem.ALT_KM) / Ephem.AU_KM * _unit()


func _station_geo() -> Vector3:
	return Ephem.station_basis(_orbit_a, _sun_v).y * ((Ephem.EARTH_KM + Ephem.ALT_KM) / Ephem.AU_KM)


## Gemi: yoldaysa iki dugum arasinda (t), duraktaysa dugumun solunda sirayla.
func _ship_pos(n: Dictionary) -> Vector2:
	var a: Array = node_rect(String(n.get("at", "station")))
	if n.has("to"):
		var b: Array = node_rect(String(n["to"]))
		var dir: Vector2 = ((b[0] as Vector2) - (a[0] as Vector2)).normalized()
		return (a[0] as Vector2).lerp(b[0], float(n.get("t", 0.0))) + Vector2(dir.y, -dir.x) * 16.0
	var slot := int(n.get("slot", 0))
	return (a[0] as Vector2) + Vector2(-(float(a[1]) + _icon() * 1.4 + slot * _icon() * 1.6), _icon() * 0.6)



# --------------------------------------------------------------- 3B sahne ---

func _mat(shader: String) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load(DIR3D + shader + ".gdshader")
	return m


func _add(mesh: Mesh, mat: Material, parent: Node3D = null) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.extra_cull_margin = 16384.0
	(parent if parent != null else _root).add_child(mi)
	return mi


static func _sphere(seg: int, rings: int) -> SphereMesh:
	var s := SphereMesh.new()
	s.radius = 1.0
	s.height = 2.0
	s.radial_segments = seg
	s.rings = rings
	return s


## Noktalardan kapali serit (line.gdshader: ekranda sabit kalinlik).
static func _ribbon(pts: PackedVector3Array) -> ArrayMesh:
	var v := PackedVector3Array()
	var nrm := PackedVector3Array()
	var uv := PackedVector2Array()
	var n := pts.size()
	for i in n + 1:
		var p := pts[i % n]
		var t := (pts[(i + 1) % n] - pts[(i + n - 1) % n]).normalized()
		for side: float in [-1.0, 1.0]:
			v.append(p)
			nrm.append(t)
			uv.append(Vector2(side, 0.0))
	var a := []
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = v
	a[Mesh.ARRAY_NORMAL] = nrm
	a[Mesh.ARRAY_TEX_UV] = uv
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLE_STRIP, a)
	return m


## Odagi merkezde, yerberisi +x'te elips (yari buyuk eksen 1); _circle ile ayni yon.
static func _ellipse(n: int, e: float) -> PackedVector3Array:
	var out := PackedVector3Array()
	for i in n:
		var t := TAU * i / n
		var r := (1.0 - e * e) / (1.0 + e * cos(t))
		out.append(Vector3(r * cos(t), 0.0, -r * sin(t)))
	return out


static func _circle(n: int) -> PackedVector3Array:
	var out := PackedVector3Array()
	for i in n:
		out.append(Vector3(cos(TAU * i / n), 0.0, -sin(TAU * i / n)))
	return out


## Duzensiz kaya (asteroit adaylari): yamultulmus kure.
static func _make_rock() -> ArrayMesh:
	var arr := _sphere(14, 8).get_mesh_arrays()
	var noise := FastNoiseLite.new()
	noise.seed = 5
	noise.frequency = 0.9
	var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	for i in v.size():
		v[i] = v[i] * (1.0 + noise.get_noise_3dv(v[i]) * 0.7) * Vector3(1.15, 0.85, 0.95)
	arr[Mesh.ARRAY_VERTEX] = v
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return m


var _hd := {}                   ## ad -> sunucudan inen yuksek cozunurluklu doku (HdTex)


## Yuksek cozunurluklu doku hazir (main, HdTex.loaded): yerindekinin yerine gecer.
func set_hd_tex(name: String, tex: Texture2D) -> void:
	if tex == null:
		_hd.erase(name)
		tex = load(TEX + name + ".png")
	else:
		_hd[name] = tex
	if _root == null:
		return
	if name == "stars":
		(_sky.material_override as ShaderMaterial).set_shader_parameter("star_tex", tex)
	elif name == "earth_globe":
		((_balls["earth"] as MeshInstance3D).material_override as ShaderMaterial).set_shader_parameter("tex", tex)


func _build_3d() -> void:
	_root = Node3D.new()
	add_child(_root)
	_camera = Camera3D.new()
	_camera.fov = FOV
	_camera.near = 0.02
	_camera.far = FAR
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color.BLACK
	env.ambient_light_source = Environment.AMBIENT_SOURCE_DISABLED
	_camera.environment = env
	_root.add_child(_camera)
	var sky := _mat("sky")
	sky.set_shader_parameter("star_tex", _hd.get("stars", load(TEX + "stars.png")))
	sky.set_shader_parameter("star_turn", Ephem.star_basis())
	sky.render_priority = -100
	var quad := QuadMesh.new()
	quad.size = Vector2(2, 2)
	_sky = _add(quad, sky, _camera)
	_helio = Node3D.new()
	_root.add_child(_helio)
	for i in Ephem.PLANETS.size():
		var o := Ephem.elements(i, epoch_jd)
		var pts := PackedVector3Array()
		var n := 256 if i == Ephem.EARTH else 160
		for k in n:
			pts.append(Ephem.orbit_point(o, TAU * k / n))
		var mat := _mat("line")
		_orbit_mats.append(mat)
		_add(_ribbon(pts), mat, _helio)
	# Kusak: tek ag, tek cizim; noktalar golgelendiricide doner.
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var v := PackedVector3Array()
	for i in BELT_COUNT:
		var a := rng.randf_range(2.1, 3.3)
		# Kirkwood bosluklari (Jupiter rezonanslari): 2,5 ve 2,82 AU seyrek.
		if (absf(a - 2.5) < 0.03 or absf(a - 2.82) < 0.025) and rng.randf() < 0.8:
			a += 0.09
		v.append(Vector3(a, rng.randf() * TAU, rng.randf_range(-0.16, 0.16)))
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = v
	var belt := ArrayMesh.new()
	belt.add_surface_from_arrays(Mesh.PRIMITIVE_POINTS, arr)
	_belt = _add(belt, _mat("belt"), _helio)
	var small := _sphere(24, 12)
	for i in Ephem.PLANETS.size():
		var pl: Dictionary = Ephem.PLANETS[i]
		var mat := _mat("body")
		mat.set_shader_parameter("color", pl["color"])
		var id := String(pl["id"])
		if id == "earth":
			mat.set_shader_parameter("tex", _hd.get("earth_globe", load(TEX + "earth_globe.png")))
			mat.set_shader_parameter("use_tex", true)
			mat.set_shader_parameter("air", Color(0.35, 0.6, 1.0))
		if id == "jupiter" or id == "saturn":
			mat.set_shader_parameter("bands", 0.35 if id == "jupiter" else 0.18)
		_balls[id] = _add(_sphere(96, 48) if id == "earth" else small, mat)
	# Saturn'un halkasi: kurenin cocugu (yaricap biriminde), ekvator duzleminde.
	var rv := PackedVector3Array()
	for i in 49:
		var dir := Vector3(cos(TAU * i / 48.0), 0.0, sin(TAU * i / 48.0))
		rv.append(dir * 1.35)
		rv.append(dir * 2.2)
	var ra := []
	ra.resize(Mesh.ARRAY_MAX)
	ra[Mesh.ARRAY_VERTEX] = rv
	var ring := ArrayMesh.new()
	ring.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLE_STRIP, ra)
	var rmat := StandardMaterial3D.new()
	rmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	rmat.cull_mode = BaseMaterial3D.CULL_DISABLED
	rmat.albedo_color = Color(0.8, 0.72, 0.55)
	_add(ring, rmat, _balls["saturn"])
	_balls["moon"] = _add(_sphere(128, 64), _mat("moon"))
	_glow = _add(quad, _mat("glow"))
	_moon_ring = _add(_ribbon(_ellipse(160, Ephem.MOON_ECC)), _mat("line"))
	_station_ring = _add(_ribbon(_circle(128)), _mat("line"))
	_geo_ring = _add(_ribbon(_circle(128)), _mat("line"))
	_rock_mesh = _make_rock()


# Isinma. Haritanin her golgelendiricisi ilk cizildigi karede derlenir; eski
# telefonda biri ~0,7 sn. Eskiden bu, harita acilirken (gok, kure, cizgi, Ay),
# Ay'a yaklasirken (Ay dokulari) ve kusaga uzaklasirken (kusak, Gunes, halka)
# donma olarak cikiyordu. Isinma her birini ayri karede, gercek harita
# durumunda (ayni kamera ve ortam) bir kez cizdirir; main bunu menunun
# arkasinda ya da ilk acilista bir ortunun altinda yurutur.
const WARM_NAMES := ["gok", "kure", "cizgi", "ay", "ay_renk", "ay_kabartma", "kusak", "gunes", "halka"]
var _warm := -1                 ## suren isinma adimi (-1: yok)
var warmed := false             ## butun adimlar cizildi


## i. adimi bu karede cizdirir (harita gorunur olmali); adimin adini dondurur.
func warm_step(i: int) -> String:
	_warm = i
	var mm := (_balls["moon"] as MeshInstance3D).material_override as ShaderMaterial
	if i == 4 and mm.get_shader_parameter("color_tex") == null:
		mm.set_shader_parameter("color_tex", load(TEX + "moon_color.png"))
	elif i == 5 and mm.get_shader_parameter("height_tex") == null:
		mm.set_shader_parameter("height_tex", load(TEX + "moon_height.png"))
	if i >= 5:
		mm.set_shader_parameter("use_tex", true)
	_dirty3d = true
	return WARM_NAMES[i]


func warm_end(done: bool) -> void:
	_warm = -1
	warmed = warmed or done
	_sig = []
	_dirty3d = true


## Isinma karesi: adimi gelenler gorunur (yerleri onemsiz, cizilmeleri yeter:
## _add genis budama payi verir), gerisi gizli.
func _warm_show() -> void:
	_place_helio(1.0, 1.0)
	var sets := [[_sky], [_balls["earth"]], [_station_ring, _moon_ring, _geo_ring], [_balls["moon"]], [], [],
		[_helio], [_glow], [_balls["saturn"]]]
	var on := {}
	for i in sets.size():
		for n: Node3D in sets[i]:
			on[n] = i <= _warm
	for n: Node3D in on:
		n.visible = on[n]
	for id in _balls:
		if not on.has(_balls[id]):
			(_balls[id] as MeshInstance3D).visible = false


## Cozulen kareyi sahneye yazar.
func _place_3d() -> void:
	if _root == null:
		return
	var px := 1.0
	if is_inside_tree() and size.y > 0.0:
		px = maxf(get_window().size.y / size.y, 0.5)    # mantiksal -> gercek piksel
	_camera.transform = Transform3D(_bas, _cam)
	var hh := FAR * 0.9 * tan(deg_to_rad(FOV) * 0.5) * 1.05
	_sky.position = Vector3(0, 0, -FAR * 0.9)
	_sky.scale = Vector3(hh * size.x / maxf(size.y, 1.0), hh, 1.0)
	var sky := _sky.material_override as ShaderMaterial
	sky.set_shader_parameter("sun_dir", _sun_v)
	sky.set_shader_parameter("sun_on", 1.0 - smoothstep(0.0, 0.6, _w))
	# Gunes cevresi: yorungeler, kusak, Gunes.
	var out := smoothstep(0.25, 0.9, _w)
	_helio.visible = out > 0.0
	_glow.visible = out > 0.0
	if out > 0.0:
		_place_helio(out, px)
	_place_ball(_balls["earth"], _near(Vector3.ZERO), Ephem.EARTH_KM, _earth_px(), _sun_v, Ephem.earth_basis_at(_spin))
	for i in Ephem.PLANETS.size():
		if i == Ephem.EARTH:
			continue
		var pl: Dictionary = Ephem.PLANETS[i]
		var ball: MeshInstance3D = _balls[pl["id"]]
		ball.visible = out > 0.0
		if ball.visible:
			var h: Vector3 = _planets[i]
			_place_ball(ball, _far(h), float(pl["km"]), _planet_px(i) * out, -h.normalized(),
				Basis(Vector3(0.9, 0.0, 0.43).normalized(), 0.466) if String(pl["id"]) == "saturn" else Basis.IDENTITY)
	_place_moon(px)
	# Safak'in halkasi: gercek yorunge duzleminde.
	var e3 := _project(_near(Vector3.ZERO))
	var ic := _icon()
	var ra := smoothstep(ic * 2.0, ic * 4.5, _ring_unit() * _focal / e3.z) if e3.z > 0.0 else 0.0
	_station_ring.visible = ra > 0.0 and _mz < 0.5
	if _station_ring.visible:
		var sb := Ephem.station_basis(0.0, _sun_v)
		_station_ring.transform = Transform3D(Basis(sb.x, -sb.z, sb.y).scaled_local(Vector3.ONE * _ring_unit()), _near(Vector3.ZERO))
		_line(_station_ring.material_override, Color(C_ACCENT, 0.7 * ra), 1.8 * px)
	# Gunes Kusagi'nin halkasi: ekvator duzleminde, yerin yuksekliginde.
	var belt_km := 0.0
	for id in _nodes:
		if String(_nodes[id].get("kind", "")) == "power" and shown(String(id)):
			belt_km = float(_nodes[id].get("km", 0.0))
	_geo_ring.visible = belt_km > 0.0 and _mz < 0.5
	if _geo_ring.visible:
		var eb := Ephem.earth_basis_at(0.0)
		_geo_ring.transform = Transform3D(eb.scaled_local(Vector3.ONE * ((Ephem.EARTH_KM + belt_km) / Ephem.AU_KM * _unit())),
			_near(Vector3.ZERO))
		_line(_geo_ring.material_override, Color(1.0, 0.82, 0.35, 0.5), 1.4 * px)
	# Asteroit adaylari.
	var live := {}
	for id in _nodes.keys():
		var n: Dictionary = _nodes[id]
		if String(n.get("kind", "")) != "nea" or not shown(id):
			continue
		live[id] = true
		if not _balls.has(id):
			_balls[id] = _add(_rock_mesh, _mat("body"))
		var h := _nea_pos(n)
		((_balls[id] as MeshInstance3D).material_override as ShaderMaterial).set_shader_parameter("color",
			Color(0.45, 0.38, 0.3) if String(n["state"]) == "locked" else Color(0.72, 0.58, 0.42))
		_place_ball(_balls[id], _far(h), 0.5, ic * 0.85, -h.normalized())
	for id in _balls:
		if (_balls[id] as MeshInstance3D).mesh == _rock_mesh and not live.has(id):
			(_balls[id] as MeshInstance3D).visible = false


func _line(m: ShaderMaterial, col: Color, width: float) -> void:
	m.set_shader_parameter("color", col)
	m.set_shader_parameter("width_px", width)


func _place_helio(out: float, px: float) -> void:
	var at := _far(Vector3.ZERO)
	_helio.transform = Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * _unit()), at)
	for i in _orbit_mats.size():
		_line(_orbit_mats[i], Color(C_ORBIT, C_ORBIT.a * out * (1.5 if i == Ephem.EARTH else 1.0)), 1.6 * px)
	var bm := _belt.material_override as ShaderMaterial
	bm.set_shader_parameter("days", shown_jd() - Ephem.J2000)
	# Butun sistem gorunurken kusak ince bir halkaya siner: noktalar kuculur.
	var near := clampf(_dist(levels.size() - 1.0) / _d * 0.15, 0.5, 1.0)
	bm.set_shader_parameter("size_px", 2.6 * near * px)
	bm.set_shader_parameter("color", Color(0.8, 0.7, 0.56, 0.75 * out * near))
	var z := maxf(_project(at).z, 0.1)
	var sun_px := maxf(_ball_px(Ephem.SUN_KM, at), clampf(_half() * 0.04, 5.0, 14.0))
	_glow.transform = Transform3D(_bas.scaled_local(Vector3.ONE * (sun_px * 5.0 * z / _focal)), at)
	(_glow.material_override as ShaderMaterial).set_shader_parameter("alpha", out)


## Kure: gercek boyu ekranda min_px'ten kucukse o kadar buyutulur. Buyutulen
## simgenin karanlik yuzu de gorunur (nokta kadar cisim kaybolmasin).
func _place_ball(b: MeshInstance3D, at: Vector3, km: float, min_px: float, sun: Vector3, axes := Basis.IDENTITY) -> void:
	var p := _project(at)
	b.visible = p.z > 0.0
	if not b.visible:
		return
	var real := km / Ephem.AU_KM * _unit()
	var least := min_px * p.z / _focal
	b.transform = Transform3D(axes.scaled_local(Vector3.ONE * maxf(maxf(real, least), 1e-5)), at)
	var m := b.material_override as ShaderMaterial
	m.set_shader_parameter("sun_dir", sun)
	m.set_shader_parameter("night", lerpf(0.03, 0.4, smoothstep(1.0, 3.0, least / maxf(real, 1e-9))))


func _place_moon(px: float) -> void:
	var ball: MeshInstance3D = _balls["moon"]
	var r: Array = node_rect("moon")
	ball.visible = float(r[1]) > 0.0
	# Yorungesi: Ay seviyesinde, gercek elips (Dunya odakta). Eskiden Ay'in o
	# anki uzakliginda bir cemberdi: uzaklik ay icinde +-%5 degistikce cizgi
	# buyuyup kuculuyordu.
	var k := 0.0
	if _moon_idx() >= 0:
		k = smoothstep(0.35, 0.9, zoom - _moon_idx() + 1.0) * (1.0 - smoothstep(0.0, 0.5, _w)) * (1.0 - smoothstep(0.3, 0.8, _mz))
	_moon_ring.visible = k > 0.0
	if k > 0.0:
		var x := _moon.normalized()
		var y := Ephem.moon_normal(_moon_node())
		y = (y - x * x.dot(y)).normalized()
		var fwd := y.cross(x)                       # Ay'in gittigi yon
		var nu := Ephem.moon_true_anom(_moon_anom())
		var peri := x * cos(nu) - fwd * sin(nu)     # yerberi yonu
		var side := x * sin(nu) + fwd * cos(nu)
		# Elips Ay'in tam ustunden gecsin (model birinci mertebe: fark binde birkac).
		var e := Ephem.MOON_ECC
		var a := _moon.length() * (1.0 + e * cos(nu)) / (1.0 - e * e)
		_moon_ring.transform = Transform3D(Basis(peri, y, -side).scaled_local(Vector3.ONE * a * _unit()), _near(Vector3.ZERO))
		_line(_moon_ring.material_override, Color(C_ORBIT, C_ORBIT.a * k), 1.6 * px)
	if not ball.visible:
		return
	var at := _near(_moon)
	var z := _project(at).z
	var real := _ball_px(Ephem.MOON_KM, at) >= float(r[1]) - 0.01 and _w <= 0.0
	var bz := -_moon.normalized()
	var bx := Vector3.UP.cross(bz).normalized()
	var bas := Basis(bx, bz.cross(bx), bz)
	if real:
		ball.transform = Transform3D(bas.scaled_local(Vector3.ONE * (Ephem.MOON_KM / Ephem.AU_KM * _unit())), at)
	else:
		ball.transform = Transform3D(bas.scaled_local(Vector3.ONE * (float(r[1]) * z / _focal)), _unproject(r[0], z))
	var m := ball.material_override as ShaderMaterial
	# Hic yazilmamis parametre null doner (bool(null) hata verir): yoksa da yukle.
	if float(r[1]) > 14.0 and m.get_shader_parameter("use_tex") != true:
		m.set_shader_parameter("color_tex", load(TEX + "moon_color.png"))
		m.set_shader_parameter("height_tex", load(TEX + "moon_height.png"))
		m.set_shader_parameter("use_tex", true)
	m.set_shader_parameter("light_dir", (_sun_v * bas).normalized())
	m.set_shader_parameter("earthshine", 0.012 + 0.03 * (1.0 - float(_phase()["illum"])))
	m.set_shader_parameter("earth_tint", smoothstep(0.0, 1.0, _view_k))
	m.set_shader_parameter("detail", smoothstep(0.3, 1.0, _moon_q()))


func _phase() -> Dictionary:
	return Ephem.phase_of(_moon_ang() - Ephem.sun_lon(shown_jd()))


# ------------------------------------------------------ yazilar ve dugmeler ---

## Yapiskan dugme: basiliyken secili gorunur, yazi degismez.
func _moon_button(cb: Callable) -> Button:
	var b := Button.new()
	b.toggle_mode = true
	b.add_theme_font_size_override("font_size", FONT_EDGE)
	b.focus_mode = Control.FOCUS_NONE
	b.pressed.connect(cb)
	add_child(b)
	return b


## Buyuk Ay'in altinda evresi (Dunya'dan gorunen).
func _layout_moon_cap() -> void:
	var nr: Array = node_rect("moon")
	_moon_cap.visible = _mz >= 0.85 and float(nr[1]) > 0.0 and _moon_q() <= 0.0
	if not _moon_cap.visible:
		return
	var ph := _phase()
	var next := "Dolunaya %s" % _days(float(ph["to_full"])) if float(ph["elong"]) < 180.0 \
		else "Yeni Ay'a %s" % _days(float(ph["to_new"]))
	if String(ph["name"]) == "Dolunay" or String(ph["name"]) == "Yeni Ay":
		next = ""
	_moon_cap.text = "%s · %%%d aydınlık%s" % [ph["name"], roundi(float(ph["illum"]) * 100.0),
		"" if next == "" else "\n" + next]
	if _date_goal > 0.5:
		_moon_cap.text = "Bugün, %s\n%s" % [real_date_text(), _moon_cap.text]
	var r := _rect()
	_moon_cap.size = Vector2(r.size.x, 0.0)
	_moon_cap.position = Vector2(r.position.x, (nr[0] as Vector2).y + float(nr[1]) + 14.0)
	_moon_cap.visible = _moon_cap.position.y + 60.0 < r.end.y


## Sag ustte: Gercek tarih her zaman, altinda Dunya'dan gorunum yalnizca buyuk Ay'da.
func _layout_buttons() -> void:
	var r := _rect()
	var y := r.position.y + 12.0
	_btn_view.visible = moon_big()
	_btn_date.set_pressed_no_signal(_date_goal > 0.5)
	_btn_view.set_pressed_no_signal(_view_goal > 0.5)
	for b in [_btn_date, _btn_view]:
		var bt := b as Button
		if not bt.visible:
			continue
		bt.size = bt.get_combined_minimum_size()
		bt.position = Vector2(r.end.x - bt.size.x - 12.0, y)
		y += bt.size.y + 8.0


## Ay odakta ve ekranin yeterince buyuk bir kismini kapliyor mu?
func moon_big() -> bool:
	return _mz > 0.0 and (_moon_q() > 0.0 or float(node_rect("moon")[1]) >= ORBIT_MIN * _half())


static func _days(d: float) -> String:
	if d < 1.0:
		return "%d saat" % maxi(roundi(d * 24.0), 1)
	return "%d gün" % roundi(d)


func _draw() -> void:
	_solve()
	var font := get_theme_default_font()
	_labels.clear()
	_late_labels.clear()
	if level <= Level.MOON:
		_draw_near(font)
	else:
		_draw_far()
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
		_label(font, String(l[0]), l[1], int(l[3]) if l.size() > 3 else FONT_TINY, l[2])


## Dunya cevresi: Gunes'in (ve Ay'dayken Dunya'nin) yonu; Dunya seviyesinde
## istasyonun adi sol ustte sabit durur (doner simgenin yaninda okunmaz).
func _draw_near(font: Font) -> void:
	_dir_arrow(font, _sun_v, "Güneş", Color(1.0, 0.86, 0.45, 0.85))
	if _mz > 0.5:
		_dir_arrow(font, -_moon.normalized(), "Dünya", Color(0.55, 0.78, 1.0, 0.85))
	var st: Dictionary = _nodes.get("station", {})
	if level != Level.EARTH or st.is_empty():
		return
	var at := _rect().position + Vector2(16.0, 30.0)
	var d := 9.0
	draw_colored_polygon(PackedVector2Array([at + Vector2(d, -d - 8), at + Vector2(2 * d, -8),
		at + Vector2(d, d - 8), at + Vector2(0, -8)]), C_ACCENT)
	draw_string(font, at + Vector2(2 * d + 10.0, 2.0), String(st["label"]), HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_NODE, C_TEXT)
	var sub := String(st.get("sub", ""))
	if sub != "":
		draw_string(font, at + Vector2(2 * d + 10.0, 32.0), sub, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_EDGE, C_DIM)


## Sahnedeki yon ekranin kenarinda ok olur; bakis ekseninde kalirsa cizilmez.
func _dir_arrow(font: Font, dir: Vector3, label: String, col: Color) -> void:
	var d := Vector2(dir.dot(_bas.x), -dir.dot(_bas.y))
	if d.length() < 0.2:
		return
	# Buyuk Ay dar alani doldurur: oklar sagdaki dugmelerin altina kadar acilir.
	var vr := _rect()
	_draw_dir_arrow(font, d.normalized(), label, col,
		Rect2(vr.position, Vector2(size.x - vr.position.x - 8.0, vr.size.y)) if _mz > 0.5 and _moon_q() <= 0.0 else vr)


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


## Gezegen adlari ve kusagin adi.
func _draw_far() -> void:
	var c := helio_to_screen(Vector3.ZERO)
	for i in Ephem.PLANETS.size():
		if i == Ephem.EARTH:
			continue
		var p := _project(_far(_planets[i]))
		var at := Vector2(p.x, p.y)
		if p.z <= 0.0 or not _rect().grow(40.0).has_point(at) or at.distance_to(c) < 34.0:
			continue
		_late_labels.append([String(Ephem.PLANETS[i]["name"]), at + Vector2(0, _planet_px(i) + 20.0), C_DIM])
	if level == Level.BELT:
		var b := _project(_far(-_bas.z.slide(Vector3.UP).normalized() * 2.75))
		if b.z > 0.0:
			_late_labels.append(["asteroit kuşağı", Vector2(b.x, b.y + 6.0), Color(0.75, 0.66, 0.52, 0.85)])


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
	if float(a[1]) <= 0.0 or float(b[1]) <= 0.0:
		return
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
	if perp.y < 0.0:
		perp = -perp
	var mid := (p0 + p1) * 0.5 + perp * 34.0    # hattin altinda: ustunde istasyonun adi var
	_late_labels.append([text, mid, C_DIM if state != "window" else C_ACCENT, FONT_EDGE])


func _draw_node(font: Font, id: String) -> void:
	var n: Dictionary = _nodes[id]
	var r: Array = node_rect(id)
	var c: Vector2 = r[0]
	var rad := float(r[1])
	if rad <= 0.0:
		return
	# Buyuk Ay'da halkanin ve adin yerini evre yazisi alir.
	if id == "moon" and _mz > 0.0 and rad > 10.0:
		return
	var state := String(n["state"])
	if id == "station":
		var hidden := level == Level.EARTH and _station_hidden()
		draw_colored_polygon(PackedVector2Array([c + Vector2(0, -rad), c + Vector2(rad, 0),
			c + Vector2(0, rad), c + Vector2(-rad, 0)]), Color(C_ACCENT, 0.4) if hidden else C_ACCENT)
		if level == Level.MOON and _mz <= 0.0:
			draw_line(c, node_rect("earth")[0], Color(C_ACCENT, 0.5), 1.5, true)
	elif String(n.get("kind", "")) == "nea":
		if state == "open":
			draw_arc(c, rad + 5.0, 0.0, TAU, 32, Color(C_OK, 0.8), 2.0, true)
		elif state == "home":
			var d := rad * 0.5
			draw_colored_polygon(PackedVector2Array([c + Vector2(0, -d), c + Vector2(d, 0),
				c + Vector2(0, d), c + Vector2(-d, 0)]), C_ACCENT)
	elif String(n.get("kind", "")) == "power":
		# Guc ussu yeri: altin halka; ussu kurulunca ici dolar, isinlari cikar.
		var gold := Color(1.0, 0.82, 0.35)
		draw_arc(c, rad * 0.62, 0.0, TAU, 32, gold, 2.5, true)
		if state == "home":
			draw_circle(c, rad * 0.36, gold)
			for i in 8:
				var ray := Vector2.from_angle(TAU * i / 8.0)
				draw_line(c + ray * rad * 0.82, c + ray * rad * 1.15, gold, 2.0, true)
	elif id == "moon" and level == Level.MOON:
		draw_arc(c, maxf(rad, 2.0) + 9.0, 0.0, TAU, 32, Color(0.8, 0.82, 0.86, 0.5), 1.5, true)
	if id == selected:
		draw_arc(c, maxf(rad, 6.0) + 10.0, 0.0, TAU, 64, C_ACCENT, 3.0, true)
	elif level == Level.MOON and id == "earth":
		draw_arc(c, maxf(rad, 3.0) + 9.0, 0.0, TAU, 32, Color(0.5, 0.75, 1.0, 0.5), 1.5, true)

	# Ad ve alt satir.
	if id == "station" and level == Level.EARTH:
		return    # adi sol ustte (_draw_near)
	if level >= Level.BELT and (id == "earth" or id == "moon"):
		return    # kume tek etiketle: istasyonun ustu
	var label := String(n["label"])
	var sub := String(n.get("sub", ""))
	var col := C_OK if state == "open" else (C_ACCENT if state == "window" else C_DIM)
	var fs := FONT_NODE if level <= Level.MOON else FONT_TINY
	if String(n.get("kind", "")) == "power":
		# Dunya'nin ve Safak'in adina binmesin: ad, dugumun Dunya'dan uzak yaninda;
		# oraya sigmiyorsa (dar ekran) altinda, bos bulunan ilk satirda.
		var side := 1.0 if c.x >= (node_rect("earth")[0] as Vector2).x else -1.0
		var tw := font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		var area := _rect()
		var spots: Array[Vector2] = [Vector2(c.x + side * (rad + 12.0 + tw * 0.5), c.y + fs * 0.35)]
		for k in 4:
			spots.append(Vector2(c.x, c.y + rad + 30.0 + k * (fs + 4.0)))
		for p in spots:
			if p.x - tw * 0.5 >= area.position.x + 4.0 and p.x + tw * 0.5 <= area.end.x - 4.0 \
					and _label(font, label, p, fs, Color(1.0, 0.82, 0.35)):
				break
		return
	if id == "station":
		# Dunya'nin yaninda: ad simgenin ustunde, Dunya'nin adina binmesin.
		_label(font, label, Vector2(c.x, c.y - rad - 12.0), fs, C_TEXT)
		return
	var y := c.y + maxf(rad, 3.0) + (30.0 if fs == FONT_NODE else 20.0)
	if not _label(font, label, Vector2(c.x, y), fs, C_TEXT) and id != selected:
		return
	if sub != "" and level != Level.EARTH and (level <= Level.MOON or id == selected):
		_label(font, sub, Vector2(c.x, y + fs + 2.0), FONT_EDGE if level <= Level.MOON else FONT_TINY, col)


## Safak Dunya'nin arkasinda mi (simgesi soluklasir)?
func _station_hidden() -> bool:
	var e := _near(Vector3.ZERO)
	var ray := _near(_station_geo()) - _cam
	var t := (e - _cam).dot(ray) / ray.length_squared()
	return t < 1.0 and (_cam + ray * t).distance_to(e) < Ephem.EARTH_KM / Ephem.AU_KM * _unit()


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
		if dir == Vector2.ZERO:
			dir = Vector2.UP    # iki uc ayni yerde: ucgen cokerdi
	if not Rect2(Vector2.ZERO, size).grow(60.0).has_point(c):
		return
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


# ------------------------------------------------------------------ girdi ---

## Bakisi cevirir: kamera merkezin cevresinde doner. Dunya'dan bakis
## acikken oyuncunun hareketi oradan devralir.
func turn(rel: Vector2) -> void:
	if _view_k > 0.0 or _view_goal > 0.0:
		var z := _bas.z
		yaw = atan2(z.x, z.z)
		pitch = asin(clampf(z.y, -1.0, 1.0))
		_view_goal = 0.0
		_view_k = 0.0
	_turn_home = false
	# Ay'a cok yakinda ayni hareket yuzeyde o kadar az yol alir.
	var k := TURN_RATE
	if _mz > 1.0:
		k *= clampf(_d / (Ephem.MOON_KM / Ephem.AU_KM) - 1.0, 0.12, 1.0)
	yaw = wrapf(yaw - rel.x * k, -PI, PI)
	pitch = clampf(pitch + rel.y * k, -PITCH_MAX, PITCH_MAX)


func _shift(rel: Vector2) -> void:
	pan += rel
	_pan_home = false
	_pan_shift = Vector2.ZERO


## Tek parmak (sol tus) cevirir; iki parmak yakinlastirir ve kaydirir (sag tus
## kaydirir). Dokunmatikte Godot ilk parmagi fareye de cevirir; iki parmak
## surerken fare suruklemesi yok sayilir.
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
			var mid := ((ps[0] as Vector2) + (ps[1] as Vector2)) * 0.5
			if _mz <= 0.0:
				_shift(mid - _pinch_mid)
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
			accept_event()
			if _focus_ok():
				# Ay seciliyken yakinlik Ay'in ufkuna kadar surer.
				var fu := _u_goal if _u_goal > U_NONE else _u()
				_zoom_goal = -1.0
				_u_goal = clampf(fu + step, _moon_idx() - MZ_MAX / MZ_K, levels.size() - 1.0)
				return
			# Hedef birikir, harita ona ~0,1 sn'de adim adim gider.
			var from := _zoom_goal if _zoom_goal >= 0.0 else zoom
			_zoom_goal = clampf(from + step, 0.0, levels.size() - 1.0)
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
		if not tap:
			return
		var mr: Array = node_rect("moon")
		if _mz > 0.2 and mb.position.distance_to(mr[0]) < float(mr[1]):
			# Buyuk Ay'a dokunmak haritaya geri uzaklasir (secim kalir).
			_close_after = true
			_u_goal = _moon_idx()
			return
		var id := node_at(mb.position)
		if id != "":
			node_tapped.emit(id)
		return
	var mm := event as InputEventMouseMotion
	if mm == null:
		return
	if (mm.button_mask & MOUSE_BUTTON_MASK_RIGHT) != 0 and _mz <= 0.0:
		_shift(mm.relative)
		accept_event()
	elif _pressing and not _pinching:
		if not _dragged and mm.position.distance_to(_press_pos) > DRAG_SLOP:
			_dragged = true
		if _dragged:
			turn(mm.relative)
		accept_event()
