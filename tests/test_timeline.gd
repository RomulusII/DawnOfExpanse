extends TestCase
## Zaman cizelgesi (docs/16, asama 2): insaat, bakim, siparis, alici, arastirma,
## tarama, maas ve faizle birlikte 1 haftalik tek adim, dakikalik adimlarla
## BIREBIR ayni olmali. Dakikalik kosuda her dakika hizlar bastan hesaplanir.

const WEEK := 7 * Fixed.TICKS_PER_DAY

var db: ContentDb


func expected_stages() -> Array[String]:
	return ["esitlik", "insaat", "kargo", "bilim", "para", "satis", "emir", "asteroit", "gemi", "kizak", "eski", "maliyet"]


func run() -> void:
	db = ContentLoader.new().load_all()
	_test_busy()
	_test_build()
	_test_cargo()
	_test_science()
	_test_money()
	_test_sale()
	_test_act()
	_test_fleet()
	_test_trip()
	_test_slipway()
	_test_against_minutes()
	_test_cost()


func _state(t: Timeline) -> String:
	var crumbs: Array = []
	for d in [t._crumb, t._open]:
		crumbs.append(Sim._canon(d))
	for p in t.posts:
		crumbs.append([Sim._canon(p.flow.stock), Sim._canon(p._hold)])
	return str([t.now, t.money, t._debt, t.flow.altitude, crumbs]) + t.sim.fingerprint()


func _where(a: String, b: String) -> String:
	for i in mini(a.length(), b.length()):
		if a[i] != b[i]:
			return "...%s | %s" % [a.substr(maxi(i - 60, 0), 110), b.substr(maxi(i - 60, 0), 110)]
	return ""


func _same(sim: Sim, minutes: int, label: String) -> Timeline:
	var jump := Timeline.new(sim.clone())
	jump.advance(minutes)
	var want := _state(jump)
	var slow := Timeline.new(sim.clone())
	for _i in minutes:
		slow.invalidate()
		slow.advance(1)
	var got := _state(slow)
	check(got == want, "%s: dakika dakika farkli %s" % [label, _where(got, want)])
	var parts := Timeline.new(sim.clone())
	var left := minutes
	var k := 0
	while left > 0:
		var n := mini(left, [1, 7, 60, 333, 1000][k % 5])
		if k % 3 == 0:
			parts.invalidate()
		parts.advance(n)
		left -= n
		k += 1
	got = _state(parts)
	check(got == want, "%s: parcali adim farkli %s" % [label, _where(got, want)])
	return jump


func _put(sim: Sim, ids: Array) -> void:
	for id in ids:
		sim._spawn_built(id, 1000 + sim._next_id * 20, 0)
	sim._recalc_station()


func _plan(sim: Sim, id: String) -> Sim.StationModule:
	_put(sim, [id])
	var m: Sim.StationModule = sim.modules.back()
	m.state = Sim.ModuleState.AWAITING
	sim._recalc_station()
	return m


## Her seyin birden oldugu haftalar.
func _busy(start: String, k: int) -> Sim:
	var sim := Sim.new(db, "", null, start)
	_put(sim, ["solar", "solar", "radiator", "battery", "electrolyzer", "tank_water", "tank_gas",
		"tank_cryo", "ship_port", "habitat", "rd_core", "observatory", "warehouse"])
	for i in sim.modules.size():
		sim.modules[i].wear = (i * 7919 + k * 3571) % 60000
	sim.crew = 3
	sim.crew_incoming = [{ "n": 1, "arrive": 700 + k }]
	sim.credits = [200000, -5000, 3000][k % 3]
	sim.auto_water = true
	sim.auto_comp_buy = k % 2 == 0
	sim.auto_comp_sell = true
	sim.institute_level = 1
	sim.institute_budget = sim.institute_max_budget()
	for id in db.science_order:
		if sim.queue_blocker(id) == "":
			sim._do_queue_research(id, -1)
	sim.research["kes_spec_water"] = 1
	sim._effects_valid = false
	for id in ["solar", "electrolyzer", "tank_water"]:
		_plan(sim, id)
	sim.robots_queued = 1
	for rid in ["water", "o2", "propellant", "struct", "mech", "elec"]:
		sim.store[rid] = sim.capacity_of(rid) * ((k + rid.length()) % 4) / 4
	return sim


func _test_busy() -> void:
	var k := 0
	for start in db.scenario.starts.keys():
		for _i in 2:
			_same(_busy(start, k), WEEK if k == 0 else 2 * Fixed.TICKS_PER_DAY, "%s %d" % [start, k])
			k += 1
	stage_done("esitlik")


func _test_build() -> void:
	var sim := Sim.new(db)
	_put(sim, ["solar", "solar", "tank_water"])
	sim.robots_built = 0
	var m := _plan(sim, "solar")
	for rid in db.get_module("solar").cost.keys():
		sim.store[rid] = int(db.get_module("solar").cost[rid])
	var t := Timeline.new(sim)
	t.advance(1)
	eq(m.state, Sim.ModuleState.BUILDING, "malzemesi tamam modul baslamadi")
	t.advance(30 * Fixed.TICKS_PER_DAY)
	check(m.is_built(), "insaat bitmedi")
	stage_done("insaat")


## Dolu depoda kargo iskelede bekler ve yalniz tuketilen kadar iner.
func _test_cargo() -> void:
	var sim := Sim.new(db)
	_put(sim, ["solar", "solar", "habitat", "electrolyzer", "tank_water", "thruster", "tank_cryo"])
	sim.crew = 2
	for rid in sim.store_capacity.keys():
		sim.store[rid] = sim.capacity_of(rid)
	var first := sim._next_order_id
	for o2 in [300, 200]:
		var o := Sim.Order.new()
		o.id = sim._next_order_id
		sim._next_order_id += 1
		o.supplier_id = db.supplier_order[0]
		o.items = { "o2": o2 * 2, "water": 1000 }
		o.arrive_tick = 10
		sim.orders.append(o)
	var before := _held(sim, "o2")
	var t := _same(sim, 3000, "dolu depo")
	lte(_held(t.sim, "o2"), before, "kargo yoktan oksijen yaratti")
	t.advance(20 * Fixed.TICKS_PER_DAY)
	for o in t.sim.orders:
		gte(o.id, first + 2, "kargo hic inmedi %s" % str(o.items))
	stage_done("kargo")


func _held(sim: Sim, rid: String) -> int:
	return sim.amount_of(rid) + sim.incoming_of(rid)


func _test_science() -> void:
	var sim := Sim.new(db)
	sim.credits = 100000000
	sim.institute_level = 1
	sim.institute_budget = sim.institute_max_budget()
	var id := ""
	for sid in db.science_order:
		if sim._do_queue_research(sid, -1):
			id = sid
			break
	var cost := sim.research_cost(id)
	var per_hour := sim.institute_budget / db.science.credits_per_point
	var t := Timeline.new(sim)
	t.advance(Fixed.div_ceil(cost * 60, per_hour) + 1)
	check(sim.research_stage_index(id) > 0 or sim.research_level(id) > 0, "arastirma suresinde bitmedi")
	eq(int(sim.ledger_totals().get("institute", 0)) < 0, true, "enstitu deftere yazilmadi")
	stage_done("bilim")


func _test_money() -> void:
	var sim := Sim.new(db)
	_put(sim, ["habitat"])
	sim.crew = 2
	sim.credits = -100000
	for rid in sim.store_capacity.keys():
		sim.store[rid] = sim.capacity_of(rid)
	var wages := sim.wages_per_day()
	var t := Timeline.new(sim)
	t.advance(Fixed.TICKS_PER_DAY)
	eq(sim.interest_last, sim.daily_interest(100000 * Fixed.TICKS_PER_DAY), "gunluk faiz")
	eq(sim.credits, -100000 - wages - sim.interest_last, "gun sonu kasa")
	# Kasa gun icinde eksiden artiya gecerken borc toplami formulden cikar.
	for pair in [[-5000, 7], [5000, -7], [-7000, 7], [0, -3], [-10, -1], [0, 3]]:
		t.money = pair[0]
		t._money_rate = pair[1]
		t._debt = 0
		var want := 0
		for i in range(1, 1441):
			want += maxi(-(int(pair[0]) + int(pair[1]) * i), 0)
		t._owe(1440)
		eq(t._debt, want, "borc toplami %s" % str(pair))
	stage_done("para")


func _test_sale() -> void:
	var sim := Sim.new(db)
	_put(sim, ["ship_port", "tank_cryo"])
	sim.store["propellant"] = sim.capacity_of("propellant")
	var cash := sim.credits
	var t := Timeline.new(sim)
	t.advance(2 * Fixed.TICKS_PER_DAY)
	check(not sim.buyer_last.is_empty(), "alici gelmedi")
	gte(sim.credits, cash + 1, "satis kasaya girmedi")
	stage_done("satis")


## Safak + `count` asteroit madeni: tasiyicilar, is gemisi, arastirma gemisi.
func _fleet(count: int, k: int) -> Sim:
	var sim := _busy("normal", k)
	_put(sim, ["thruster", "ship_port", "ship_port"])
	sim.credits = 5000000
	sim.asteroids_found = true
	for i in count:
		var t: ContentDb.NeaTarget = db.nea_targets()[i]
		var o := Sim.new(db, t.id, sim)
		o.station_id = sim._next_station_id
		sim._next_station_id += 1
		sim.outposts.append(o)
		_put(o, ["general_store", "solar", "solar", "solar", "solar", "radiator", "radiator", "tank_water",
			"tank_gas", "tank_cryo", "regolith_digger", "refinery", "regolith_silo", "carbon_silo", "electrolyzer",
			"habitat", "ship_port"])
		o._ensure_capsule_dock()
		o.auto_comp_buy = true
		o.crew = 2
		_plan(o, "solar")
		for rid in ["water", "o2", "propellant", "struct", "mech", "elec"]:
			o.store[rid] = o.capacity_of(rid) * ((k + i + rid.length()) % 4) / 4
		_ship(sim, "tanker").auto = true
	sim.outpost_limits["water"] = [10, 40]
	var manual := _ship(sim, "tanker")
	manual.manifest = true
	manual.routes = [1]
	manual.fast = true
	manual.deliver = { "propellant": 20000 }
	manual.bring = ["water", "carbon"]
	return sim


func _ship(sim: Sim, id: String) -> Sim.Ship:
	var sh := Sim.Ship.new()
	sh.id = sim._next_ship_id
	sim._next_ship_id += 1
	sh.design = db.get_ship(id).design.duplicate(true)
	sh.def_id = id
	sh.state = Sim.ShipState.WAITING
	sh.fuel = sim.ship_def(sh).fuel_capacity
	sim.ships.append(sh)
	return sh


func _test_fleet() -> void:
	for k in 2:
		var t := _same(_fleet(k + 1, k), 2 * Fixed.TICKS_PER_DAY, "filo %d" % k)
		check(t.sim.ships.any(func(s): return s.state == Sim.ShipState.TRANSIT or s.at > 0), "filo %d: gemi kalkmadi" % k)
		gte(t.posts.size(), k + 2, "asteroit cizelgede yok")
	stage_done("asteroit")


## Tasiyici madenden su getirir; dakika hesabiyla ayni duzeyde.
func _test_trip() -> void:
	var src := _fleet(1, 0)
	src.outposts[0].store["water"] = src.outposts[0].capacity_of("water")
	var t := Timeline.new(src.clone())
	var old := src.clone()
	t.advance(5 * Fixed.TICKS_PER_DAY)
	old.run_ticks(5 * Fixed.TICKS_PER_DAY)
	var where := func(sim: Sim) -> Array:
		return sim.ships.map(func(sh): return [sh.at, sh.state, sh.stall])
	eq(str(where.call(t.sim)), str(where.call(old)), "gemiler dakika hesabindakiyle ayni yerde degil")
	t.advance(35 * Fixed.TICKS_PER_DAY)
	check(not t.flow.fallen, "us dustu")
	check(t.sim.mine_water, "tasiyici madenden su getirmedi")
	stage_done("gemi")


## Kizakta insaat: malzeme ayrilir, is havuzu bitirir, gemi hazir olur.
func _test_slipway() -> void:
	var sim := Sim.new(db)
	_put(sim, ["warehouse", "slipway", "ship_port", "robot_station", "thruster", "solar", "solar", "tank_cryo"])
	var sh := _ship(sim, "tanker")
	sh.state = Sim.ShipState.AWAITING
	sh.slipway = sim.modules.filter(func(m): return m.def_id == "slipway")[0].id
	sh.fuel = 0
	sim.store["propellant"] = sim.capacity_of("propellant")
	for rid in ["struct", "mech", "elec"]:
		sim.store[rid] = 0
	sim.auto_comp_buy = true
	sim.credits = 10000000
	var t := _same(sim, Fixed.TICKS_PER_DAY, "kizak")
	gte(t.sim.ships[0].state, Sim.ShipState.BUILDING, "gemi insaati baslamadi")
	t.advance(60 * Fixed.TICKS_PER_DAY)
	gte(t.sim.ships[0].state, Sim.ShipState.READY, "gemi bitmedi")
	stage_done("kizak")


## Oyuncunun emri hangi adimla gelinirse gelinsin ayni sonucu verir.
func _test_act() -> void:
	var src := _busy("normal", 1)
	src.credits = 500000
	var sid: String = db.supplier_order[0]
	var acts := [{ "type": "order", "supplier": sid, "items": { "water": 5000 } },
		{ "type": "set_altitude", "altitude": 420000 },
		{ "type": "toggle", "module": src.modules[4].id, "enabled": false }]
	var out: Array = []
	for step in [997, 1]:
		var t := Timeline.new(src.clone())
		for a in acts:
			for _i in 997 / step:
				if step == 1:
					t.invalidate()
				t.advance(step)
			check(t.act(a), "emir reddedildi: %s" % str(a))
		t.advance(997)
		out.append(_state(t))
	check(out[0] == out[1], "emirli kosu adima gore degisiyor %s" % _where(out[0], out[1]))
	stage_done("emir")


## Bugunku dakika hesabiyla karsilastirma: ayni moduller kurulur, ayni bilim
## biter, ticaret ayni duzeyde kalir. Hard'da iticisiz us iki yolda da duser.
func _test_against_minutes() -> void:
	for start in ["easy", "normal"]:
		var old := _busy(start, 0)
		var t := Timeline.new(old.clone())
		t.advance(WEEK)
		old.run_ticks(WEEK)
		var built := func(sim: Sim) -> int:
			return sim.modules.filter(func(m): return m.is_built()).size()
		eq(built.call(t.sim), built.call(old), "%s: kurulu modul sayisi" % start)
		eq(Sim._canon(t.sim.research), Sim._canon(old.research), "%s: biten arastirma" % start)
		var a := int(t.sim.ledger_totals().get("sale:propellant", 0))
		var b := int(old.ledger_totals().get("sale:propellant", 0))
		gte(a * 100, b * 75, "%s: yakit satisi cok dustu (%d / %d)" % [start, a, b])
		lte(a * 100, b * 125, "%s: yakit satisi cok artti (%d / %d)" % [start, a, b])
	stage_done("eski")


## Maliyet gecen sureyle degil olayla buyur.
func _test_cost() -> void:
	var t := Timeline.new(_busy("normal", 0))
	t.advance(90 * Fixed.TICKS_PER_DAY)
	eq(t.now, 90 * Fixed.TICKS_PER_DAY, "us dustu")
	lte(t.turns, 90 * 60, "cok fazla karar")
	stage_done("maliyet")
