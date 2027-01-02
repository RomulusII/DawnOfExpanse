extends TestCase
## Akis cekirdegi (docs/16): 1 haftalik tek adim, 10.080 tane 1 dakikalik adimla
## BIREBIR ayni sonucu vermeli. Dakikalik kosuda her dakika hizlar bastan
## hesaplanir; yani onbellek degil, formulun kendisi sinanir.

const WEEK := 7 * Fixed.TICKS_PER_DAY

var db: ContentDb
var _worlds: Array = []    ## alt istasyon dunyasini zayif tutar; burada yasar


func expected_stages() -> Array[String]:
	return ["esitlik", "rastgele", "denge", "irtifa", "guc", "depo", "olay_sayisi"]


func run() -> void:
	db = ContentLoader.new().load_all()
	_test_starts()
	_test_random()
	_test_mass()
	_test_altitude()
	_test_power()
	_test_store()
	_test_event_count()


func _state(f: Flow) -> String:
	var procs: Array = []
	for p in f.procs:
		procs.append([p.module, p.total])
	var keys: Array = f.stock.keys()
	keys.sort()
	var stock: Array = []
	for k in keys:
		stock.append([k, f.stock[k], f.vented.get(k, 0)])
	return str([f.minute, stock, f.credits, f.altitude, procs, f.fallen])


## Tek atlayis = dakika dakika = duzensiz parcalar.
func _same(sim: Sim, minutes: int, label: String) -> Flow:
	var jump := Flow.new(sim)
	jump.advance(minutes)
	var slow := Flow.new(sim)
	var bad := 0
	for _i in minutes:
		slow.invalidate()
		slow.advance(1)
		for rid in slow.stock.keys():
			if int(slow.stock[rid]) < 0 or int(slow.stock[rid]) > int(slow.cap.get(rid, 0)):
				bad += 1
	eq(bad, 0, label + ": stok sinir disina cikti")
	eq(_state(slow), _state(jump), label + ": dakika dakika ile tek atlayis ayni degil")
	var parts := Flow.new(sim)
	var left := minutes
	var k := 0
	while left > 0:
		var n := mini(left, [1, 7, 60, 333, 1000][k % 5])
		if k % 3 == 0:
			parts.invalidate()
		parts.advance(n)
		left -= n
		k += 1
	eq(_state(parts), _state(jump), label + ": parcali adim ile tek atlayis ayni degil")
	return jump


func _test_starts() -> void:
	for start in db.scenario.starts.keys():
		_same(Sim.new(db, "", null, start), WEEK, "baslangic " + String(start))
	stage_done("esitlik")


## Bos bir us: verilen moduller kurulu, yerlesim kurallari atlanir.
func _base(mods: Dictionary, stock: Dictionary = {}, site: String = "") -> Sim:
	var world := Sim.new(db)
	_worlds.append(world)
	var sim := world if site == "" else Sim.new(db, site, world)
	sim.modules.clear()
	var x := 0
	for id in mods.keys():
		for _i in int(mods[id]):
			sim._spawn_built(id, 1000 + x, 0)
			x += 20
	sim.store.clear()
	sim._recalc_station()
	for rid in stock.keys():
		sim.store[rid] = mini(int(stock[rid]), sim.capacity_of(rid))
	return sim


func _test_random() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 16
	var ids: Array = []
	for id in db.module_order:
		var d := db.get_module(id)
		if d.tier == 1 and (d.has_process() or not d.storage.is_empty() or d.power_solar > 0
				or d.heat_reject > 0 or d.battery_capacity > 0 or d.thrust_altitude > 0):
			ids.append(id)
	var site := String(db.nea_targets()[0].id)
	for k in 24:
		var mods := { "solar": rng.randi_range(2, 14), "radiator": rng.randi_range(1, 6),
			"battery": rng.randi_range(0, 3), "tank_gas": 1, "tank_water": 1, "thruster": 1 }
		for _i in 10:
			var id: String = ids[rng.randi_range(0, ids.size() - 1)]
			mods[id] = int(mods.get(id, 0)) + 1
		var sim := _base(mods, {}, site if k % 3 == 2 else "")
		for rid in sim.store_capacity.keys():
			sim.store[rid] = sim.capacity_of(rid) * rng.randi_range(0, 4) / 4
		for m in sim.modules:
			m.opt = rng.randi_range(0, 1) == 1
		sim.crew = rng.randi_range(0, 6)
		sim.grade_water = 100
		sim.grade_carbon = 50
		sim.grade_metal = 80
		sim.grade_pgm = 2
		sim.grade_ree = 3
		if sim.site == "":
			sim.altitude = rng.randi_range(230000, 500000)
		_same(sim, 3000, "rastgele us %d %s" % [k, str(mods)])
	stage_done("rastgele")


## Su -> yakit + oksijen: giren kutle = depodaki + atilan + satilan.
func _test_mass() -> void:
	var sim := _base({ "control": 1, "solar": 20, "radiator": 4, "battery": 3, "electrolyzer": 2,
		"tank_water": 2, "tank_gas": 1, "tank_cryo": 1 }, { "water": 200000 })
	var f := Flow.new(sim)
	f.advance(WEEK)
	var total := 0
	for rid in ["water", "propellant", "o2"]:
		total += int(f.stock[rid]) + int(f.vented.get(rid, 0))
	eq(total, 200000 * Flow.SCALE, "kutle korunmuyor")
	gte(f.amount("propellant"), 100000, "yakit uretilmedi")
	stage_done("denge")


func _test_altitude() -> void:
	# Yakit var: hedefe cikar ve tam orada kalir.
	var sim := _base({ "control": 1, "solar": 4, "thruster": 1, "tank_cryo": 1 }, { "propellant": 200000 })
	sim.altitude = 400000
	var f := _same(sim, WEEK, "yukselis")
	eq(f.altitude, sim.target_altitude * Flow.SCALE, "hedef irtifada degil")
	gte(200000 - f.amount("propellant"), 1, "irtifa bedava tutuldu")
	# Yakit yok: duser ve kosu biter.
	sim = _base({ "control": 1, "solar": 4, "thruster": 1 })
	f = Flow.new(sim)
	f.advance(10 * 365 * Fixed.TICKS_PER_DAY)
	check(f.fallen, "yakitsiz istasyon dusmedi")
	var g := Flow.new(sim)
	while not g.fallen:
		g.invalidate()
		g.advance(60)
	eq(g.minute, f.minute, "dusus ani adima gore degisiyor")
	# Ustteyken iner.
	sim = _base({ "control": 1, "solar": 4, "thruster": 1, "tank_cryo": 1 }, { "propellant": 200000 })
	sim.altitude = 425000
	f = _same(sim, WEEK, "alcalis")
	eq(f.altitude, sim.target_altitude * Flow.SCALE, "hedefe inmedi")
	stage_done("irtifa")


func _made(f: Flow) -> int:
	var n := 0
	for p in f.procs:
		if p.module >= 0:
			n += p.level
	return n


func _test_power() -> void:
	var mods := { "control": 1, "solar": 12, "radiator": 3, "electrolyzer": 1, "tank_water": 1,
		"tank_cryo": 1, "battery": 2 }
	var f := Flow.new(_base(mods, { "water": 120000 }))
	f.solve()
	eq(_made(f), Flow.SCALE / 10, "bol guc ve bataryada tam hizda degil")
	mods["battery"] = 0
	f = Flow.new(_base(mods, { "water": 120000 }))
	f.solve()
	# Bataryasiz: golgede kararir ama guneste calisir (yorungenin 55/90'i).
	check(f.shade_dark, "bataryasiz gece taban yuku karsilandi")
	check(not f.brownout, "bataryasiz istasyon guneste de durdu")
	var sunny := Flow.SCALE / 10 * Fixed.ORBIT_SUNLIT_TICKS / Fixed.ORBIT_TICKS
	gte(_made(f), sunny - 2, "bataryasiz istasyon guneste tam calismiyor")
	lte(_made(f), sunny, "bataryasiz istasyon golgede de calisiyor")
	# Panel de yoksa taban yuk gunduz bile karsilanmaz: hepsi durur.
	mods["battery"] = 2
	mods["solar"] = 0
	f = Flow.new(_base(mods, { "water": 120000 }))
	f.solve()
	check(f.brownout, "panelsiz istasyonda taban yuk karsilandi")
	eq(_made(f), 0, "karartmada uretim surdu")
	mods["solar"] = 12
	mods["battery"] = 1
	mods["solar"] = 2
	f = Flow.new(_base(mods, { "water": 120000 }))
	f.solve()
	gte(_made(f), 1, "az guc uretimi tamamen durdurdu")
	lte(_made(f), Flow.SCALE / 10 - 1, "az gucte tam hizda")
	# Guc yetmeyince herkes ayni oranda kisilir: sonra kurulan kucuk tuketici
	# (yakit satisi) buyuklerin yuzunden durmaz.
	var sim := _base({ "control": 1, "solar": 4, "radiator": 4, "battery": 1, "electrolyzer": 2,
		"tank_water": 1, "tank_cryo": 1, "fuel_depot": 1 }, { "water": 120000 })
	sim.store["propellant"] = sim.capacity_of("propellant") / 2
	f = Flow.new(sim)
	f.solve()
	var pm: Array = []
	for p in f.procs:
		if p.module >= 0 and p.main == null:
			pm.append(p.level * 1000 / p.full)
	eq(pm.size(), 2, "elektroliz ve yakit satisi iki kalem degil")
	gte(int(pm[0]), 1, "az gucte elektroliz durdu")
	lte(int(pm[0]), 999, "deneme az guclu degil")
	lte(absi(int(pm[0]) - int(pm[1])), 1, "guc kisintisi esit oranda degil: %s" % str(pm))
	f.show()
	var paces: Array = []
	for m in sim.modules:
		if m.def_id == "electrolyzer":
			paces.append(m.pace)
			check(m.state == Sim.ModuleState.RUNNING, "az gucte elektroliz modulu durmus gorunuyor")
	eq(int(paces[0]), int(paces[1]), "ayni tip moduller farkli hizda gorunuyor")
	check(sim.power_limited, "guc kisintisi isaretlenmedi")
	stage_done("guc")


func _test_store() -> void:
	# Dolu yakit deposu: ana surec durur, yedek yalniz oksijen uretir.
	var sim := _base({ "control": 1, "solar": 12, "radiator": 3, "battery": 2, "electrolyzer": 1,
		"tank_water": 1, "tank_gas": 1 }, { "water": 120000, "propellant": 5000 })
	var f := Flow.new(sim)
	f.solve()
	eq(int(f.rate.get("propellant", 0)), 0, "dolu depoya yakit giriyor")
	gte(int(f.rate.get("o2", 0)), 1, "yedek surec calismadi")
	# Ekip: oksijen yoksa calismaz; elektroliz yetince calisir.
	sim = _base({ "control": 1, "solar": 12 }, { "water": 5000 })
	sim.crew = 2
	f = Flow.new(sim)
	f.solve()
	check(not f.crew_supplied, "oksijensiz ekip calisiyor")
	sim = _base({ "control": 1, "solar": 12, "radiator": 3, "battery": 2, "electrolyzer": 1,
		"tank_water": 1 }, { "water": 120000 })
	sim.crew = 2
	f = Flow.new(sim)
	f.solve()
	check(f.crew_supplied, "elektroliz varken ekip oksijensiz")
	stage_done("depo")


## Maliyet gecen sureyle degil olayla buyur.
func _test_event_count() -> void:
	for start in db.scenario.starts.keys():
		var f := Flow.new(Sim.new(db, "", null, start))
		f.advance(365 * Fixed.TICKS_PER_DAY)
		lte(f.events, 600, "%s: bir yilda cok fazla hesap" % start)
	# Metan unitesi ile elektroliz ayni kit suyu paylasir: iki durum arasinda
	# gidip gelmek yerine karisim hizi bulunmali.
	var mine := _base({ "outpost_control": 1, "solar": 20, "radiator": 5, "regolith_digger": 2,
		"refinery": 2, "methane_plant": 1, "electrolyzer": 1, "tank_water": 2, "tank_gas": 1,
		"tank_cryo": 2, "carbon_silo": 1, "regolith_silo": 1 }, {}, String(db.nea_targets()[0].id))
	mine.crew = 2
	mine.grade_water = 80
	mine.grade_carbon = 45
	var m := _same(mine, WEEK, "asteroit madeni")
	lte(m.events, 60, "asteroit madeninde hesap titriyor")
	gte(m.amount("propellant"), 100000, "asteroit madeni yakit uretmedi")
	stage_done("olay_sayisi")
