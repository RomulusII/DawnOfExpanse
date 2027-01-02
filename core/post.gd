class_name Post
extends RefCounted
## Zaman cizelgesinde (Timeline) TEK istasyonun payi: akislari (Flow), is
## gucunun isleri, iskeledeki kargosu ve bir sonraki karar dakikasi.
## Kasa, bilim ve gemiler Timeline'dadir.

const SCALE := Flow.SCALE
const NEVER := Flow.NEVER
## Beklemeyi hicbir formulun bitiremedigi isler (Safak'ta mal yok) bu
## araliklarla yeniden denenir; gunu tam boler.
const RETRY := 6 * Fixed.TICKS_PER_HOUR
## Bir kararda en cok bu kadar siparis turu.
const MAX_ORDERS := 8

var sim: Sim
var flow: Flow
var due: int = 0                   ## siradaki karar dakikasi
var work_due: int = 0              ## bir insaat isinin bitecegi dakika
var quick: bool = false            ## yalniz bir yolculuk/yanasma saati geldi: stok karari yok
var again: bool = true             ## bir sey degisti: sonraki dakika yeniden bak
var plan_due: bool = true
var top_due: bool = false          ## arastirilabilen dugum degismis olabilir
var built: bool = false            ## son settle'da modul/ekip/gemi degisti
var why: String = ""             ## siradaki kararin nedeni (olcum)
var shifted: bool = false          ## son kararda moduller ya da ekip degismis olabilir
var moved: bool = false            ## son kararda stok degisti
var points: int = 0                ## saatlik yorunge puani
var scan: int = 0                  ## dakikalik tarama puani

var _work: Array = []              ## [[is, dakikada is], ...]
var _hold: Dictionary = {}         ## siparis id -> { kaynak: kalan * SCALE }
var _cargo_of: Dictionary = {}     ## kaynak -> kargosu sirada olan siparis
## Son karardaki durumun ozetleri: hizlari kuran, isleri dagitan, yer acan, bilim.
var _marks: Array = [0, 0, 0, 0]
var _lines: Array = []             ## [[kaynak, stok * SCALE, yukari mi], ...]
var _supplied: bool = true
var _fresh: bool = true            ## moduller son karardan beri degisti
var _waiting: bool = true          ## kurulmamis modul var mi (son _look)
var _seen: Dictionary = {}         ## karar basindaki stok
var _own: int = 0                  ## kendi kararlarindan sonraki stogun ozeti


func _init(station: Sim, saved: Dictionary = {}) -> void:
	sim = station
	if saved.is_empty():
		_set_grade()
	flow = Flow.new(station)
	_supplied = station.crew_supplied
	if saved.is_empty():
		return
	for rid in saved["stock"].keys():
		if flow.stock.has(rid):
			flow.stock[rid] = mini(int(flow.stock[rid]) + int(saved["stock"][rid]), flow.cap[rid])
	flow.altitude += int(saved["altitude"])
	for rid in saved["waiting"]:
		flow.waiting[rid] = true
	for o in sim.orders:
		var gaps: Dictionary = saved["hold"].get(str(o.id), {})
		for rid in gaps.keys():
			if not _hold.has(o.id):
				_hold[o.id] = {}
			_hold[o.id][rid] = int(o.items.get(rid, 0)) * SCALE - int(gaps[rid])
	_aim_cargo()
	_lines = (saved["lines"] as Array).duplicate(true)
	_marks = (saved["marks"] as Array).duplicate()
	again = saved["again"]


## Sim'in tamsayilarinda olmayanlar (Timeline.save).
func save() -> Dictionary:
	var fine := {}
	for rid in flow.stock.keys():
		fine[rid] = int(flow.stock[rid]) % SCALE
	var gaps := {}
	for oid in _hold.keys():
		gaps[str(oid)] = {}
		for rid in _hold[oid].keys():
			gaps[str(oid)][rid] = posmod(-int(_hold[oid][rid]), SCALE)
	var waits: Array = flow.waiting.keys()
	waits.sort()
	return { "stock": fine, "altitude": flow.altitude % SCALE, "hold": gaps, "waiting": waits,
		"lines": _lines.duplicate(true), "marks": _marks.duplicate(), "again": again }


## Sim'in stogu, siparisleri, modulleri disaridan degisti.
func absorb() -> void:
	for rid in sim.store.keys():
		flow.stock[rid] = int(flow.stock.get(rid, 0)) + (int(sim.store[rid]) - flow.amount(rid)) * SCALE
	flow.altitude += (sim.altitude - flow.altitude / SCALE) * SCALE
	var kept := {}
	for o in sim.orders:
		if not _hold.has(o.id):
			continue
		kept[o.id] = _hold[o.id]
		for rid in o.items.keys():
			var held := int(kept[o.id].get(rid, 0))
			kept[o.id][rid] = held + (int(o.items[rid]) - Fixed.div_ceil(held, SCALE)) * SCALE
	_hold = kept
	_aim_cargo()
	_set_grade()
	flow.resync()
	_waiting = true
	_fresh = true
	plan_due = true
	again = true


# ------------------------------------------------------------------ hizlar ---

## Hizlari degistirecek olaya kalan dakika.
func ready() -> int:
	var n := flow.ready()
	sim.brownout = flow.brownout
	sim.shade_dark = flow.shade_dark and not flow.brownout
	sim.overheat = flow.overheat
	sim.crew_supplied = flow.crew_supplied
	if flow.crew_supplied != _supplied:
		_supplied = flow.crew_supplied
		plan_due = true
	return n


## Kim ne yapiyor. sci_open: sirada arastirilacak bir sey var.
func plan(sci_open: bool, now: int) -> void:
	plan_due = false
	pull(now)
	var tasks := sim._work_tasks()
	var split := sim.staff_split(false, 1 if sci_open else 0, 0 if tasks.is_empty() else 1)
	_work = sim._assign_work(split, tasks)
	points = sim.station_points(split)
	scan = sim.station_observe(split)


## why: karari hangi olay cagirdi (yalniz olcum, sonucu etkilemez).
func agenda(now: int) -> void:
	work_due = now + _work_end()
	quick = false
	if again:
		due = now + 1
		why = "yeniden"
		return
	var t := (now / Fixed.TICKS_PER_DAY + 1) * Fixed.TICKS_PER_DAY
	why = "gun"
	if not sim.fluid_wait.is_empty() or not sim.comp_wait.is_empty():
		var r := (now / RETRY + 1) * RETRY
		if r < t:
			t = r
			why = "alim_bekliyor"
	for line in _lines:
		var c := now + cross(line[0], line[1], line[2])
		if c < t:
			t = c
			why = "stok_" + String(line[0])
	var was := t
	var clock := NEVER
	for o in sim.orders:
		match o.state:
			Sim.OrderState.TRANSIT:
				clock = mini(clock, o.arrive_tick)
			Sim.OrderState.DOCKING:
				t = mini(t, o.dock_tick + sim.content.scenario.capsule_dock_ticks)
	for rid in flow.cargo.keys():
		if int(flow.rate.get(rid, 0)) < 0 or int(flow.stock.get(rid, 0)) < int(flow.cap.get(rid, 0)):
			t = now + 1
		elif flow.cargo_rate.has(rid):
			t = mini(t, now + int(flow.cargo[rid]) / int(flow.cargo_rate[rid]))
	if t < was:
		why = "kargo"
		was = t
	match sim.buyer_state:
		Sim.BuyerState.TRANSIT, Sim.BuyerState.DOCKING:
			clock = mini(clock, sim.buyer_tick)
		Sim.BuyerState.LOADING:
			t = mini(t, sim.buyer_tick)
	for e in sim.crew_incoming:
		t = mini(t, int(e["arrive"]))
	t = mini(t, now + _parts_ready())
	if t < was:
		why = "alici_ekip_tas"
	quick = clock < t
	if quick:
		why = "varis"
	due = maxi(mini(t, clock), now + 1)


## Stokun bu cizgiyi verilen yonde gecmesine kalan dakika.
func cross(rid: String, line: int, up: bool) -> int:
	var r := int(flow.rate.get(rid, 0))
	if r == 0 or (r > 0) != up:
		return NEVER
	return flow._cross(int(flow.stock.get(rid, 0)), r, line)


## Iki ekip ayni iste ise hizlari toplanir.
func _work_end() -> int:
	var t := NEVER
	for a in _work:
		var speed := 0
		for b in _work:
			if b[0]["ref"] == a[0]["ref"]:
				speed += int(b[1])
		if speed > 0:
			t = mini(t, maxi(Fixed.div_ceil(sim._work_left(a[0]), speed), 1))
	return t


## Uretilen yapi tasi sirada bekleyenin eksigine ne zaman yeter?
func _parts_ready() -> int:
	var need := {}
	if sim.robots_queued > 0:
		need = sim.content.scenario.robot_cost
	elif _waiting:
		for m in sim.build_queue():
			if m.state == Sim.ModuleState.AWAITING:
				need = m.bill_left(sim.content.get_module(m.def_id).cost)
				break
	var t := NEVER
	for rid in need.keys():
		t = mini(t, cross(rid, int(need[rid]) * SCALE, true))
	return t


func run(n: int) -> void:
	flow.run(n)
	for a in _work:
		sim._add_work(a[0], int(a[1]) * n)


# ------------------------------------------------------------------ kararlar ---

## Kararlar Sim'in tamsayi stogunda verilir: once fotograf...
func open() -> void:
	moved = false
	_seen = sim.store.duplicate()
	_own = _seen.hash()


## ...sonra fark. Baskasi (gemi, kapsul) stogu degistirdiyse yeniden bakilir.
func close() -> void:
	if sim.store.hash() != _own:
		again = true
	for rid in sim.store.keys():
		var d := int(sim.store[rid]) - int(_seen.get(rid, 0))
		if d != 0:
			moved = true
			flow.stock[rid] = int(flow.stock.get(rid, 0)) + d * SCALE


## O dakikanin istasyon kararlari, Sim.step() ile ayni sirada.
func decide() -> void:
	again = false
	shifted = false
	if quick:
		# Kapsul ya da alici yol aldi: stoga dokunan bir sey olmadi.
		sim._dock_orders()
		if sim.site == "":
			sim._step_buyer()
		return
	sim._dock_orders()
	_unload()
	if sim.site == "":
		sim._step_buyer()
	# Bir kapsul yetmediyse stok hala cizginin altindadir: ikincisi de simdi.
	_note_use()
	for _i in MAX_ORDERS:
		var next_order := sim._next_order_id
		sim._auto_buys()
		if sim._next_order_id == next_order:
			break
	# Bunlar yalniz moduller degistiyse ya da bekleyen varsa is yapar.
	shifted = _fresh or _waiting or sim.robots_queued > 0 or not sim.crew_incoming.is_empty()
	if shifted:
		_fresh = false
		sim._step_builds()
		sim._land_crew()
		sim._run_replacements()
	_own = sim.store.hash()


## Alim kurali icin gercek tuketim hizi: stok az once degistiyse (kapsul
## bosaldi) hizlar yeniden hesaplanir, kuru depoya gelen su hemen sayilir.
## Moduller degistiyse (surec listesi yeniden kurulacak) eski hiz kalir.
func _note_use() -> void:
	if sim.site != "" or flow._dirty:
		return
	if moved:
		flow.stir()
	flow.ready()
	sim.use_rate = flow.use_rates()


## Otomatik alim ve satisin yeniden bakilacagi stok cizgileri. Yalniz kararda
## cizilir: pazar saatte bir erise de iki karar arasinda yerinden oynamaz.
func draw_lines() -> void:
	if quick:
		return
	_lines = []
	_note_use()
	for rid in flow.cap.keys():
		for line in sim.buy_lines(rid):
			if line > 0:
				_lines.append([rid, int(line) * SCALE, false])
		if sim.site == "" and sim.buyer_state == Sim.BuyerState.NONE:
			var line := sim.sell_line(rid)
			if line > 0:
				_lines.append([rid, line * SCALE, true])


## Yalniz degisenin gerektirdigi yeniden hesaplanir. again: biri otekini
## acabilir (biten modul yer, bosalan iskele sira acar), bir daha bakilir.
func settle(light := false) -> void:
	if light:
		# Yalniz siparis, alici ve stok degisti: moduller ve ekip ayni.
		if moved:
			flow.stir()
		var berths := _berths()
		if berths != _marks[2]:
			_marks[2] = berths
			again = again or _berth_wanted()
		built = false
		return
	_set_grade()
	var marks := _look()
	built = marks[0] != _marks[0]
	if built:
		_fresh = true
		flow.resync()
	elif moved:
		flow.stir()
	if marks[3] != _marks[3]:
		top_due = true
	if built or marks[1] != _marks[1] or marks[3] != _marks[3]:
		plan_due = true
	if built or (marks[2] != _marks[2] and _berth_wanted()):
		again = true
	_marks = marks


## Asteroit kendi regolitini kazar: depodaki tenor adayinkidir.
func _set_grade() -> void:
	var t := sim.content.get_target(sim.site)
	if t == null:
		return
	for m in sim.modules:
		var d := sim.content.get_module(m.def_id)
		if m.is_built() and d.has_process() and int(sim.proc_of(m, false).outputs.get("regolith", 0)) > 0:
			sim.grade_water = t.water_permille
			sim.grade_carbon = t.carbon_permille
			sim.grade_metal = t.metal_permille
			sim.grade_nickel = t.nickel_permille
			sim.grade_pgm = t.pgm_permille
			sim.grade_ree = t.ree_permille
			return


## Bosalacak iskeleyi bekleyen var mi?
func _berth_wanted() -> bool:
	if sim.buyer_state == Sim.BuyerState.WAITING:
		return true
	for o in sim.orders:
		if o.state == Sim.OrderState.WAITING_BERTH:
			return true
	return false


## [hizlari kuran, isleri dagitan, yer acan, bilim] durumun ozetleri.
func _look() -> Array:
	var w := sim.world()
	var a := [sim.crew, _tally(w.research), sim.modules.size(), sim.grade_water, sim.grade_carbon,
		sim.grade_metal, sim.grade_nickel, sim.grade_pgm, sim.grade_ree]
	var b := [sim.robots_built, w.nea_found.size()]
	_waiting = false
	for i in sim.modules.size():
		var m: Sim.StationModule = sim.modules[i]
		var done: bool = m.state >= Sim.ModuleState.IDLE
		_waiting = _waiting or not done
		a.append(m.id * 4 + (2 if m.enabled else 0) + (1 if done else 0))
		if m.state >= Sim.ModuleState.BUILDING:
			b.append(m.id * 2 + (1 if done else 0))
	# Kizaktaki geminin kutlesi, buradaki geminin robotu ve murettebati sayilir.
	for sh in w.ships:
		if sh.at == sim.station_id and sh.state != Sim.ShipState.TRANSIT:
			a.append([sh.id, sh.slipway, mini(sh.state, Sim.ShipState.DOCKING)])
	return [a.hash(), b.hash(), _berths(),
		[a, w.research_queue, w.institute_level,
			w.anomalies_solved.size()].hash()]


func _berths() -> int:
	var held := 0
	for sh in sim.world().ships:
		if sh.at == sim.station_id and sh.state == Sim.ShipState.BERTHED:
			held += 1
	return (held * 1000 + sim.orders.size()) * 100000 + sim.buyer_port


## Sozlugun sira tanimayan ozeti: kayittan donen sozlugun sirasi degisir.
static func _tally(d: Dictionary) -> int:
	var n := 0
	for k in d.keys():
		n += [k, d[k]].hash()
	return n


## Bagli siparisler: depoda yer oldugu kadar iner, kalani iskelede bekler.
func _unload() -> void:
	sim.port_locked = false
	var left: Array = []
	for o in sim.orders:
		if o.state != Sim.OrderState.BERTHED:
			left.append(o)
			continue
		if not _hold.has(o.id):
			_hold[o.id] = {}
			for rid in o.items.keys():
				_hold[o.id][rid] = int(o.items[rid]) * SCALE
		var rest := 0
		var keys: Array = _hold[o.id].keys()
		keys.sort()
		for rid in keys:
			var have := int(flow.stock.get(rid, 0))
			var n := clampi(int(flow.cap.get(rid, 0)) - have, 0, int(_hold[o.id][rid]))
			if n > 0:
				moved = true
				flow.stock[rid] = have + n
				sim.store[rid] = flow.amount(rid)
				_seen[rid] = sim.store[rid]
			_hold[o.id][rid] = int(_hold[o.id][rid]) - n
			o.items[rid] = Fixed.div_ceil(_hold[o.id][rid], SCALE)
			rest += int(_hold[o.id][rid])
		if rest > 0:
			left.append(o)
			sim.port_locked = true
		else:
			_hold.erase(o.id)
	if left.size() != sim.orders.size():
		sim.orders = left
	_aim_cargo()


## Iskelede bekleyen kargonun sirada ilk olani, kaynak basina.
func _aim_cargo() -> void:
	flow.cargo = {}
	_cargo_of = {}
	for o in sim.orders:
		if not _hold.has(o.id):
			continue
		for rid in _hold[o.id].keys():
			if int(_hold[o.id][rid]) > 0 and not flow.cargo.has(rid):
				flow.cargo[rid] = _hold[o.id][rid]
				_cargo_of[rid] = o.id


# --------------------------------------------------------------- Sim ile esleme ---

## Ince olcekli degerleri Sim'in tamsayilarina yazar (asagi yuvarlayarak).
func pull(now: int) -> void:
	sim.tick = now
	sim.sunlit = sim.site != "" or Fixed.is_sunlit(now)
	for rid in flow.stock.keys():
		sim.store[rid] = flow.amount(rid)
	for o in sim.orders:
		if _hold.has(o.id):
			for rid in _hold[o.id].keys():
				if int(_cargo_of.get(rid, 0)) == o.id:
					_hold[o.id][rid] = flow.cargo[rid]
				o.items[rid] = Fixed.div_ceil(_hold[o.id][rid], SCALE)
	sim.altitude = flow.altitude / SCALE
