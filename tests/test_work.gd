extends TestCase
## Isgucu ve bakim (docs/12): kurulum is ister; robot basit iste hizli,
## karmasik iste yavas; is gemisinin murettebati yanastigi ussu hizlandirir;
## bakimsiz modul once yari verime duser, sonra arizalanir; robot istasyonu,
## kalici ekip (yasam destegi, maas) ve asteroitte siginak kurali.

const LIMIT := 20000


func expected_stages() -> Array[String]:
	return ["robot_hizi", "is_gemisi", "bakim", "robot_uretimi", "kalici_ekip", "maas",
		"rota_safak_uzerinden", "siginak", "insaat_sirasi", "kayit"]


func run() -> void:
	var db := ContentLoader.new().load_all()
	_test_robot_speed(db)
	_test_work_ship(db)
	_test_maintenance(db)
	_test_robot_building(db)
	_test_crew(db)
	_test_payroll(db)
	_test_route_via_home(db)
	_test_shelter(db)
	_test_build_order(db)
	_test_save(db)


func _fill_blocks(sim: Sim) -> void:
	for rid in ["struct", "mech", "elec"]:
		sim.store[rid] = sim.capacity_of(rid)


func _ticks_until(sim: Sim, cond: Callable) -> int:
	var n := 0
	while not cond.call() and n < LIMIT:
		sim.step()
		n += 1
	return n


func _test_robot_speed(db: ContentDb) -> void:
	var sim := Sim.new(db)
	_fill_blocks(sim)
	var s := db.scenario
	eq(sim.robot_count(), db.get_module("control").robots, "baslangic robotlari kontrol modulunden gelmiyor")
	# Basit is: omurga, iki robot tam hizla.
	check(sim.apply_action({ "type": "place", "x": 1, "y": 0, "module": "truss" }), "omurga konamadi")
	sim.apply_action({ "type": "commit" })
	var truss := sim.module_at(1, 0)
	var want := Fixed.div_ceil(db.get_module("truss").build_work, sim.robot_count() * s.robot_rate)
	var took := _ticks_until(sim, func() -> bool: return truss.is_built())
	eq(took, want, "basit is robot hiziyla bitmedi")
	# Ilk seviyede yalnizca kizak karmasik: gerisi insansiz da hizli kurulur
	# (2026-12-10). Asteroit zinciri, basincli moduller ve laboratuvarlar sonra gelir.
	for id in ["control", "docking", "solar", "battery", "radiator", "warehouse", "tank_water", "tank_gas",
			"tank_cryo", "electrolyzer", "propellant_plant", "o2_vent", "o2_transfer", "thruster", "fuel_depot",
			"tug", "assembler", "robot_station", "habitat"]:
		check(not db.get_module(id).complex, "%s karmasik" % id)
		lte(Fixed.div_ceil(db.get_module(id).build_work, sim.robot_count() * s.robot_rate), 240,
			"%s robotla 4 saatte kurulmuyor" % id)
	for id in ["slipway", "rd_core", "lab_materials", "lab_process", "lab_fluids", "lab_bio"]:
		check(db.get_module(id).complex, "%s karmasik degil" % id)
	# Karmasik is: kizak robotla cok yavas.
	sim.credits = 100000000
	check(sim.apply_action({ "type": "buy_license", "license": "shipbuilding" }), "lisans alinamadi")
	check(sim.apply_action({ "type": "place", "x": 2, "y": 0, "module": "slipway" }), "kizak konamadi")
	sim.apply_action({ "type": "commit" })
	var el := sim.module_at(2, 0)
	var slow := Fixed.div_ceil(db.get_module("slipway").build_work, sim.robot_count() * s.robot_complex_rate)
	gte(slow, want * 10, "karmasik is robotla yeterince yavas degil")
	took = _ticks_until(sim, func() -> bool: return el.is_built())
	eq(took, slow, "karmasik is robotun karmasik hiziyla bitmedi")
	stage_done("robot_hizi")


func _test_work_ship(db: ContentDb) -> void:
	var sim := Sim.new(db)
	var sd := db.get_ship("work_ship")
	# Kontrat kalkti: oyuncu eylemi yok, gemi kizakta insa edilir.
	check(not sim.apply_action({ "type": "contract_ship", "ship": "work_ship" }), "kontrat eylemi hala var")
	var sh := sim.spawn_ship_from_earth("work_ship")
	eq(sh.state, Sim.ShipState.TRANSIT, "Dunya'dan gelen gemi yolda degil")
	eq(sim.crew_working(), 0, "yoldaki murettebat calisiyor")
	_ticks_until(sim, func() -> bool: return sim.ship_works_at(sh, 0))
	eq(sim.crew_working(), sd.crew, "varan murettebat calismiyor")
	eq(sh.berth, 0, "calisan is gemisi iskeleyi tutuyor")
	eq(sh.stall, Sim.ShipStall.NONE, "hedefindeki is gemisi takili gorunuyor")
	# Karmasik kurulum murettebatla kat kat hizli.
	_fill_blocks(sim)
	check(sim.apply_action({ "type": "place", "x": 1, "y": 0, "module": "truss" }), "omurga konamadi")
	sim.credits = 100000000
	check(sim.apply_action({ "type": "buy_license", "license": "shipbuilding" }), "lisans alinamadi")
	check(sim.apply_action({ "type": "place", "x": 2, "y": 0, "module": "slipway" }), "kizak konamadi")
	sim.apply_action({ "type": "commit" })
	var el := sim.module_at(2, 0)
	var took := _ticks_until(sim, func() -> bool: return el.is_built())
	var robots_only := Fixed.div_ceil(db.get_module("slipway").build_work,
		sim.robot_count() * db.scenario.robot_complex_rate)
	lte(took * 5, robots_only, "murettebat karmasik kurulumu hizlandirmadi")
	# Gorevden alma: Safak'ta ve bosken.
	check(sim.apply_action({ "type": "dismiss_ship", "ship": sh.id }), "is gemisi gorevden alinamadi")
	eq(sim.ships.size(), 0, "gorevden alinan gemi duruyor")
	stage_done("is_gemisi")


func _test_maintenance(db: ContentDb) -> void:
	var sim := Sim.new(db)
	_fill_blocks(sim)
	sim.apply_action({ "type": "place", "x": 1, "y": 0, "module": "truss" })
	sim.apply_action({ "type": "place", "x": 1, "y": -1, "module": "solar" })
	sim.apply_action({ "type": "commit" })
	var panel := sim.module_at(1, -1)
	_ticks_until(sim, func() -> bool: return panel.is_built())
	var d := db.get_module("solar")
	eq(sim.condition(panel), Sim.Condition.OK, "yeni panel bakim istiyor")
	# Asinma yalnizca kurulu ve acik modulde ilerler.
	var w := panel.wear
	sim.step()
	eq(panel.wear, w + 1, "asinma ilerlemiyor")
	var truss := sim.module_at(1, 0)
	eq(truss.wear, 0, "bakimsiz omurga asindi")
	# Araligin sinirlari.
	panel.wear = d.maint_interval - 1
	eq(sim.condition(panel), Sim.Condition.OK, "aralik dolmadan bakim istendi")
	panel.wear = d.maint_interval
	eq(sim.condition(panel), Sim.Condition.DUE, "aralik dolunca bakim istenmedi")
	panel.wear = d.maint_interval * 2
	eq(sim.condition(panel), Sim.Condition.DEGRADED, "iki aralikta verim dusmedi")
	eq(sim._effective(panel, d.power_solar), d.power_solar / 2, "verimi dusuk panel yari uretmiyor")
	panel.wear = d.maint_interval * 3
	eq(sim.condition(panel), Sim.Condition.BROKEN, "uc aralikta ariza olmadi")
	eq(sim._effective(panel, d.power_solar), 0, "arizali panel uretiyor")
	eq(sim.maint_need(panel), d.maint_work * db.scenario.repair_factor, "onarim bakimdan pahali degil")
	# Robotlar onarir; is bitince asinma sifirlanir.
	var need := sim.maint_need(panel)
	var took := _ticks_until(sim, func() -> bool: return sim.condition(panel) == Sim.Condition.OK)
	eq(took, Fixed.div_ceil(need, sim.robot_count() * db.scenario.robot_rate), "onarim robot hiziyla bitmedi")
	lte(panel.wear, 1, "onarimdan sonra asinma sifirlanmadi")
	# Arizali surec durur.
	var sim2 := Sim.new(db)
	_fill_blocks(sim2)
	sim2.apply_action({ "type": "place", "x": 1, "y": 0, "module": "truss" })
	sim2.apply_action({ "type": "place", "x": 2, "y": 0, "module": "o2_vent" })
	sim2.apply_action({ "type": "commit" })
	var vent := sim2.module_at(2, 0)
	_ticks_until(sim2, func() -> bool: return vent.is_built())
	sim2.store["o2"] = 5000
	vent.wear = db.get_module("o2_vent").maint_interval * 3
	sim2.robots_built = 0
	sim2.step()
	eq(vent.state, Sim.ModuleState.STALLED, "arizali tahliye calisiyor")
	eq(vent.stall_reason, Sim.StallReason.BROKEN, "durma nedeni ariza degil")
	stage_done("bakim")


func _test_robot_building(db: ContentDb) -> void:
	var sim := Sim.new(db)
	_fill_blocks(sim)
	check(not sim.apply_action({ "type": "build_robot" }), "yuvasiz robot uretildi")
	sim.apply_action({ "type": "place", "x": 1, "y": 0, "module": "truss" })
	sim.apply_action({ "type": "place", "x": 1, "y": 1, "module": "robot_station" })
	sim.apply_action({ "type": "commit" })
	var rs := sim.module_at(1, 1)
	_ticks_until(sim, func() -> bool: return rs.is_built())
	var before := sim.robot_count()
	_test_robot_queue(db, Sim.from_dict(db, sim.to_dict()), before)
	var mech := sim.amount_of("mech")
	check(sim.apply_action({ "type": "build_robot" }), "robot uretilemedi")
	eq(sim.robot_count(), before + 1, "uretilen robot calismiyor")
	eq(sim.amount_of("mech"), mech - int(db.scenario.robot_cost["mech"]), "robot faturasi dusulmedi")
	for _i in db.get_module("robot_station").robot_slots - 1:
		sim.apply_action({ "type": "build_robot" })
	check(not sim.apply_action({ "type": "build_robot" }), "dolu yuvaya robot uretildi")
	eq(sim.robot_count(), before + db.get_module("robot_station").robot_slots, "yuva sayisi kadar robot yok")
	stage_done("robot_uretimi")


## Robot siparisi: yapi taslari yokken robot siraya girer, faturasi eksik
## listesine (shortfall) eklenir; malzeme gelince ayni malzemeyi isteyen
## modulden ONCE uretilir.
func _test_robot_queue(db: ContentDb, q: Sim, before: int) -> void:
	var cost: Dictionary = db.scenario.robot_cost
	for rid in db.block_order:
		q.store[rid] = 0
	check(not q.apply_action({ "type": "build_robot" }), "malzemesiz robot uretildi")
	check(not q.apply_action({ "type": "queue_robot", "count": -1 }), "bos siradan robot geri alindi")
	check(q.apply_action({ "type": "queue_robot", "count": 1 }), "robot siraya girmedi")
	eq(int(q.shortfall().get("mech", 0)), int(cost["mech"]), "robot faturasi eksik listesine girmedi")
	eq(int(q.build_needs()["robot"]["missing"].get("elec", 0)), int(cost["elec"]), "robot ihtiyaci yanlis")
	# Ayni yapi taslarini isteyen modul: depoda yalniz robota yetecek kadar var.
	q.apply_action({ "type": "place", "x": 2, "y": 0, "module": "o2_transfer" })
	q.apply_action({ "type": "commit" })
	var mod := q.module_at(2, 0)
	for rid in cost.keys():
		q.store[rid] = int(cost[rid])
	q.store["struct"] = 10
	q.step()
	eq(q.robots_queued, 0, "malzeme gelince robot uretilmedi")
	eq(q.robot_count(), before + 1, "siparisli robot calismiyor")
	eq(mod.state, Sim.ModuleState.AWAITING, "modul robotun yapi taslarini aldi")
	var slots := db.get_module("robot_station").robot_slots
	for _i in slots - 1:
		check(q.apply_action({ "type": "queue_robot", "count": 1 }), "bos yuvaya robot siparisi girmedi")
	check(not q.apply_action({ "type": "queue_robot", "count": 1 }), "yuvadan fazla robot siparisi girdi")
	eq(Sim.from_dict(db, q.to_dict()).robots_queued, slots - 1, "kayit robot siparisini unuttu")
	check(q.apply_action({ "type": "queue_robot", "count": -1 }), "robot siparisi geri alinmadi")


func _test_crew(db: ContentDb) -> void:
	var sim := Sim.new(db)
	_fill_blocks(sim)
	check(not sim.apply_action({ "type": "hire_crew", "count": 1 }), "yasam birimsiz ekip geldi")
	sim.apply_action({ "type": "place", "x": 0, "y": 1, "module": "habitat" })
	sim.apply_action({ "type": "commit" })
	var hab := sim.module_at(0, 1)
	check(hab != null, "yasam birimi konamadi")
	if hab == null:
		return
	_ticks_until(sim, func() -> bool: return hab.is_built())
	var cap := db.get_module("habitat").crew_capacity
	eq(sim.crew_capacity(), cap, "yasam birimi yer vermiyor")
	check(not sim.apply_action({ "type": "hire_crew", "count": cap + 1 }), "kapasiteden fazla ekip geldi")
	var credits := sim.credits
	check(sim.apply_action({ "type": "hire_crew", "count": 2 }), "ekip getirilemedi")
	eq(sim.credits, credits - 2 * db.scenario.crew_hire_credits, "ekip bedeli dusulmedi")
	eq(sim.crew, 0, "ekip yolculuksuz geldi")
	_ticks_until(sim, func() -> bool: return sim.crew == 2)
	eq(sim.crew, 2, "ekip gelmedi")
	# Yasam destegi saat basi; yoksa ekip calismaz.
	sim.store["o2"] = 5000
	sim.store["water"] = 5000
	while sim.tick % Fixed.TICKS_PER_HOUR != Fixed.TICKS_PER_HOUR - 1:
		sim.step()
	sim.step()
	eq(sim.amount_of("o2"), 5000 - 2 * db.scenario.crew_o2_per_hour, "ekip O2 tuketmedi")
	eq(sim.crew_working(), 2, "beslenen ekip calismiyor")
	sim.store["o2"] = 0
	for _i in Fixed.TICKS_PER_HOUR:
		sim.step()
	eq(sim.crew_working(), 0, "O2'siz ekip calisiyor")
	check(sim.apply_action({ "type": "dismiss_crew", "count": 2 }), "ekip gonderilemedi")
	eq(sim.crew, 0, "gonderilen ekip kaldi")
	stage_done("kalici_ekip")


func _test_payroll(db: ContentDb) -> void:
	var sim := Sim.new(db)
	sim.spawn_ship_from_earth("work_ship")
	while sim.tick % Fixed.TICKS_PER_DAY != Fixed.TICKS_PER_DAY - 1:
		sim.step()
	var credits := sim.credits
	sim.step()
	eq(sim.credits, credits - db.get_ship("work_ship").crew * db.scenario.crew_daily_credits,
		"murettebatin gunluk maasi dusulmedi")
	stage_done("maas")


func _test_route_via_home(db: ContentDb) -> void:
	var sim := Sim.new(db)
	var targets := db.nea_targets()
	for i in 2:
		var o := Sim.new(db, targets[i].id, sim)
		o.station_id = i + 1
		sim.outposts.append(o)
	sim._next_station_id = 3
	var sh := Sim.Ship.new()
	sh.id = 1
	sim._next_ship_id = 2
	sh.def_id = "work_ship"
	sh.state = Sim.ShipState.WAITING
	sh.phase = Sim.ShipPhase.READY
	sim.ships.append(sh)
	check(sim.apply_action({ "type": "set_route", "ship": 1, "route": 2 }), "is gemisine rota verilemedi")
	eq(sim.ship_dest(sh), 2, "Safak'tan hedefe gitmiyor")
	sh.at = 1
	eq(sim.ship_dest(sh), 0, "asteroitten asteroite dogrudan gidiyor")
	sh.at = 2
	eq(sim.ship_dest(sh), -2, "hedefindeki is gemisi kalmiyor")
	check(sim.apply_action({ "type": "set_route", "ship": 1, "route": 0 }), "is gemisi Safak'a cagrilamadi")
	eq(sim.ship_dest(sh), 0, "Safak'a donmuyor")
	stage_done("rota_safak_uzerinden")


func _test_shelter(db: ContentDb) -> void:
	var sim := Sim.new(db)
	var o := Sim.new(db, db.nea_targets()[0].id, sim)
	o.station_id = 1
	sim.outposts.append(o)
	sim._next_station_id = 2
	check(o.apply_action({ "type": "place", "station": 1, "x": 1, "y": 0, "module": "truss" }), "omurga konamadi")
	eq(o.place_error(2, 0, "habitat"), Sim.PlaceError.REQUIRES, "siginaksiz asteroite yasam birimi kondu")
	eq(o.place_error(2, 0, "shelter"), Sim.PlaceError.OK, "asteroitte ilk basincli modul (siginak) konamadi")
	check(o.apply_action({ "type": "place", "station": 1, "x": 2, "y": 0, "module": "shelter" }), "siginak konamadi")
	eq(o.place_error(3, 0, "habitat"), Sim.PlaceError.OK, "siginakli asteroite yasam birimi konamadi")
	eq(o.place_error(1, 1, "habitat"), Sim.PlaceError.PRESSURE_DETACHED, "yasam birimi basincli govdeden kopuk kondu")
	eq(sim.place_error(0, 1, "shelter"), Sim.PlaceError.SITE, "siginak Safak'a konabildi")
	check(o.apply_action({ "type": "place", "station": 1, "x": 3, "y": 0, "module": "habitat" }), "yasam birimi konamadi")
	eq(o.remove_error(o.module_at(2, 0).id), Sim.RemoveError.SPLITS_STATION, "aradaki siginak sokulebildi")
	eq(o.remove_error(o.module_at(3, 0).id), Sim.RemoveError.OK, "uctaki yasam birimi sokulemedi")
	stage_done("siginak")


## Insaat sirasi: oyuncu sirayi degistirir; malzeme ve isgucu once ondekine
## gider. Ondeki modulun bekledigi yapi taslari arkadakilere verilmez.
func _test_build_order(db: ContentDb) -> void:
	var sim := Sim.new(db)
	for rid in ["struct", "mech", "elec"]:
		sim.store[rid] = 0
	for p in [[1, 0, "truss"], [2, 0, "truss"], [3, 0, "warehouse"]]:
		check(sim.apply_action({ "type": "place", "x": p[0], "y": p[1], "module": p[2] }), "%s konamadi" % p[2])
	sim.apply_action({ "type": "commit" })
	var a := sim.module_at(1, 0)
	var b := sim.module_at(2, 0)
	var w := sim.module_at(3, 0)
	eq(sim.build_queue(), [a, b, w], "varsayilan sira eklenme sirasi degil")
	check(sim.apply_action({ "type": "build_priority", "module": w.id, "to": 0 }), "sira degistirilemedi")
	eq(sim.build_queue(), [w, a, b], "en one alinan modul onde degil")
	check(not sim.apply_action({ "type": "build_priority", "module": 999, "to": 0 }), "olmayan modul siraya girdi")
	check(not sim.apply_action({ "type": "build_priority", "module": a.id, "to": -1 }), "eksi sira kabul edildi")
	# Depoda yalnizca bir kafeslik yapi elemani: onde bekleyen depo mekanizma
	# bekliyor, yapi elemani ona ayrilir; arkadaki kafes baslamaz.
	sim.store["struct"] = 8
	var needs := sim.build_needs()
	eq(needs[w.id]["missing"], { "mech": 1 }, "ondeki modulun eksigi")
	eq(needs[a.id]["missing"], { "struct": 8 }, "arkadaki modulun eksigi (malzeme ondekine ayrilmali)")
	sim.step()
	eq(a.state, Sim.ModuleState.AWAITING, "arkadaki kafes ondekinin malzemesini aldi")
	sim.store["mech"] = 1
	sim.step()
	eq(w.state, Sim.ModuleState.BUILDING, "malzemesi gelen ondeki modul baslamadi")
	# Siparis yoldaysa eksik degil, "yolda".
	sim.credits = 1000000
	check(sim.apply_action({ "type": "order", "supplier": db.supplier_order[0], "items": { "struct": 16 } }),
		"yapi elemani siparisi verilemedi")
	needs = sim.build_needs()
	eq(needs[a.id]["missing"], {}, "siparisi verilen yapi taslari eksik sayildi")
	eq(needs[a.id]["coming"], { "struct": 8 }, "yoldaki yapi taslari gorunmuyor")
	# Isgucu sirayla: hepsi kurulurken en one alinan ilerler.
	for rid in ["struct", "mech", "elec"]:
		sim.store[rid] = sim.capacity_of(rid)
	sim.step()
	eq(b.state, Sim.ModuleState.BUILDING, "malzemeli kafes baslamadi")
	sim.apply_action({ "type": "build_priority", "module": b.id, "to": 0 })
	var before_a := a.build_progress
	var before_b := b.build_progress
	sim.step()
	gte(b.build_progress, before_b + 1, "en one alinan modul is almadi")
	eq(a.build_progress, before_a, "sirada arkadaki modul is aldi")
	stage_done("insaat_sirasi")


func _test_save(db: ContentDb) -> void:
	var sim := Sim.new(db)
	_fill_blocks(sim)
	sim.spawn_ship_from_earth("work_ship")
	sim.apply_action({ "type": "place", "x": 0, "y": 1, "module": "habitat" })
	sim.apply_action({ "type": "commit" })
	sim.run_ticks(400)
	sim.apply_action({ "type": "hire_crew", "count": 1 })
	sim.apply_action({ "type": "work_priority", "build_first": true })
	sim.modules[0].wear = 12345
	var data: Variant = JSON.parse_string(JSON.stringify(sim.to_dict()))
	var loaded := Sim.from_dict(db, data)
	check(loaded != null, "isgucu kaydi yuklenemedi")
	if loaded == null:
		return
	eq(loaded.fingerprint(), sim.fingerprint(), "yuklenen isgucu durumu farkli")
	for _i in 200:
		sim.step()
		loaded.step()
	eq(loaded.fingerprint(), sim.fingerprint(), "yuklenen dunya 200 tick sonra ayristi")
	stage_done("kayit")
