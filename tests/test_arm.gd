extends TestCase
## Robotik kol (docs/11 G12, G13, G14): kollu gemi adayda Capa'yi cakar ve
## ilk modulleri ambarindaki kitle kendisi kurar, sonra limanda kalip calisir;
## geri cagrilip baska adaya gider; kolsuz is gemisi kizakta kollu surume
## yukseltilir ve istasyon kurar; eski kayittaki Madencilik Cekirdegi Capa +
## Genel Ambar olur.

const LIMIT := 40000
const KIT := { "struct": 30, "mech": 20, "elec": 12 }


func expected_stages() -> Array[String]:
	return ["kurulum", "geri_cagirma", "yeniden_kurma", "yukseltme_kurallari", "kollu_yukseltme",
		"is_gemisi_kolu", "eski_kayit"]


func run() -> void:
	var db := ContentLoader.new().load_all()
	db.scenario.drag_factor_milli = 0
	var sim := _world(db)
	var sh := _ship(sim, "core_ship")
	var o := _found(sim, sh, db.nea_targets()[0])
	if o == null:
		return
	_test_recall(db, sim, sh, o)
	_test_refit_rules(db, sim, sh)
	_test_work_ship(db)
	_test_old_save(db)


func _world(db: ContentDb) -> Sim:
	var sim := Sim.new(db)
	sim.credits = 10000000
	sim.research["kes_spec_water"] = 1
	for rid in ["struct", "mech", "elec"]:
		sim.store[rid] = sim.capacity_of(rid)
	return sim


## Safak'ta bosta, tanki dolu, hazir surumlu gemi (kizak testi test_nea'da).
func _ship(sim: Sim, def_id: String, variant := "mk1") -> Sim.Ship:
	var sh := Sim.Ship.new()
	sh.id = sim._next_ship_id
	sim._next_ship_id += 1
	sh.design = sim.content.get_variant(def_id, variant).design.duplicate(true)
	sh.def_id = sim.ship_def(sh).id
	sh.state = Sim.ShipState.WAITING
	sh.phase = Sim.ShipPhase.READY
	sh.fuel = sim.ship_def(sh).fuel_capacity
	sim.ships.append(sh)
	return sh


func _run_until(sim: Sim, cond: Callable) -> void:
	var guard := 0
	while not cond.call() and guard < LIMIT:
		sim.step()
		guard += 1


func _all_built(o: Sim) -> bool:
	for m in o.modules:
		if not m.is_built():
			return false
	return true


## Kollu gemiyi adaya yollar, varisa ve ilk modullerin kurulmasina dek kosar.
func _found(sim: Sim, sh: Sim.Ship, t: ContentDb.NeaTarget) -> Sim:
	var before := sim.outposts.size()
	for rid in KIT.keys():
		sim.store[rid] = maxi(sim.amount_of(rid), int(KIT[rid]))
	check(sim.apply_action({ "type": "launch", "ship": sh.id, "target": t.id, "deliver": KIT }),
		"kollu gemi Safak'tan gonderilemedi")
	_run_until(sim, func() -> bool: return sim.outposts.size() > before)
	if sim.outposts.size() == before:
		check(false, "gemi istasyon kurmadi (durum %d, durak %d)" % [sh.state, sh.stall])
		return null
	var o: Sim = sim.outposts[sim.outposts.size() - 1]
	eq(o.site, t.id, "istasyon yanlis adaya kuruldu")
	eq(sh.at, o.station_id, "gemi kurdugu istasyonda kalmadi")
	_run_until(sim, func() -> bool: return _all_built(o) and sim.ship_in_port(sh))
	check(_all_built(o), "kol ilk modulleri kuramadi")
	check(sim.ship_in_port(sh), "gemi limana yanasmadi")
	check(sh.cargo.is_empty(), "kit gemide kaldi: %s" % str(sh.cargo))
	if before == 0:
		stage_done("kurulum")
	return o


func _test_recall(db: ContentDb, sim: Sim, sh: Sim.Ship, o: Sim) -> void:
	check(not sim.apply_action({ "type": "set_route", "ship": sh.id, "route": 0 }), "kollu gemiye rota verildi")
	# Donus yakiti istasyonda yok; tanker getirmis say.
	sh.fuel = sim.ship_def(sh).fuel_capacity
	check(sim.apply_action({ "type": "recall_ship", "ship": sh.id }), "gemi istasyondan geri cagrilamadi")
	check(not sim.apply_action({ "type": "recall_ship", "ship": sh.id }), "geri cagrilan gemi yine cagrildi")
	eq(sim.ship_dest(sh), 0, "geri cagrilan gemi Safak'a yonelmedi")
	_run_until(sim, func() -> bool: return sh.state == Sim.ShipState.TRANSIT)
	eq(sh.state, Sim.ShipState.TRANSIT, "geri cagrilan gemi kalkmadi (durak %d)" % sh.stall)
	eq(sh.from_station, o.station_id, "gemi yanlis istasyondan kalkti")
	eq(o.robot_count(), db.get_module("outpost_control").robots, "giden kol istasyonda calismaya devam etti")
	_run_until(sim, func() -> bool: return sh.at == 0 and sh.state != Sim.ShipState.TRANSIT)
	eq(sh.at, 0, "gemi Safak'a donmedi")
	check(not sh.recall and sh.target == "", "donen geminin gorevi temizlenmedi")
	sim.step()
	eq(sim.ship_dest(sh), -2, "donen gemi bosta degil")
	stage_done("geri_cagirma")
	# Ayni gemi baska bir adaya gider ve ikinci istasyonu kurar (tek yonlu degil).
	check(not sim.apply_action({ "type": "launch", "ship": sh.id, "target": o.site }),
		"istasyonu olan adaya yeniden kurmaya gidildi")
	sh.fuel = sim.ship_def(sh).fuel_capacity
	var o2 := _found(sim, sh, db.nea_targets()[1])
	if o2 == null:
		return
	eq(sim.outposts.size(), 2, "ikinci istasyon kurulmadi")
	eq(sim.ships.size(), 1, "gemi ikinci kurulumda kayboldu")
	stage_done("yeniden_kurma")




## Yukseltme kurallari (G14): asteroitte kizak yok, yoldaki ve gorevdeki
## gemi yukseltilmez, tek surumlu cekirdek gemisinin gidecegi surum yok.
func _test_refit_rules(db: ContentDb, sim: Sim, sh: Sim.Ship) -> void:
	check(sim.refit_blocker(sh, "mk1").contains("zaten"), "ayni surume yukseltme serbest")
	var ws := _ship(sim, "work_ship")
	ws.at = sh.at
	check(sim.refit_blocker(ws, "mk2").contains("kızak"), "kizaksiz asteroitte yukseltildi: " + sim.refit_blocker(ws, "mk2"))
	ws.state = Sim.ShipState.TRANSIT
	check(sim.refit_blocker(ws, "mk2").contains("yolda"), "yoldaki gemi yukseltildi")
	ws.state = Sim.ShipState.WAITING
	ws.target = db.nea_targets()[2].id
	check(sim.refit_blocker(ws, "mk2").contains("görevde"), "gorevdeki gemi yukseltildi")
	sim.ships.erase(ws)
	stage_done("yukseltme_kurallari")


## Kollu is gemisi (G13): kabin once gelir, kol istasyon kurmayi ekler. Mk1
## kolsuzdur; kizakta Mk2'ye yukseltilince kol gelir (G14). Kurdugu istasyon
## rotasi olur; murettebati ve kolu orada calisir.
func _test_work_ship(db: ContentDb) -> void:
	var sim := _world(db)
	sim.apply_action({ "type": "buy_license", "license": "shipbuilding" })
	sim.apply_action({ "type": "place", "x": 1, "y": 0, "module": "truss" })
	sim.apply_action({ "type": "place", "x": 2, "y": 0, "module": "slipway" })
	sim.apply_action({ "type": "commit" })
	sim.module_at(1, 0).state = Sim.ModuleState.IDLE
	var slip := sim.module_at(2, 0)
	slip.state = Sim.ModuleState.IDLE
	var sh := _ship(sim, "work_ship")
	eq(sim.ship_def(sh).founds, "", "Mk1 is gemisi kollu")
	check(sim.apply_action({ "type": "refit_ship", "ship": sh.id, "slipway": slip.id, "variant": "mk2" }),
		"is gemisi kollu surume yukseltilemedi: " + sim.refit_blocker(sh, "mk2"))
	for rid in ["struct", "mech", "elec"]:
		sim.store[rid] = sim.capacity_of(rid)
	var arm := db.get_ship_part("robotic_arm")
	var struct_before := sim.amount_of("struct")
	sim.step()
	eq(struct_before - sim.amount_of("struct"), int(arm.cost["struct"]) - int(db.get_ship_part("spine").cost["struct"]),
		"yukseltme faturasi kol ile omurganin farki degil")
	_run_until(sim, func() -> bool: return sh.slipway == 0)
	eq(sim.ship_variant(sh), "mk2", "yukseltme bitmedi")
	eq(sim.ship_def(sh).founds, "anchor", "yukseltilen gemi kol almadi")
	stage_done("kollu_yukseltme")
	sh.fuel = sim.ship_def(sh).fuel_capacity
	eq(sh.def_id, "work_ship", "kollu is gemisi baska tur")
	var o := _found(sim, sh, db.nea_targets()[0])
	if o == null:
		return
	eq(sh.route, o.station_id, "kollu is gemisinin rotasi kurdugu istasyon degil")
	eq(o.crew_working(), sim.ship_def(sh).crew, "murettebat kurdugu istasyonda calismiyor")
	gte(o.robot_count(), sim.ship_def(sh).robots, "is gemisinin kolu calismiyor")
	# Rota verilince Safak'a doner (geri cagirma degil).
	check(not sim.apply_action({ "type": "recall_ship", "ship": sh.id }), "murettebatli gemi geri cagrildi")
	check(sim.apply_action({ "type": "set_route", "ship": sh.id, "route": 0 }), "is gemisine rota verilemedi")
	eq(sim.ship_dest(sh), 0, "rotasi kaldirilan is gemisi Safak'a yonelmedi")
	stage_done("is_gemisi_kolu")


## Eski kayit: Madencilik Cekirdegi Capa olur, yanina kurulu Genel Ambar gelir.
func _test_old_save(db: ContentDb) -> void:
	var sim := Sim.new(db)
	var t: ContentDb.NeaTarget = db.nea_targets()[0]
	var o := Sim.new(db, t.id, sim)
	o.station_id = 1
	sim._next_station_id = 2
	sim.outposts.append(o)
	var d: Dictionary = JSON.parse_string(JSON.stringify(sim.to_dict()))
	var od: Dictionary = d["outposts"][0]
	for m in od["modules"]:
		if String(m["def_id"]) == "anchor":
			m["def_id"] = "mining_core"
	var ic: Dictionary = od["_instance_count"]
	ic["mining_core"] = ic["anchor"]
	ic.erase("anchor")
	(od["store"] as Dictionary)["water"] = 20000
	var loaded := Sim.from_dict(db, d)
	check(loaded != null, "cekirdekli eski kayit yuklenemedi")
	if loaded == null:
		return
	var lo: Sim = loaded.outposts[0]
	eq(lo.modules[0].def_id, "anchor", "Madencilik Cekirdegi Capa olmadi")
	eq(lo.instance_count("anchor"), 1, "Capa sayilmadi")
	eq(lo.instance_count("mining_core"), 0, "eski modul sayimi kaldi")
	check(lo.has_module_type("general_store"), "eski istasyona Genel Ambar konmadi")
	loaded.step()
	eq(lo.amount_of("water"), 20000, "eski istasyonun suyu kirpildi")
	stage_done("eski_kayit")
