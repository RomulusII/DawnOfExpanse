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
## Tum yol dok modulunun yerel cercevesinde hesaplanir: agiz -Z'ye bakar,
## gemi disaridan (-Z) gelir. Dok dondurulmus olsa da yol onunla doner.

const AXIS := ModuleArt.AXIS
## Dok agzinin modul merkezinden uzakligi (module_art._docking).
const PORT_FACE := 1.8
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

## Gemi merkezinin dok cercevesindeki yerleri.
const DOCKED := Vector3(0, AXIS, -PORT_FACE - ModuleArt.SHIP_NOSE)
const HOLD_OUT := 28.0     ## son yaklasma oncesi bekleme noktasi, agizdan uzaklik
const BACK_OUT := 22.0     ## ayrilirken geri cekilme mesafesi


class Ship extends RefCounted:
	var node: Node3D
	var flame: MeshInstance3D
	var puffs: Array[MeshInstance3D] = []
	var puff_shape: Array[Vector3] = []  ## puskurme disa dogru uzar
	var port := 0                     ## dok modul id'si; ayrildiktan sonra 0
	var xf := Transform3D.IDENTITY    ## dokun dunya donusumu
	var phase: int = Phase.APPROACH
	var t := 0.0                      ## fazin icindeki gecen sure
	var side := 1.0                   ## yaklasma/ayrilma hangi yandan
	var seed_f := 0.0                 ## puskurme titremesi icin


## Oyun hizina gore animasyon carpani. 0 = durur (oyun duraklatildi).
var time_scale := 1.0

var _ports: Dictionary = {}           ## modul id -> Transform3D
var _busy: Dictionary = {}            ## modul id -> true: kargo hala dokta
var _active: Dictionary = {}          ## modul id -> Ship (gelen, kenetli, geri cekilen)
var _queues: Dictionary = {}          ## modul id -> Array[String] (gemi turu)
var _ships: Array[Ship] = []
var _spawned := 0
var _clock := 0.0


# ------------------------------------------------------------------ arayuz ---

## Kullanilabilir doklar: modul id -> dunya donusumu. Yerlesim her
## degistiginde verilir. Kaybolan dokun gemileri ve sirasi silinir.
func set_ports(ports: Dictionary) -> void:
	_ports = ports
	for s in _ships.duplicate():
		if s.port == 0:
			continue
		if not ports.has(s.port):
			_drop(s)
		else:
			s.xf = ports[s.port]
	for id in _queues.keys():
		if not ports.has(id):
			_queues.erase(id)


## Kargosu dokta bekleyen (bosaltilamamis) doklar. Oradaki gemi kalkmaz.
func set_busy(ids: Dictionary) -> void:
	_busy = ids


## Bir siparis indi: gemi gelip kenetlenir. port 0 ise en bos dok secilir.
func arrive(port: int, kind: String) -> void:
	port = _pick_port(port)
	if port == 0:
		return
	if _active.has(port):
		var q: Array = _queues.get(port, [])
		if q.size() < MAX_QUEUE:
			q.append(kind)
		_queues[port] = q
		return
	_spawn(port, kind, Phase.APPROACH)


## Yukleme/acilis: zaten kenetli kargo icin gemiyi animasyonsuz yerine koyar.
func dock_now(port: int, kind: String) -> void:
	port = _pick_port(port)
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

func _pick_port(port: int) -> int:
	if _ports.has(port):
		return port
	# Sim kargoyu ayni tick'te bosaltip sildiyse hangi dokta oldugu bilinmez:
	# en az yuklu doku sec (esitlikte en kucuk id, sim de ilk bos doku secer).
	var best := 0
	var best_load := 1 << 30
	var ids := _ports.keys()
	ids.sort()
	for id in ids:
		var n := (1 if _active.has(id) else 0) + (_queues.get(id, []) as Array).size()
		if n < best_load:
			best = id
			best_load = n
	return best


func _spawn(port: int, kind: String, phase: int) -> void:
	var s := Ship.new()
	s.port = port
	s.xf = _ports[port]
	s.phase = phase
	_spawned += 1
	s.side = 1.0 if _spawned % 2 == 1 else -1.0
	s.seed_f = float(_spawned) * 1.618

	s.node = Node3D.new()
	s.node.name = "Gemi%d" % _spawned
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
		var kind: String = q.pop_front()
		_queues[port] = q
		_spawn(port, kind, Phase.APPROACH)


func _process(delta: float) -> void:
	if _ships.is_empty():
		return
	var dt := delta * time_scale
	_clock += dt
	for s in _ships.duplicate():
		s.t += dt
		match s.phase:
			Phase.DOCKED:
				if s.t >= MIN_HOLD and not _busy.has(s.port):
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


# ------------------------------------------------------------------ yol ---

## Fazin 0..1 ilerlemesi.
func _progress(s: Ship) -> float:
	if s.phase == Phase.DOCKED:
		return 0.0
	return clampf(s.t / DURATION[s.phase], 0.0, 1.0)


func _pose(s: Ship) -> void:
	var p := _progress(s)
	var hold := DOCKED + Vector3(0, 0, -HOLD_OUT)
	var back := DOCKED + Vector3(0, 0, -BACK_OUT)
	var pos := DOCKED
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
			rcs = p > 0.82
		Phase.ALIGN:
			# Bekleme noktasinda istasyon tutma: yatisi sifirlar, burnu
			# eksene oturtur. Kucuk duzeltme salinimlari RCS ile.
			var e := _smooth(p)
			roll = s.side * 0.3 * (1.0 - e)
			var wob := 0.07 * sin(p * TAU * 1.5) * (1.0 - e)
			fwd = Vector3(sin(wob * s.side), sin(wob * 0.6), 1.0).normalized()
			pos = hold + Vector3(s.side * 0.8 * (1.0 - e), 0.4 * (1.0 - e), 0)
			rcs = true
		Phase.FINAL:
			# Son yaklasma: eksen uzerinde, temasa dogru hizi neredeyse sifira iner.
			var u := 1.0 - pow(1.0 - p, 2.2)
			pos = hold.lerp(DOCKED, u)
			# Son metrelerde kucuk yanal duzeltme.
			pos.x += 0.25 * sin(p * TAU) * (1.0 - p)
			rcs = p > 0.85 or (p > 0.3 and p < 0.36)
		Phase.DOCKED:
			# Temas anindaki kisa sikisma (yumusak kenetlenme halkasi).
			var k := clampf(s.t / 0.7, 0.0, 1.0)
			pos = DOCKED + Vector3(0, 0, 0.12 * sin(PI * k))
		Phase.UNDOCK:
			# Mandallar acilir, iticilerle yavasca geri cekilir.
			pos = DOCKED.lerp(back, _smooth(p))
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
	for i in s.puffs.size():
		var on := rcs and fposmod(_clock * 6.0 + s.seed_f + i * 0.37, 1.0) < 0.45
		s.puffs[i].visible = on
		if on:
			s.puffs[i].scale = s.puff_shape[i] * (0.75 + 0.5 * fposmod(_clock * 17.0 + i, 1.0))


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
