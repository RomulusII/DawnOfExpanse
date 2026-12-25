class_name Timeline
extends RefCounted
## Zaman cizelgesi (docs/16, asama 2): Safak'in butun isleri olaydan olaya
## ilerler. Surekli olanlar (uretim, insaat ve bakim isi, arastirma, tarama,
## kasa, faiz) "baslangic + hiz * sure" ile bulunur; kararlar (malzeme ayirma,
## siparis, alici, maas) Sim'in KENDI islevleriyle, olayin tam dakikasinda verilir.
##
## Esitlik: kararlar yalniz belirli dakikalarda verilir ve o dakikalar adim
## boyundan bagimsizdir: bir isin bittigi, bir seyin vardigi, stokun alis ya da
## satis cizgisini gectigi dakika ve gun basi. advance() hicbirini atlamaz.
##
## Sim'i DEGISTIRIR. Asteroit istasyonlari ve gemi yolculugu asama 3'tedir.

const SCALE := Flow.SCALE
const NEVER := Flow.NEVER

var sim: Sim
var flow: Flow
var now: int = 0
var money: int = 0                 ## kasa * SCALE
var turns: int = 0                 ## karar dakikasi sayisi (olcum)

var _debt: int = 0                 ## bugun biriken borc * dakika * SCALE
var _money_rate: int = 0
var _books: Dictionary = {}        ## defter kalemi -> hiz * SCALE / dakika
var _open: Dictionary = {}         ## defter kalemi -> yazilmamis tutar * SCALE
var _work: Array = []              ## [[is, dakikada is], ...]
var _study: Dictionary = {}        ## yer -> { id, rate }
var _crumb: Dictionary = {}        ## dugum -> puanin kesri * SCALE
var _scan: int = 0
var _hold: Dictionary = {}         ## siparis id -> { kaynak: kalan * SCALE }
var _cargo_of: Dictionary = {}     ## kaynak -> kargosu sirada olan siparis
## Son karardaki durumun ozetleri: hizlari kuran, isleri dagitan, yer acan.
var _marks: Array = [0, 0, 0, 0]
var _lines: Array = []             ## [[kaynak, stok * SCALE, yukari mi], ...]
var _top: Dictionary = {}          ## yer -> kuyrukta arastirilabilen ilk dugum
var _work_due: int = 0             ## bir insaat ya da bakim isinin bitecegi dakika
var _plan_due: bool = true
var _due: int = 0                  ## siradaki karar dakikasi
var _again: bool = true            ## bir sey degisti: sonraki dakika yeniden bak
var _supplied: bool = true


func _init(world: Sim) -> void:
	sim = world
	flow = Flow.new(world)
	now = world.tick
	money = world.credits * SCALE
	_debt = world.debt_minutes * SCALE
	_supplied = world.crew_supplied
	_again = true


func advance(minutes: int) -> void:
	while minutes > 0 and not flow.fallen:
		var n := mini(minutes, _next())
		_run(n)
		minutes -= n
		if flow.fallen:
			break
		if now >= _due:
			_decide()
		elif now >= _work_due or flow.worn:
			_plan_due = true
			_settle(false)
		flow.worn = false
	_pull()
	if flow.fallen:
		sim.deorbited = true


## Oyuncunun emri: simdi uygulanir, sonuclari sonraki dakikada islenir.
func act(action: Dictionary) -> bool:
	_pull()
	var seen := sim.store.duplicate()
	var cash := sim.credits
	if not sim.apply_action(action):
		return false
	_take(seen, cash)
	flow.resync()
	_top = {}
	_plan_due = true
	_again = true
	return true


## Hizlari bastan hesaplatir (test: sonuc degismemeli).
func invalidate() -> void:
	flow.invalidate()
	_plan_due = true


# ------------------------------------------------------------------ hizlar ---

## Siradaki olaya kalan dakika.
func _next() -> int:
	var n := flow.ready()
	sim.brownout = flow.brownout
	sim.overheat = flow.overheat
	sim.crew_supplied = flow.crew_supplied
	if flow.crew_supplied != _supplied:
		_supplied = flow.crew_supplied
		_plan_due = true
	if _plan_due:
		_plan()
	_money_rate = flow.credit_rate
	_books = {}
	for p in flow.procs:
		if p.credits > 0 and p.level > 0:
			var cat := "sale:" + String(sim.modules[p.module].def_id)
			_books[cat] = int(_books.get(cat, 0)) + p.level * p.credits
	if _study.has("D"):
		var pay := sim.institute_budget * (SCALE / Fixed.TICKS_PER_HOUR)
		_books["institute"] = -pay
		_money_rate -= pay
	_due = _agenda()
	_work_due = now + _work_end()
	return maxi(mini(n, mini(_due, _work_due) - now), 1)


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


## Kim ne yapiyor: is gucu, arastirma, tarama. Modul, ekip ya da is degisince.
func _plan() -> void:
	_plan_due = false
	_pull()
	if _top.is_empty():
		_top = { "D": sim._first_researchable("D"), "Y": sim._first_researchable("Y") }
	var split := sim.staff_split(false, 1 if _top["Y"] != "" else 0)
	_work = sim._assign_work(split)
	_study = {}
	sim.research_rate = { "D": 0, "Y": 0 }
	var sc := sim.content.science
	if not sim.institute_unpaid and _pays_institute():
		_study_at("D", sim.institute_budget / sc.credits_per_point)
	_study_at("Y", sim.station_points(split))
	_scan = sim.station_observe(split) if sim.asteroid_search_blocker() == "" else 0


func _pays_institute() -> bool:
	return sim.institute_level > 0 and sim.institute_budget > 0 and String(_top.get("D", "")) != ""


## points: saatlik puan. Bonus hizin icindedir.
func _study_at(place: String, points: int) -> void:
	var id := String(_top.get(place, ""))
	if id == "" or points <= 0:
		return
	var mult := 1000
	if place == "Y" and sim.rd_bonus_fields().has(sim.content.get_science(id).field):
		mult += sim.content.science.addon_bonus
	sim.research_rate[place] = points * mult / 1000
	_study[place] = { "id": id, "rate": points * mult * (SCALE / Fixed.TICKS_PER_HOUR) / 1000 }


func _study_left(id: String) -> int:
	return (sim.research_cost(id) - sim.research_points(id)) * SCALE - int(_crumb.get(id, 0))


# ---------------------------------------------------------------- cizelge ---

## Siradaki karar dakikasi.
func _agenda() -> int:
	if _again:
		return now + 1
	var t := (now / Fixed.TICKS_PER_DAY + 1) * Fixed.TICKS_PER_DAY
	for line in _lines:
		var r := int(flow.rate.get(line[0], 0))
		if r != 0 and (r > 0) == bool(line[2]):
			t = mini(t, now + flow._cross(int(flow.stock.get(line[0], 0)), r, line[1]))
	for o in sim.orders:
		match o.state:
			Sim.OrderState.TRANSIT:
				t = mini(t, o.arrive_tick)
			Sim.OrderState.DOCKING:
				t = mini(t, o.dock_tick + sim.content.scenario.dock_ticks)
	for rid in flow.cargo.keys():
		if int(flow.rate.get(rid, 0)) < 0 or int(flow.stock.get(rid, 0)) < int(flow.cap.get(rid, 0)):
			t = now + 1
		elif flow.cargo_rate.has(rid):
			t = mini(t, now + int(flow.cargo[rid]) / int(flow.cargo_rate[rid]))
	if sim.buyer_state != Sim.BuyerState.NONE and sim.buyer_state != Sim.BuyerState.WAITING:
		t = mini(t, sim.buyer_tick)
	for e in sim.crew_incoming:
		t = mini(t, int(e["arrive"]))
	if sim.institute_upgrade_at > 0:
		t = mini(t, sim.institute_upgrade_at)
	for place in _study.keys():
		t = mini(t, now + Fixed.div_ceil(_study_left(_study[place]["id"]), _study[place]["rate"]))
	if _scan > 0:
		t = mini(t, now + Fixed.div_ceil(sim.nea_search_need() - sim.nea_search_pts, _scan))
	if _study.has("D"):
		var free := money + sim.credit_limit() * SCALE
		t = mini(t, now + flow._cross(free, _money_rate, sim.institute_budget * SCALE))
	t = mini(t, now + _parts_ready())
	return maxi(t, now + 1)


## Iki ekip ayni iste ise hizlari toplanir.
func _work_end() -> int:
	var t := NEVER
	for a in _work:
		var speed := 0
		for b in _work:
			if b[0]["ref"] == a[0]["ref"]:
				speed += int(b[1])
		if speed > 0:
			t = mini(t, Fixed.div_ceil(sim._work_left(a[0]), speed))
	return t


## Uretilen yapi tasi sirada bekleyenin eksigine ne zaman yeter?
func _parts_ready() -> int:
	var need := {}
	if sim.robots_queued > 0:
		need = sim.content.scenario.robot_cost
	else:
		for m in sim.build_queue():
			if m.state == Sim.ModuleState.AWAITING:
				need = m.bill_left(sim.content.get_module(m.def_id).cost)
				break
	var t := NEVER
	for rid in need.keys():
		var r := int(flow.rate.get(rid, 0))
		if r > 0:
			t = mini(t, flow._cross(int(flow.stock[rid]), r, int(need[rid]) * SCALE))
	return t


# ----------------------------------------------------------------- ilerleme ---

func _run(n: int) -> void:
	flow.run(n)
	now += n
	_owe(n)
	for cat in _books.keys():
		_open[cat] = int(_open.get(cat, 0)) + int(_books[cat]) * n
	if not _work.is_empty():
		_copy_wear()
		for a in _work:
			sim._add_work(a[0], int(a[1]) * n)
		for i in sim.modules.size():
			flow.wear[i] = sim.modules[i].wear
	for place in _study.keys():
		var id: String = _study[place]["id"]
		var fine := int(_crumb.get(id, 0)) + int(_study[place]["rate"]) * n
		sim.research_progress[id] = sim.research_points(id) + fine / SCALE
		_crumb[id] = fine % SCALE
	sim.nea_search_pts += _scan * n


## Kasa ve borc: her dakikanin sonundaki borcun toplami, seri toplamiyla.
func _owe(n: int) -> void:
	var c := money
	var r := _money_rate
	money = c + r * n
	if c < 0 and money <= 0:
		_debt -= c * n + r * (n * (n + 1) / 2)
	elif c < 0 or money < 0:
		# Isaret arada degisti: borclu dakikalar bastaki ya da sondaki k tanedir.
		if c < 0:
			var k := mini((-c) / r, n)
			_debt -= c * k + r * (k * (k + 1) / 2)
		else:
			var first := c / -r + 1
			var k := n - first + 1
			_debt -= c * k + r * ((first + n) * k / 2)


# ------------------------------------------------------------------ kararlar ---

## O dakikanin kararlari, Sim.step() ile ayni sirada.
func _decide() -> void:
	turns += 1
	_again = false
	_pull()
	var seen := sim.store.duplicate()
	var cash := sim.credits
	var next_order := sim._next_order_id

	sim._dock_orders()
	var moved := _unload(seen)
	sim._step_buyer()
	sim._auto_buys()
	sim._step_builds()
	sim._land_crew()
	sim._run_replacements()
	if now % Fixed.TICKS_PER_DAY == 0:
		sim._prune_auto_log()
		sim._ledger_roll()
		sim._step_payroll()
		sim.debt_minutes = _debt / SCALE
		_debt = 0
		sim._charge_interest()
	_learn()
	sim._note_built()

	if _take(seen, cash):
		moved = true
	_settle(moved)
	# Yeni siparis: stok hala cizginin altindaysa bir kapsul daha gerekebilir.
	if sim._next_order_id != next_order:
		_again = true
	_draw_lines()


## Otomatik alim ve satisin yeniden bakilacagi stok cizgileri. Yalniz kararda
## cizilir: pazar saatte bir erise de iki karar arasinda yerinden oynamaz.
func _draw_lines() -> void:
	_lines = []
	for rid in flow.cap.keys():
		for line in sim.buy_lines(rid):
			if line > 0:
				_lines.append([rid, int(line) * SCALE, false])
		if sim.buyer_state == Sim.BuyerState.NONE:
			var line := sim.sell_line(rid)
			if line > 0:
				_lines.append([rid, line * SCALE, true])


## Yalniz degisenin gerektirdigi yeniden hesaplanir. _again: biri otekini
## acabilir (biten modul yer, bosalan iskele sira acar), bir daha bakilir.
func _settle(moved: bool) -> void:
	var marks := _look()
	var built: bool = marks[0] != _marks[0]
	if built:
		flow.resync()
	elif moved:
		flow.invalidate()
	if marks[3] != _marks[3]:
		_top = {}
	if built or marks[1] != _marks[1] or marks[3] != _marks[3]:
		_plan_due = true
	_again = built or (marks[2] != _marks[2] and _berth_wanted())
	_marks = marks


## Bosalacak iskeleyi bekleyen var mi?
func _berth_wanted() -> bool:
	if sim.buyer_state == Sim.BuyerState.WAITING:
		return true
	for o in sim.orders:
		if o.state == Sim.OrderState.WAITING_BERTH:
			return true
	return false


func _learn() -> void:
	if sim.institute_upgrade_at > 0 and now >= sim.institute_upgrade_at:
		sim.institute_upgrade_at = 0
		sim.institute_level += 1
	for place in _study.keys():
		var id: String = _study[place]["id"]
		if _study_left(id) <= 0:
			_crumb.erase(id)
			sim._advance_research(id)
	sim.institute_unpaid = _pays_institute() and sim.spendable() < sim.institute_budget
	if _scan > 0 and sim.nea_search_pts >= sim.nea_search_need():
		sim.nea_search_pts = 0
		sim.nea_found.append(sim.next_nea_target())


## [hizlari kuran, isleri dagitan, yer acan] durumun ozetleri.
func _look() -> Array:
	var a := [sim.crew, sim.research, sim.modules.size()]
	var b := [sim.robots_built, sim.nea_found.size(), sim.institute_unpaid]
	for i in sim.modules.size():
		var m: Sim.StationModule = sim.modules[i]
		var c := flow._condition(i) if i < flow.wear.size() and flow._iv[i] > 0 else sim.condition(m)
		a.append(m.id * 16 + maxi(c, Sim.Condition.DUE) * 4 + (2 if m.enabled else 0) + (1 if m.is_built() else 0))
		if m.is_paid():
			b.append(m.id * 4 + c)
	return [a.hash(), b.hash(), [sim.orders.size(), sim.buyer_port].hash(),
		[a, sim.research_stage, sim.research_queue, sim.institute_level].hash()]


## Bagli siparisler: depoda yer oldugu kadar iner, kalani iskelede bekler.
func _unload(seen: Dictionary) -> bool:
	var moved := false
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
				seen[rid] = sim.store[rid]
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
	return moved


# --------------------------------------------------------------- Sim ile esleme ---

func _copy_wear() -> void:
	for i in sim.modules.size():
		sim.modules[i].wear = flow.wear[i]


## Ince olcekli degerleri Sim'in tamsayilarina yazar (asagi yuvarlayarak).
func _pull() -> void:
	# Defter once yazilir: birikenler biten gunundur.
	for cat in _open.keys():
		var whole: int = int(_open[cat]) / SCALE
		if whole != 0:
			_open[cat] = int(_open[cat]) - whole * SCALE
			sim._book(cat, whole)
	# Pazar her saat basi bir kez erir.
	for _h in now / Fixed.TICKS_PER_HOUR - sim.tick / Fixed.TICKS_PER_HOUR:
		if sim.market.is_empty():
			break
		sim._fade_market()
	sim.tick = now
	sim.sunlit = Fixed.is_sunlit(now)
	for rid in flow.stock.keys():
		sim.store[rid] = flow.amount(rid)
	for o in sim.orders:
		if _hold.has(o.id):
			for rid in _hold[o.id].keys():
				if int(_cargo_of.get(rid, 0)) == o.id:
					_hold[o.id][rid] = flow.cargo[rid]
				o.items[rid] = Fixed.div_ceil(_hold[o.id][rid], SCALE)
	_copy_wear()
	sim.altitude = flow.altitude / SCALE
	sim.credits = Fixed.div_floor(money, SCALE)
	sim.debt_minutes = _debt / SCALE


## Sim'in kararlarinin stokta ve kasada yaptigi farki alir. Stok degistiyse true.
func _take(seen: Dictionary, cash: int) -> bool:
	var moved := false
	for rid in sim.store.keys():
		var d := int(sim.store[rid]) - int(seen.get(rid, 0))
		if d != 0:
			moved = true
			flow.stock[rid] = int(flow.stock.get(rid, 0)) + d * SCALE
	money += (sim.credits - cash) * SCALE
	return moved
