extends TestCase
## Robotik kol ve gemi tasarimcisinin 1c adimi (docs/11 G10, G12, G13):
## kollu gemi adayda Capa'yi cakar ve ilk modulleri ambarindaki kitle kendisi
## kurar, sonra limanda kalip calisir; geri cagrilip baska adaya gider; alet
## yuvasinda alet degisir (limanda istasyon deposundan, degilse ambardan);
## kollu is gemisi de istasyon kurar; eski kayittaki Madencilik Cekirdegi
## Capa + Genel Ambar olur.

const LIMIT := 40000
const KIT := { "struct": 30, "mech": 20, "elec": 12 }


func expected_stages() -> Array[String]:
	return ["kurulum", "geri_cagirma", "yeniden_kurma", "alet_limanda", "alet_ambarda", "alet_kurallari",
		"alet_kayit", "is_gemisi_kolu", "eski_kayit"]


func run() -> void:
	var db := ContentLoader.new().load_all()
	db.scenario.drag_factor_milli = 0
	var sim := _world(db)
	var sh := _ship(sim, "core_ship")
	var o := _found(sim, sh, db.nea_targets()[0])
	if o == null:
		return
	_test_recall(db, sim, sh, o)
	_test_swap_port(db, sim, sh, o)
	_test_swap_hold(db)
	_test_swap_rules(db)
	_test_swap_save(db)
	_test_work_ship(db)
	_test_old_save(db)


func _world(db: ContentDb) -> Sim:
	var sim := Sim.new(db)
	sim.credits = 10000000
	sim.research["kes_spec_water"] = 1
	for rid in ["struct", "mech", "elec"]:
		sim.store[rid] = sim.capacity_of(rid)
	return sim


## Safak'ta bosta, tanki dolu, hazir tasarimli gemi (kizak testi test_nea'da).
func _ship(sim: Sim, def_id: String) -> Sim.Ship:
	var sh := Sim.Ship.new()
	sh.id = sim._next_ship_id
	sim._next_ship_id += 1
	sh.design = sim.content.get_ship(def_id).design.duplicate(true)
	sh.def_id = sim.ship_def(sh).id
	sh.instruments = sim.ship_def(sh).instruments.duplicate()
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


## Limanda alet degisimi istasyonun deposundan: eksik malzeme faturaya girer.
func _test_swap_port(db: ContentDb, sim: Sim, sh: Sim.Ship, o: Sim) -> void:
	o = sim.get_station(sh.at)
	check(sim.ship_in_port(sh), "deneme gemisi limanda degil")
	var arm := db.get_instrument("robotic_arm")
	var spec := db.get_instrument("radar")
	var slot := _slot_of(db, sh)
	for rid in ["struct", "mech", "elec"]:
		o.store[rid] = 0
	# Kol -> radar: kolun bedeli doner, spektrometreninki odenir. Kolun
	# elektronigi spektrometreye yetmiyorsa eksik faturaya girer.
	var need: int = int(spec.cost.get("elec", 0)) - int(arm.cost.get("elec", 0))
	check(need > 0, "deneme: radarin elektronigi koldan fazla olmali")
	check(sim.apply_action({ "type": "swap_tool", "ship": sh.id, "x": slot.x, "y": slot.y, "tool": "radar" }),
		"limanda alet degisimi baslamadi")
	sim.step()
	eq(int(o.pending_bill().get("elec", 0)), need, "eksik elektronik faturaya girmedi")
	eq(int(o.shortfall().get("elec", 0)), need, "eksik elektronik siparis listesinde yok")
	eq(int(sh.swap["end"]), 0, "malzemesiz degisim basladi")
	o.store["elec"] = need
	sim.step()
	var end := int(sh.swap.get("end", 0))
	check(end > 0, "malzeme gelince degisim baslamadi")
	eq(end - sim.tick, db.tool_swap_ticks, "degisim suresi sabit degil")
	eq(o.amount_of("struct"), int(arm.cost.get("struct", 0)) - int(spec.cost.get("struct", 0)),
		"sokulen kolun yapi elemani depoya donmedi")
	eq(o.robot_count(), db.get_module("outpost_control").robots, "sokulen kol calismaya devam etti")
	_run_until(sim, func() -> bool: return sh.swap.is_empty())
	eq(sh.def_id, "research_ship", "kolu sokulen gemi arastirma gemisi olmadi")
	eq(sh.instruments, ["radar"], "yeni alet takilmadi")
	eq(sim.ship_def(sh).founds, "", "kolu sokulen gemi hala kurucu")
	# Arastirma gemisi asteroitte kalmaz: geri cagrilir.
	check(sim.apply_action({ "type": "recall_ship", "ship": sh.id }), "asteroitteki arastirma gemisi geri cagrilamadi")
	stage_done("alet_limanda")


func _slot_of(db: ContentDb, sh: Sim.Ship) -> Vector2i:
	for e in sh.design:
		if db.get_ship_part(String(e["p"])).slot:
			return Vector2i(int(e["x"]), int(e["y"]))
	return Vector2i(-1, -1)


## Limanda degilken degisim geminin ambarindan odenir.
func _test_swap_hold(db: ContentDb) -> void:
	var sim := _world(db)
	var sh := _ship(sim, "research_ship")
	var slot := _slot_of(db, sh)
	var radar := db.get_instrument("radar")
	var old := db.get_instrument(String(sh.design[sim._slot_index(sh, slot.x, slot.y)].get("i", "")))
	check(not sim.ship_in_port(sh), "deneme gemisi limanda")
	check(sim.apply_action({ "type": "swap_tool", "ship": sh.id, "x": slot.x, "y": slot.y, "tool": "radar" }),
		"ambardan alet degisimi baslamadi")
	eq(sim.pending_bill(), {}, "limanda olmayan geminin degisimi istasyon faturasina girdi")
	var store_before := sim.store.duplicate()
	sim.step()
	eq(int(sh.swap["end"]), 0, "ambari bos gemide degisim basladi")
	for rid in radar.cost.keys():
		sh.cargo[rid] = int(radar.cost[rid])
	sim.step()
	check(int(sh.swap["end"]) > 0, "ambar dolunca degisim baslamadi")
	eq(sim.store, store_before, "ambardan odenen degisim istasyon deposuna dokundu")
	for rid in old.cost.keys():
		gte(int(sh.cargo.get(rid, 0)), int(old.cost[rid]), "sokulen aletin %s bedeli ambara donmedi" % rid)
	_run_until(sim, func() -> bool: return sh.swap.is_empty())
	check(sim.ship_def(sh).instruments.has("radar"), "radar takilmadi")
	stage_done("alet_ambarda")


func _test_swap_rules(db: ContentDb) -> void:
	var sim := _world(db)
	var sh := _ship(sim, "research_ship")
	var slot := _slot_of(db, sh)
	var cur := String(sh.design[sim._slot_index(sh, slot.x, slot.y)].get("i", ""))
	check(not sim.apply_action({ "type": "swap_tool", "ship": sh.id, "x": 0, "y": 0, "tool": "radar" }),
		"yuva olmayan hucrede alet degisti")
	check(not sim.apply_action({ "type": "swap_tool", "ship": sh.id, "x": slot.x, "y": slot.y, "tool": cur }),
		"ayni alete degisim basladi")
	check(not sim.apply_action({ "type": "swap_tool", "ship": sh.id, "x": slot.x, "y": slot.y, "tool": "yok" }),
		"tanimsiz alet takildi")
	# Kilitli alet: spektroskopisiz robotik kol.
	sim.research.erase("kes_spec_water")
	check(not sim.apply_action({ "type": "swap_tool", "ship": sh.id, "x": slot.x, "y": slot.y, "tool": "robotic_arm" }),
		"kilitli kol takildi")
	sim.research["kes_spec_water"] = 1
	# Gorevdeki gemi degismez.
	sh.target = db.nea_targets()[0].id
	check(sim.swap_blocker(sh) != "", "gorevdeki gemide degisim serbest")
	sh.target = ""
	# Bekleyen degisim iptal edilir; suren degisim kalkisi tutar.
	check(sim.apply_action({ "type": "swap_tool", "ship": sh.id, "x": slot.x, "y": slot.y, "tool": "radar" }),
		"degisim baslamadi")
	check(not sim.apply_action({ "type": "swap_tool", "ship": sh.id, "x": slot.x, "y": slot.y, "tool": "dosimeter" }),
		"ikinci degisim ustuste basladi")
	check(sim.apply_action({ "type": "swap_tool", "ship": sh.id, "x": slot.x, "y": slot.y, "tool": cur }),
		"bekleyen degisim iptal edilemedi")
	check(sh.swap.is_empty(), "iptal edilen degisim kaldi")
	check(sim.apply_action({ "type": "swap_tool", "ship": sh.id, "x": slot.x, "y": slot.y, "tool": "" }),
		"alet sokulemedi")
	sim.step()
	check(int(sh.swap.get("end", 0)) > 0, "sokme hemen baslamadi (bedel yalniz iade)")
	check(not sim.apply_action({ "type": "swap_tool", "ship": sh.id, "x": slot.x, "y": slot.y, "tool": cur }),
		"suren degisim iptal edildi")
	sim._ship_try_depart(sh, -1)
	eq(sh.stall, Sim.ShipStall.SWAP, "degisimdeki gemi kalkisa hazir")
	# Yoldaki gemi degismez.
	var sh2 := _ship(sim, "research_ship")
	sh2.state = Sim.ShipState.TRANSIT
	check(not sim.apply_action({ "type": "swap_tool", "ship": sh2.id, "x": slot.x, "y": slot.y, "tool": "radar" }),
		"yoldaki gemide alet degisti")
	# Enerjisi yetmeyen tasarim reddedilir: tek panelli arastirma gemisine kol.
	var sh3 := _ship(sim, "research_ship")
	var why := sim.content.design_error(sim.swapped_design(sh3, slot.x, slot.y, "robotic_arm"))
	if why != "":
		check(not sim.apply_action({ "type": "swap_tool", "ship": sh3.id, "x": slot.x, "y": slot.y,
			"tool": "robotic_arm" }), "kurala uymayan tasarima degisildi")
	stage_done("alet_kurallari")


func _test_swap_save(db: ContentDb) -> void:
	var sim := _world(db)
	var sh := _ship(sim, "research_ship")
	var slot := _slot_of(db, sh)
	sim.apply_action({ "type": "swap_tool", "ship": sh.id, "x": slot.x, "y": slot.y, "tool": "" })
	sim.step()
	var loaded := Sim.from_dict(db, JSON.parse_string(JSON.stringify(sim.to_dict())))
	check(loaded != null, "degisimli kayit yuklenemedi")
	if loaded == null:
		return
	eq(loaded.ships[0].swap, sh.swap, "degisim kayittan donmedi")
	for _i in db.tool_swap_ticks + 5:
		sim.step()
		loaded.step()
	eq(loaded.fingerprint(), sim.fingerprint(), "degisimli kayit ayristi")
	stage_done("alet_kayit")


## Kollu is gemisi (G13): kabin once gelir, kol istasyon kurmayi ekler.
## Kurdugu istasyon rotasi olur; murettebati ve kolu orada calisir.
func _test_work_ship(db: ContentDb) -> void:
	var sim := _world(db)
	var sh := _ship(sim, "work_ship")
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
