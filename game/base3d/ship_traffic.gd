class_name ShipTraffic
extends Node3D
## [3] Siparis gemileri: gelir, yavaslar, manevra yapar, doka kenetlenir,
## bir sure bekler, ayrilip gider.
##
## Yalnizca GORSELDIR. Simulasyonda kargo genellikle tek tick'te yanasip
## bosalir; burada o an bir gemi yola cikar ve kendi gercek-zaman takvimiyle
## oynar. Sim bu dugumu bilmez, bu dugum de simi bilmez: main.gd hangi dokta
## gemi indigini ve hangi doklarin hala dolu (kilitli) oldugunu soyler.
##
## Bir dokun ust (zenit) ve alt (nadir) agzi vardir; her agiz ayri bir
## yerdir: anahtari dok id * 2 + agiz (0 ust, 1 alt). Yol bir "agiz
## cercevesinde" hesaplanir: agiz -Z'ye bakar, gemi disaridan (-Z) gelir.
## Agiz cercevesi dokun eksenine gore 90 derece cevrilir; boylece gemi
## istasyon duzlemine dik gelir ve hicbir module carpmaz.

const AXIS := ModuleArt.AXIS
## Bir dokta en fazla kac gemi sira bekler; fazlasi gosterilmez (hizli oyunda
## gemi yigilmasin).
const MAX_QUEUE := 2
## Kenetli gemi en az bu kadar (oyun hizina gore olceklenmis saniye) bekler.
const MIN_HOLD := 4.0

enum Phase { APPROACH, ALIGN, FINAL, DOCKED, UNDOCK, DEPART }

## Faz sureleri, saniye (1x hizda).
const DURATION := {
	Phase.APPROACH: 10.0,
	Phase.ALIGN: 2.5,
	Phase.FINAL: 6.5,
	Phase.UNDOCK: 4.0,
	Phase.DEPART: 9.0,
}

const HOLD_OUT := 28.0     ## son yaklasma oncesi bekleme noktasi, agizdan uzaklik
const BACK_OUT := 22.0     ## ayrilirken geri cekilme mesafesi


## RCS: duzensiz duzeltme puskurmeleri. Rastgele itici, rastgele sure,
## aralarinda bosluklar; uzun bir puskurmenin ardindan ters yone bir iki kisa
## duzeltme gelir. Iticiler dorderli obeklerdir (+x, -x, +y, -y); birden cok
## obegi olan buyuk gemide cogu kez iki obek birlikte yanar. Kapsuller de
## limana yanasan gemiler de (BaseView) bunu kullanir.
class Rcs extends RefCounted:
	## Puskurme sureleri (sn) ve agirliklari: cogu kisa, arada uzun.
	const PULSES := [0.05, 0.1, 0.2, 0.5]
	const PULSE_W := [4.0, 4.0, 2.5, 1.0]

	var fire: Array = []              ## o an yanan iticiler (bos: bosluk)
	var left := 0.0
	var pending: Array = []           ## sirada bekleyen [iticiler, sure] (ters puskurme)
	var clock := 0.0

	## now: animasyon saati (sn); on: duzeltme yapiliyor mu; count: itici sayisi.
	func step(now: float, on: bool, count: int, rng: RandomNumberGenerator) -> void:
		var dt := clampf(now - clock, 0.0, 0.5)
		clock = now
		if not on or count <= 0:
			fire = []
			left = 0.0
			pending.clear()
			return
		left -= dt
		var guard := 0
		while left <= 0.0 and guard < 64:
			guard += 1
			if not pending.is_empty():
				var n: Array = pending.pop_front()
				fire = n[0]
				left += float(n[1])
			elif not fire.is_empty() or rng.randf() < 0.3:
				fire = []
				left += rng.randf_range(0.08, 0.6)
			else:
				var d := rng.randi_range(0, count - 1)
				fire = [d]
				var groups := count / 4
				if groups > 1 and rng.randf() < 0.6:
					# Oteki obek: ayni yon oteler, ters yon dondurur.
					var g := (d / 4 + rng.randi_range(1, groups - 1)) % groups
					var turn := 1 if rng.randf() < 0.5 else 0
					fire.append(g * 4 + ((d % 4) ^ turn))
				var dur: float = PULSES[rng.rand_weighted(PackedFloat32Array(PULSE_W))]
				left += dur
				if dur >= 0.5:
					var opp: Array = fire.map(func(i: int) -> int: return i ^ 1)
					pending = [[[], rng.randf_range(0.06, 0.15)], [opp, rng.randf_range(0.05, 0.1)]]
					if rng.randf() < 0.5:
						pending.append_array([[[], rng.randf_range(0.06, 0.15)], [opp, 0.05]])


class Ship extends RefCounted:
	var node: Node3D
	var flame: MeshInstance3D
	var puffs: Array[MeshInstance3D] = []
	var puff_shape: Array[Vector3] = []  ## puskurme disa dogru uzar
	var port := 0                     ## agiz anahtari (dok id * 2 + agiz); ayrildiktan sonra 0
	var dock := 0                     ## dok modul id'si
	var xf := Transform3D.IDENTITY    ## agiz cercevesinin dunya donusumu
	var docked := Vector3.ZERO        ## kenetli gemi merkezi, agiz cercevesinde
	## Yanasmanin basladigi oyun ani (tick). >= 0 ise yaklasma, hizalama ve son
	## yaklasma oyun saatine baglidir: kenetlenme ani kargonun aktarildigi
	## tick'e denk gelir. < 0: eski gibi gercek zamanla oynar.
	var start := -1.0
	var phase: int = Phase.APPROACH
	var t := 0.0                      ## fazin icindeki gecen sure
	var side := 1.0                   ## yaklasma/ayrilma hangi yandan
	var seed_f := 0.0                 ## puskurme titremesi icin
	var info: Dictionary = {}         ## secilince gosterilecek kimlik (main verir)
	## Oyun saatine bagli yanasmanin oynandigi pencere (tick); animasyon
	## baslayinca sabitlenir (-1: henuz baslamadi).
	var window := -1.0
	var left := 99.0                  ## kenetlenmeye kalan gercek sure (sn)
	var rcs := Rcs.new()


## Oyun hizina gore animasyon carpani. 0 = durur (oyun duraklatildi).
## Yalnizca ayrilma ve oyun saatine bagli olmayan gemiler icin.
var time_scale := 1.0
## Oyun hizi (tick/sn); yanasma penceresini gercek sureye cevirir. 0 = bilinmiyor.
var tick_rate := 0.0
var _win_ts := 1.0                    ## son calisan hizdaki carpan ve tick hizi
var _win_rate := 0.0
var _rng := RandomNumberGenerator.new()
## Oyun saati (tick + kesir) ve yanasma suresi (tick): yanasma bunlara gore.
var sim_now := 0.0
var dock_ticks := 40.0

var _ports: Dictionary = {}           ## agiz anahtari -> { "xf": Transform3D, "face": float, "dock": id }
var _busy: Dictionary = {}            ## dok id -> dokta bekleyen kargo sayisi
var _busy_orders: Dictionary = {}     ## dokta (yanasan/bosaltan) siparis id'leri
var _active: Dictionary = {}          ## agiz anahtari -> Ship (gelen, kenetli, geri cekilen)
var _queues: Dictionary = {}          ## agiz anahtari -> Array[{ kind, start }]
var _ships: Array[Ship] = []
var _spawned := 0
var _clock := 0.0


# ------------------------------------------------------------------ arayuz ---

## Kullanilabilir doklar: dok id -> { "xf": dokun dunya donusumu, "slots":
## [0 ust, 1 alt], "face": agzin eksene uzakligi }. Yerlesim her degistiginde
## verilir. Kaybolan agzin gemileri ve sirasi silinir.
func set_ports(docks: Dictionary) -> void:
	_ports = {}
	for id in docks.keys():
		var d: Dictionary = docks[id]
		for slot in d.get("slots", [0, 1]):
			_ports[int(id) * 2 + int(slot)] = {
				"xf": (d["xf"] as Transform3D) * slot_frame(int(slot)),
				"face": float(d.get("face", ModuleArt.DOCK_FACE)),
				"dock": int(id),
			}
	for s in _ships.duplicate():
		if s.port == 0:
			continue
		if not _ports.has(s.port):
			_drop(s)
		else:
			s.xf = _ports[s.port]["xf"]
	for key in _queues.keys():
		if not _ports.has(key):
			_queues.erase(key)


## Agiz cercevesi: eski yatay yolun cercevesini (agiz -Z'de, AXIS
## yuksekliginde) dok merkezinin cevresinde dikine cevirir. Ust agizda -Z
## yukari (+Y), alt agizda asagi (-Y) bakar.
static func slot_frame(slot: int) -> Transform3D:
	var pivot := Vector3(0, AXIS, 0)
	var turn := Basis(Vector3.RIGHT, PI / 2 if slot == 0 else -PI / 2)
	return Transform3D(turn, pivot) * Transform3D(Basis.IDENTITY, -pivot)


## Kargosu dokta bekleyen (bosaltilamamis) doklar: dok id -> kargo sayisi.
## O kadar gemi kalkmaz.
func set_busy(ids: Dictionary, orders := {}) -> void:
	_busy = ids
	_busy_orders = orders


## Bir siparis indi: gemi gelip kenetlenir. dock 0 ise en bos agiz secilir.
## from_earth: Dunya'dan gelen gemi bossa alt agiza (Dunya'ya bakan nadir),
## disaridan (Ay, asteroit) gelen bossa ust agiza (zenit) yanasir.
## start: yanasmanin basladigi oyun ani (tick); verilirse yaklasma oyun
## saatine gore oynar ve gec gelen gemi yolun ortasindan baslar.
func arrive(dock: int, kind: String, from_earth := true, start := -1.0, info := {}) -> void:
	var port := _pick_port(dock, 1 if from_earth else 0)
	if port == 0:
		return
	if _active.has(port):
		var q: Array = _queues.get(port, [])
		if q.size() < MAX_QUEUE:
			q.append({ "kind": kind, "start": start, "info": info })
		_queues[port] = q
		return
	_spawn(port, kind, Phase.APPROACH, start, info)


## Yukleme/acilis: zaten kenetli kargo icin gemiyi animasyonsuz yerine koyar.
func dock_now(dock: int, kind: String, from_earth := true) -> void:
	var port := _pick_port(dock, 1 if from_earth else 0)
	if port == 0 or _active.has(port):
		return
	_spawn(port, kind, Phase.DOCKED)


## Her seyi siler (yeni kosu, kayit yukleme).
func clear() -> void:
	for s in _ships.duplicate():
		_drop(s)
	_queues.clear()


func ship_count() -> int:
	return _ships.size()


# ---------------------------------------------------------------- yasam ---

## Dokun en bos agzi; esitlikte tercih edilen agiz (prefer: 0 ust, 1 alt),
## sonra en kucuk anahtar. Sim kargoyu ayni tick'te bosaltip sildiyse hangi
## dokta oldugu bilinmez (dock 0): butun agizlarin en bosu secilir.
func _pick_port(dock: int, prefer := 0) -> int:
	var best := 0
	var best_load := 1 << 30
	var keys := _ports.keys()
	keys.sort()
	for key in keys:
		if dock != 0 and int(_ports[key]["dock"]) != dock:
			continue
		var n := (1 if _active.has(key) else 0) + (_queues.get(key, []) as Array).size()
		# Tercih edilmeyen agiz yarim adim "dolu" sayilir: yuk esitse tercih kazanir.
		var score := n * 2 + (0 if key % 2 == prefer else 1)
		if score < best_load:
			best = key
			best_load = score
	if best == 0 and dock != 0:
		return _pick_port(0, prefer)
	return best


## Dokta bekleyen kargo kadar kenetli gemi kalkmaz (once ust agizdaki).
func _must_stay(s: Ship) -> bool:
	# Siparisi belli gemi: siparisi dokta oldukca kalir, teslim edince kalkar
	# (ayni dokun oteki agzindaki kargo onu tutmaz).
	if s.info.has("order"):
		return _busy_orders.has(int(s.info["order"]))
	var n := int(_busy.get(s.dock, 0))
	if n <= 0:
		return false
	var docked: Array[int] = []
	for o in _ships:
		if o.dock == s.dock and o.phase == Phase.DOCKED and o.port != 0:
			docked.append(o.port)
	docked.sort()
	return docked.find(s.port) < n


func _spawn(port: int, kind: String, phase: int, start := -1.0, info := {}) -> void:
	var s := Ship.new()
	s.start = start
	s.info = info
	s.port = port
	s.dock = int(_ports[port]["dock"])
	s.xf = _ports[port]["xf"]
	s.docked = Vector3(0, AXIS, -float(_ports[port]["face"]) - ModuleArt.SHIP_NOSE)
	s.phase = phase
	_spawned += 1
	s.side = 1.0 if _spawned % 2 == 1 else -1.0
	s.seed_f = float(_spawned) * 1.618

	s.node = Node3D.new()
	s.node.name = "Gemi%d" % _spawned
	s.node.set_meta("info", info)
	var body := MeshInstance3D.new()
	body.mesh = ModuleArt.ship_mesh(kind)
	s.node.add_child(body)

	# Motor alevi: kicin arkasinda, boyu itkiyle degisen parlak bir damla.
	s.flame = MeshInstance3D.new()
	var drop := SphereMesh.new()
	drop.radius = 0.5
	drop.height = 1.0
	drop.radial_segments = 12
	drop.rings = 6
	s.flame.mesh = drop
	s.flame.material_override = ModuleArt.mat("flame")
	s.flame.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	s.flame.visible = false
	s.node.add_child(s.flame)

	# RCS puskurmeleri: dort yan iticinin onunde kisa beyaz parlamalar.
	var puff := SphereMesh.new()
	puff.radius = 0.3
	puff.height = 0.6
	puff.radial_segments = 8
	puff.rings = 4
	for c in [Vector2(1, 0), Vector2(-1, 0), Vector2(0, 1), Vector2(0, -1)]:
		var p := MeshInstance3D.new()
		p.mesh = puff
		p.material_override = ModuleArt.mat("puff")
		p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		p.position = Vector3(c.x * 2.05, c.y * 2.05, -1.9)
		p.visible = false
		s.node.add_child(p)
		s.puffs.append(p)
		s.puff_shape.append(Vector3(1.0 + absf(c.x) * 1.6, 1.0 + absf(c.y) * 1.6, 1.0))

	add_child(s.node)
	_ships.append(s)
	_active[port] = s
	_sync_phase(s)
	_pose(s)


func _drop(s: Ship) -> void:
	if s.port != 0 and _active.get(s.port) == s:
		_active.erase(s.port)
	_ships.erase(s)
	s.node.queue_free()


## Gemi doku birakti (uzaklasmaya basladi): siradaki gelebilir.
func _release(s: Ship) -> void:
	var port := s.port
	if _active.get(port) == s:
		_active.erase(port)
	s.port = 0
	var q: Array = _queues.get(port, [])
	if not q.is_empty() and _ports.has(port):
		var next: Dictionary = q.pop_front()
		_queues[port] = q
		_spawn(port, String(next["kind"]), Phase.APPROACH, float(next["start"]), next.get("info", {}))


func _process(delta: float) -> void:
	if _ships.is_empty():
		return
	var dt := delta * time_scale
	_clock += dt
	if time_scale > 0.0 and tick_rate > 0.0:
		_win_ts = time_scale
		_win_rate = tick_rate
	for s in _ships.duplicate():
		if _sync_phase(s):
			_pose(s)
			continue
		s.t += dt
		match s.phase:
			Phase.DOCKED:
				if s.t >= MIN_HOLD and not _must_stay(s):
					_next(s)
			Phase.DEPART:
				if s.t >= DURATION[Phase.DEPART]:
					_drop(s)
					continue
			_:
				if s.t >= DURATION[s.phase]:
					_next(s)
		_pose(s)


func _next(s: Ship) -> void:
	s.t = 0.0
	s.phase += 1
	if s.phase == Phase.DEPART:
		_release(s)


## Yanasan gemi oyun saatine bagliysa fazini ve faz icindeki suresini oyun
## saatinden hesaplar (yaklasma + hizalama + son yaklasma = dock_ticks).
## Kenetlendigi an DOCKED'a gecer; oradan sonrasi gercek zamanla. Fazi saat
## belirlediyse true.
func _sync_phase(s: Ship) -> bool:
	if s.start < 0.0 or s.phase >= Phase.DOCKED:
		return false
	var total: float = DURATION[Phase.APPROACH] + DURATION[Phase.ALIGN] + DURATION[Phase.FINAL]
	# Yavas oyunda yanasma dock_ticks'in tamamina yayilmaz: animasyon normal
	# hizinda oynar ve kargonun aktarildigi tick'te kenetlenecek kadar gec
	# baslar (oncesinde gemi gorunmez). Hizli oyunda dock_ticks'e sikisir.
	var window := s.window
	if window < 0.0:
		window = dock_ticks
		if _win_rate > 0.0:
			window = minf(dock_ticks, total / _win_ts * _win_rate)
	var begin := s.start + dock_ticks - window
	if s.window < 0.0 and sim_now >= begin:
		s.window = window
	s.node.visible = sim_now >= begin
	var u := clampf((sim_now - begin) / maxf(window, 0.001), 0.0, 1.0)
	s.left = (1.0 - u) * window / _win_rate if _win_rate > 0.0 else 99.0
	if u >= 1.0:
		s.phase = Phase.DOCKED
		s.t = 0.0
		return true
	var e := u * total
	for ph in [Phase.APPROACH, Phase.ALIGN, Phase.FINAL]:
		var d: float = DURATION[ph]
		if e < d or ph == Phase.FINAL:
			s.phase = ph
			s.t = minf(e, d)
			break
		e -= d
	return true


# ------------------------------------------------------------------ yol ---

## Fazin 0..1 ilerlemesi.
func _progress(s: Ship) -> float:
	if s.phase == Phase.DOCKED:
		return 0.0
	return clampf(s.t / DURATION[s.phase], 0.0, 1.0)


func _pose(s: Ship) -> void:
	var p := _progress(s)
	var docked := s.docked
	var hold := docked + Vector3(0, 0, -HOLD_OUT)
	var back := docked + Vector3(0, 0, -BACK_OUT)
	var pos := docked
	var fwd := Vector3(0, 0, 1)        ## burun doka bakar
	var roll := 0.0
	var thrust := 0.0
	var rcs := false

	match s.phase:
		Phase.APPROACH:
			# Uzaktan, yandan ve yukaridan gelir; giderek yavaslar (ease-out)
			# ve son kisimda dok ekseni uzerine oturur.
			var a := Vector3(s.side * 95.0, AXIS + 42.0, -330.0)
			var b := a + Vector3(-s.side * 10.0, -6.0, 110.0)
			var c := hold + Vector3(0, 0, -75.0)
			var u := 1.0 - pow(1.0 - p, 3.0)
			pos = _bezier(a, b, c, hold, u)
			fwd = _bezier_tangent(a, b, c, hold, u)
			# Donus boyunca yatar, sonunda hafif yatik kalir; hizalamada duzelir.
			roll = s.side * (0.35 * sin(PI * u) + 0.3 * u)
			rcs = p > 0.82 and s.left > RCS_STOP
		Phase.ALIGN:
			# Bekleme noktasinda istasyon tutma: yatisi sifirlar, burnu
			# eksene oturtur. Kucuk duzeltme salinimlari RCS ile.
			var e := _smooth(p)
			roll = s.side * 0.3 * (1.0 - e)
			var wob := 0.07 * sin(p * TAU * 1.5) * (1.0 - e)
			fwd = Vector3(sin(wob * s.side), sin(wob * 0.6), 1.0).normalized()
			pos = hold + Vector3(s.side * 0.8 * (1.0 - e), 0.4 * (1.0 - e), 0)
			rcs = s.left > RCS_STOP
		Phase.FINAL:
			# Son yaklasma: eksen uzerinde, temasa dogru hizi neredeyse sifira iner.
			var u := 1.0 - pow(1.0 - p, 2.2)
			pos = hold.lerp(docked, u)
			# Son metrelerde kucuk yanal duzeltme.
			pos.x += 0.25 * sin(p * TAU) * (1.0 - p)
			# Duzeltmeler kenetlenmeye 1-2 saniye kalana kadar surer.
			if s.start < 0.0:
				s.left = (1.0 - p) * DURATION[Phase.FINAL] / maxf(time_scale, 0.001)
			rcs = s.left > RCS_STOP
		Phase.DOCKED:
			# Temas anindaki kisa sikisma (yumusak kenetlenme halkasi).
			var k := clampf(s.t / 0.7, 0.0, 1.0)
			pos = docked + Vector3(0, 0, 0.12 * sin(PI * k))
		Phase.UNDOCK:
			# Mandallar acilir, iticilerle yavasca geri cekilir.
			pos = docked.lerp(back, _smooth(p))
			rcs = p < 0.25 or (p > 0.7 and p < 0.8)
		Phase.DEPART:
			# Doner ve ana motorla hizlanarak uzaklasir (ease-in).
			var a := back
			var b := back + Vector3(0, 2.0, -22.0)
			var d := Vector3(-s.side * 170.0, AXIS + 75.0, -640.0)
			var c := d + Vector3(s.side * 60.0, -25.0, 220.0)
			var u := pow(p, 2.4)
			pos = _bezier(a, b, c, d, u)
			var out := _bezier_tangent(a, b, c, d, maxf(u, 0.02))
			# Ilk ucte birde burun doktan disa doner.
			var turn := _smooth(clampf(p / 0.35, 0.0, 1.0))
			fwd = _slerp_dir(Vector3(0, 0, 1), out, turn, s.side)
			roll = -s.side * 0.35 * sin(PI * clampf((p - 0.3) / 0.7, 0.0, 1.0))
			thrust = clampf((p - 0.3) / 0.25, 0.0, 1.0)
			rcs = p < 0.33

	var basis := Basis.looking_at(fwd.normalized(), Vector3.UP)
	if roll != 0.0:
		basis = basis * Basis(Vector3(0, 0, 1), roll)
	s.node.transform = s.xf * Transform3D(basis, pos)

	s.flame.visible = thrust > 0.01
	if s.flame.visible:
		var flick := 1.0 + 0.12 * sin(_clock * 37.0 + s.seed_f)
		var length := lerpf(1.0, 7.0, thrust) * flick
		s.flame.scale = Vector3(1.1, 1.1, length)
		s.flame.position = Vector3(0, 0, ModuleArt.SHIP_TAIL + length * 0.5)
	s.rcs.step(_clock, rcs, s.puffs.size(), _rng)
	for i in s.puffs.size():
		var on := s.rcs.fire.has(i)
		s.puffs[i].visible = on
		if on:
			s.puffs[i].scale = s.puff_shape[i] * (0.75 + 0.5 * fposmod(_clock * 17.0 + i, 1.0))


## Kenetlenmeye bu kadar (gercek sn) kala duzeltme puskurmeleri biter.
const RCS_STOP := 1.5


static func _smooth(x: float) -> float:
	return x * x * (3.0 - 2.0 * x)


static func _bezier(a: Vector3, b: Vector3, c: Vector3, d: Vector3, u: float) -> Vector3:
	var v := 1.0 - u
	return a * (v * v * v) + b * (3.0 * v * v * u) + c * (3.0 * v * u * u) + d * (u * u * u)


static func _bezier_tangent(a: Vector3, b: Vector3, c: Vector3, d: Vector3, u: float) -> Vector3:
	var v := 1.0 - u
	var t := (b - a) * (3.0 * v * v) + (c - b) * (6.0 * v * u) + (d - c) * (3.0 * u * u)
	return t.normalized() if t.length_squared() > 1e-8 else Vector3(0, 0, 1)


## Iki yon arasinda yalpa (dikey eksen) ve yunuslama acisiyla doner. Zit
## yonler arasindaki 180 derecelik donus side yonune yapilir; boylece donus
## ekseni hic belirsiz kalmaz ve dok ekseninden kopmadan surekli ilerler.
static func _slerp_dir(from: Vector3, to: Vector3, w: float, side: float) -> Vector3:
	var f := from.normalized()
	var g := to.normalized()
	var yaw_a := atan2(f.x, f.z)
	var yaw_b := atan2(g.x, g.z)
	var d := wrapf(yaw_b - yaw_a, -PI, PI)
	if absf(d) > PI * 0.8 and signf(d) != signf(side):
		d -= signf(d) * TAU
	var yaw := yaw_a + d * w
	var pitch := lerpf(asin(clampf(f.y, -1.0, 1.0)), asin(clampf(g.y, -1.0, 1.0)), w)
	return Vector3(sin(yaw) * cos(pitch), sin(pitch), cos(yaw) * cos(pitch))
