extends TestCase
## C-tipi asteroit blogu (docs/10): adaylar ve takvim, istasyon yer kurallari,
## kizakta gemi insasi, cekirdek gemisinin yeni istasyon kurmasi, asteroitte
## regolit -> su + karbon, tanker seferi, B5 kilidi ve kaydin gidis-donusu.

const LIMIT := 40000


## Paket uc parcada kosar (paralel kosuda ayri surecler): "zincir" bu dosya,
## "hedef" test_nea_hedef.gd, "tanker" test_nea_tanker.gd.
func part() -> String:
	return "zincir"


func expected_stages() -> Array[String]:
	match part():
		"hedef":
			return ["adaylar", "metal", "pgm", "gemi_tasarimi", "kurallar", "kaya_kurali", "fabrika_kurali", "regolit_kurali"]
		"tanker":
			return ["tanker"]
	return ["yer_kurallari", "gemi_insasi", "cekirdek", "asteroit_uretim", "b5_kilidi", "kayit"]


func run() -> void:
	var db := ContentLoader.new().load_all()
	# Bu paket gunlerce kosar; yorungeden dusme (test_economy) konusu degil.
	db.scenario.drag_factor_milli = 0
	match part():
		"hedef":
			_test_targets(db)
			_test_rules(db)
			_test_rock_rule(db)
			_test_factory_rule(db)
			_test_regolith_rule(db)
			return
		"tanker":
			_test_tanker(db, _tanker_world(db))
			return
	var sim := _test_ship_build(db)
	if sim == null:
		return
	_test_core_flight(db, sim)
	if sim.outposts.is_empty():
		return
	_test_outpost(db, sim)
	_test_b5(db, sim)
	_test_save(db, sim)


## Asteroitten cikmayan maddenin modulleri o madende kurulamaz (Akin,
## 2026-12-29): C-tipinde metal, PGM, nadir toprak yok; Metal Rafinerisi,
## metal silosu, dokum, makine, PGM / nadir toprak rafinerisi, elektronik
## kurulamaz. Yakit, su, oksijen, karbon, regolit depolari ve otekiler her
## madende kurulur. Safak'ta kural yok.
func _test_rock_rule(db: ContentDb) -> void:
	var c: ContentDb.NeaTarget = null
	var m: ContentDb.NeaTarget = null
	for t: ContentDb.NeaTarget in db.nea_targets():
		if t.kind == "C" and c == null:
			c = t
		if t.kind == "M" and m == null:
			m = t
	check(c != null and m != null, "deneme: C ve M tipi aday yok")
	if c == null or m == null:
		return
	var leo := Sim.new(db)
	var cs := Sim.new(db)
	cs.site = c.id
	var ms := Sim.new(db)
	ms.site = m.id
	for rid: String in ["iron", "nickel", "pgm", "ree"]:
		check(cs.rock_lacks(rid), "C-tipinden %s cikiyor sayildi" % rid)
		check(not ms.rock_lacks(rid), "M-tipinden %s cikmiyor sayildi" % rid)
		check(not leo.rock_lacks(rid), "Safak'ta %s cikmaz sayildi" % rid)
	for rid: String in ["water", "carbon", "regolith", "propellant", "o2", "struct", "mech", "elec"]:
		check(not cs.rock_lacks(rid) and not ms.rock_lacks(rid), "%s bir madende cikmaz sayildi" % rid)
	var metal: Array[String] = ["metal_refinery", "metal_silo", "foundry", "machine_shop",
		"pgm_refinery", "ree_refinery", "electronics_fab"]
	var seen := 0
	for mid: String in db.module_order:
		var d := db.get_module(mid)
		if d.is_root or d.outpost_root or d.arm_only:
			continue
		check(not leo.rock_useless(mid), "Safak'ta %s ise yaramaz sayildi" % mid)
		check(not ms.rock_useless(mid), "M-tipinde %s ise yaramaz sayildi" % mid)
		if d.allowed_at("nea"):
			check(ms.quick_block(mid) != Sim.PlaceError.SITE, "M-tipinde %s kurulamiyor" % mid)
		if metal.has(d.base_id()):
			seen += 1
			check(cs.rock_useless(mid), "C-tipinde %s ise yarar sayildi" % mid)
			eq(cs.quick_block(mid), Sim.PlaceError.SITE, "C-tipinde %s kurulabiliyor" % mid)
		else:
			check(not cs.rock_useless(mid), "C-tipinde %s ise yaramaz sayildi" % mid)
			if d.allowed_at("nea"):
				check(cs.quick_block(mid) != Sim.PlaceError.SITE, "C-tipinde %s kurulamiyor" % mid)
	gte(seen, metal.size() * 2, "metal modullerinin buyuk boylari denenmedi")
	# Adi gecenler: yakit deposu her madende kurulur.
	for mid: String in ["tank_cryo", "tank_cryo_4", "tank_water", "tank_gas", "carbon_silo", "regolith_silo",
			"regolith_silo_3", "warehouse", "refinery", "refinery_2", "electrolyzer", "methane_plant"]:
		check(cs.quick_block(mid) != Sim.PlaceError.SITE and ms.quick_block(mid) != Sim.PlaceError.SITE,
			"%s madende kurulamiyor" % mid)
	# Hucre denetimi ve eylem de ayni kurala bakar.
	# Hucre uygun (omurganin ucu; ayni hucreye Safak'ta konur), engel kuraldir.
	for s: Sim in [cs, leo]:
		s._spawn_built("truss", 1, 0)
	var spot := Vector2i(2, 0)
	eq(cs._cell_error(spot.x, spot.y, db.get_module("metal_silo")), Sim.PlaceError.OK, "deneme: metal silosunun hucresi uygun degil")
	eq(cs.place_error(spot.x, spot.y, "metal_silo"), Sim.PlaceError.SITE, "C-tipinde metal silosu hucreye konabiliyor")
	check(leo.place_error(spot.x, spot.y, "metal_silo") != Sim.PlaceError.SITE, "Safak'ta metal silosuna kaya kurali soruldu")
	check(not cs.apply_action({ "type": "place", "x": spot.x, "y": spot.y, "module": "metal_silo" }),
		"C-tipinde metal silosu yerlestirildi")
	check(not cs.apply_action({ "type": "quick_build", "module": "foundry" }), "C-tipinde dokumhane kuruldu")
	# Hazir yerlesim (kosu baslangici) sorulmaz.
	cs._owned = true
	eq(cs.quick_block("metal_silo"), Sim.PlaceError.OK, "hazir yerlesimde kaya kurali soruldu")
	cs._owned = false
	# Izi olmayan madde: PGM'siz M-tipinde PGM rafinerisi ve elektronik
	# kurulamaz; Metal Rafinerisi, metal silosu (demir tutar) ve dokum kurulur.
	var pgm := m.pgm_permille
	m.pgm_permille = 0
	check(ms.rock_useless("pgm_refinery") and ms.rock_useless("electronics_fab"), "PGM'siz asteroitte PGM modulleri ise yarar sayildi")
	check(not ms.rock_useless("metal_refinery") and not ms.rock_useless("metal_silo") and not ms.rock_useless("foundry")
		and not ms.rock_useless("ree_refinery"), "PGM'siz asteroitte oteki metal modulleri ise yaramaz sayildi")
	m.pgm_permille = pgm
	stage_done("kaya_kurali")


## Madende fabrika yok, yalniz rafineri (Akin, 2026-12-29): yapi tasi ureten
## dort aile yalniz Safak'ta kurulur. Genel Ambar kalkti, deposu Asteroit
## Kontrol'de. Kayitta duranlarin yerine dolgu parca konur.
func _test_factory_rule(db: ContentDb) -> void:
	var m: ContentDb.NeaTarget = null
	for t: ContentDb.NeaTarget in db.nea_targets():
		if t.kind == "M":
			m = t
			break
	check(m != null, "deneme: M tipi aday yok")
	if m == null:
		return
	var leo := Sim.new(db)
	var ms := Sim.new(db)
	ms.site = m.id
	var seen := 0
	for mid: String in db.module_order:
		var d := db.get_module(mid)
		if d.category == "manufacture":
			seen += 1
			check(d.allowed_at("leo") and not d.allowed_at("nea"), "fabrika madende kurulabilir sayiliyor: %s" % mid)
			eq(ms.quick_block(mid), Sim.PlaceError.SITE, "M-tipi madende fabrika kurulabiliyor: %s" % mid)
			check(leo.quick_block(mid) != Sim.PlaceError.SITE, "Safak'ta fabrika kurulamiyor: %s" % mid)
		elif d.category == "refining" or d.category == "mining" or d.category == "process":
			check(d.allowed_at("nea"), "rafineri / yakit unitesi madende kurulamiyor: %s" % mid)
			check(ms.quick_block(mid) != Sim.PlaceError.SITE, "M-tipi madende %s kurulamiyor" % mid)
	gte(seen, 4 * 3, "fabrikalarin buyuk boylari denenmedi")
	for base: String in ["composite_shop", "foundry", "machine_shop", "electronics_fab"]:
		eq(db.get_module(base).category, "manufacture", "deneme: %s fabrika degil" % base)
	check(not ms.apply_action({ "type": "quick_build", "module": "composite_shop" }), "madende kompozit atolyesi kuruldu")
	check(db.get_module("general_store") == null and db.get_module("general_store_2") == null, "Genel Ambar hala var")

	# Kayit: madende kurulu (ya da kurulmakta) fabrika ve Genel Ambar.
	var sim := Sim.new(db)
	sim._spawn_built("truss", 1, 0)
	sim._spawn_built("foundry", 2, 0)
	var o := Sim.new(db, m.id, sim)
	o.station_id = 1
	sim._next_station_id = 2
	sim.outposts.append(o)
	o._spawn_built("outpost_control", 1, 0)
	for x in [-1, -2, -3, -4]:
		o._spawn_built("truss", x, 0)
	o._spawn_built("foundry", -1, -1)
	o._spawn_built("electronics_fab", -2, -1)
	o._spawn_built("warehouse", -3, -1)      # kayitta Genel Ambar olacak
	o._spawn_built("warehouse_2", -4, -2)    # kayitta Buyuk Genel Ambar olacak
	o._spawn_built("truss", -4, -1)
	o._spawn_built("composite_shop_2", -5, 0)
	o._spawn_built("refinery", -1, 1)
	o._spawn_built("machine_shop", -2, 1)
	var planned := o.module_at(-2, 1)
	planned.state = Sim.ModuleState.AWAITING
	planned.staged = { "struct": 2 }
	check(o.module_at(-5, 0).foot_dir != "", "deneme: buyuk atolyenin alani yok")
	o._ensure_capsule_dock()
	var ids: Array = o.modules.map(func(x: Sim.StationModule) -> int: return x.id)
	var truss0 := o.instance_count("truss")
	var d: Dictionary = JSON.parse_string(JSON.stringify(sim.to_dict()))
	var od: Dictionary = d["outposts"][0]
	var ic: Dictionary = od["_instance_count"]
	for e: Dictionary in od["modules"]:
		if String(e["def_id"]) == "warehouse":
			e["def_id"] = "general_store"
		elif String(e["def_id"]) == "warehouse_2":
			e["def_id"] = "general_store_2"
	check(o.module_at(-4, -2).foot_dir != "", "deneme: buyuk ambarin alani yok")
	ic.erase("warehouse")
	ic.erase("warehouse_2")
	ic["general_store"] = 1
	ic["general_store_2"] = 1
	(od["store"] as Dictionary)["struct"] = 999999999
	var loaded := Sim.from_dict(db, d)
	check(loaded != null, "fabrikali maden kaydi yuklenemedi")
	if loaded == null:
		return
	var lo: Sim = loaded.outposts[0]
	var truss := db.filler_of(false).id
	var corridor := db.filler_of(true).id
	# Genel Ambar ayni boydaki Ambar olur: yeri, alani ve kimligi aynen.
	eq(lo.module_at(-3, -1).def_id, "warehouse", "Genel Ambar Ambar olmadi")
	var big := lo.module_at(-4, -2)
	check(big != null and big.def_id == "warehouse_2" and big.is_built() and big.foot_dir == o.module_at(-4, -2).foot_dir,
		"Buyuk Genel Ambar Buyuk Ambar olmadi")
	eq(lo.instance_count("warehouse"), 1, "Ambar sayimi tutmuyor")
	eq(lo.instance_count("warehouse_2"), 1, "Buyuk Ambar sayimi tutmuyor")
	for cell: Vector2i in [Vector2i(-1, -1), Vector2i(-5, 0), Vector2i(-2, 1)]:
		var lm := lo.module_at(cell.x, cell.y)
		check(lm != null and lm.def_id == truss and lm.is_built() and lm.foot_dir == "" and lm.staged.is_empty() and not lm.left,
			"kalkan modulun yerinde kurulu omurga yok: %s" % cell)
	var lc := lo.module_at(-2, -1)
	check(lc != null and lc.def_id == corridor and lc.is_built(), "basincli fabrikanin yerinde koridor yok")
	eq(lo.module_at(-1, 1).def_id, "refinery", "rafineri de kalkti")
	eq(lo.module_at(1, 0).def_id, "outpost_control", "Kontrol kalkti")
	eq(loaded.module_at(2, 0).def_id, "foundry", "Safak'taki dokumhane kalkti")
	eq(lo.foot_owner_at(-6, 0), 0, "kalkan buyuk atolyenin alani dolu kaldi")
	eq(lo.modules.map(func(x: Sim.StationModule) -> int: return x.id), ids, "modul kimlikleri degisti")
	for old: String in ["foundry", "electronics_fab", "composite_shop_2", "machine_shop", "general_store", "general_store_2"]:
		eq(lo.instance_count(old), 0, "kalkan modul hala sayiliyor: %s" % old)
	eq(lo.instance_count(truss), truss0 + 3, "omurga sayimi tutmuyor")
	eq(lo.instance_count(corridor), 1, "koridor sayimi tutmuyor")
	eq(lo.instance_count("refinery"), 1, "rafineri sayimi bozuldu")
	lo.store["carbon"] = 999999999
	loaded.step()
	eq(lo.capacity_of("carbon"), int(db.get_module("outpost_control").storage["carbon"]), "karbon deposu Kontrol'unki degil")
	eq(lo.amount_of("carbon"), lo.capacity_of("carbon"), "stok depoya kirpilmadi")
	eq(lo.amount_of("struct"), lo.capacity_of("struct"), "deneme: yapi elemani depoyu doldurmadi")
	gte(lo.capacity_of("struct"), int(db.get_module("warehouse").storage["struct"]) + int(db.get_module("warehouse_2").storage["struct"]),
		"Ambar'a donen Genel Ambar yapi tasi tutmuyor")
	for lm2 in lo.modules:
		check(db.get_module(lm2.def_id).allowed_at("nea"), "madende kurulamayan modul kaldi: %s" % lm2.def_id)
	var again := Sim.from_dict(db, JSON.parse_string(JSON.stringify(loaded.to_dict())))
	check(again != null and again.outposts[0].modules.size() == lo.modules.size(), "donusmus kayit yeniden yuklenemedi")
	stage_done("fabrika_kurali")


## Regolit madende kalir (Akin, 2026-12-29: "Rafine etmeden regolit usse
## gelemez"): regolit isleyen dort aile ve Regolit Silosu yalniz madende
## kurulur, gemi regolit tasimaz. Kayitta Safak'ta kurulu olanin yerine
## omurga konur; gemideki regolit ve regolit emirleri duser.
func _test_regolith_rule(db: ContentDb) -> void:
	check(db.is_local("regolith"), "regolit yerel kaynak degil")
	for rid: String in db.resource_order:
		check(rid == "regolith" or not db.is_local(rid), "%s yerel kaynak sayildi" % rid)
	eq(Array(db.local_sites("regolith")), ["nea"], "regolit yalniz madende cikmiyor")
	check(db.validate().is_empty(), "icerik dogrulamasi hatali: %s" % str(db.validate()))
	var leo := Sim.new(db)
	check(leo.module_at(1, 0) == null and leo.module_at(2, 0) == null, "deneme: Safak'in dogusu dolu")
	leo._spawn_built("truss", 1, 0)
	var seen := 0
	for mid: String in db.module_order:
		var d := db.get_module(mid)
		if not d.storage.has("regolith") and not (d.has_process() and d.process.inputs.has("regolith")):
			continue
		seen += 1
		check(not d.allowed_at("leo") and d.allowed_at("nea"), "regolit modulu Safak'ta kurulabilir sayiliyor: %s" % mid)
		if d.outpost_root or d.arm_only:
			check(leo.quick_block(mid) != Sim.PlaceError.OK, "Safak'ta %s kurulabiliyor" % mid)
			continue    # yalniz robotik kol kurar: engeli baska
		eq(leo.quick_block(mid), Sim.PlaceError.SITE, "Safak'ta %s kurulabiliyor" % mid)
		eq(leo.place_error(2, 0, mid), Sim.PlaceError.SITE, "Safak'ta %s hucreye konabiliyor" % mid)
	# Dort uretim ailesi (uc boy) + silo (dort boy) + Asteroit Kontrol Modulu.
	gte(seen, 4 * 3 + 4 + 1, "regolit modullerinin buyuk boylari denenmedi")
	for base: String in ["refinery", "metal_refinery", "pgm_refinery", "ree_refinery", "regolith_silo"]:
		eq(Array(db.get_module(base).sites), ["nea"], "%s yalniz madende degil" % base)
	# Urunu isleyen ve depolayan Safak'ta da kalir.
	for mid: String in ["carbon_silo", "metal_silo", "metal_silo_3", "electrolyzer",
			"methane_plant", "tank_water"]:
		check(db.get_module(mid).allowed_at("leo") and db.get_module(mid).allowed_at("nea"), "%s bir yerde kurulamiyor" % mid)
		check(leo.quick_block(mid) != Sim.PlaceError.SITE, "Safak'ta %s kurulamiyor" % mid)
	check(not leo.apply_action({ "type": "quick_build", "module": "refinery" }), "Safak'ta rafineri kuruldu")
	check(not leo.apply_action({ "type": "place", "x": 2, "y": 0, "module": "regolith_silo" }), "Safak'ta regolit silosu yerlestirildi")
	# Dogrulama: regoliti isleyen modul Safak'ta kurulabilir yapilirsa icerik hatalidir.
	var rf := db.get_module("refinery")
	var keep: Array[String] = rf.sites
	rf.sites = ["leo", "nea"] as Array[String]
	check(not db.validate().is_empty(), "dogrulama Safak'ta kurulabilen rafineriyi yakalamadi")
	rf.sites = keep
	check(db.validate().is_empty(), "deneme: icerik eski haline donmedi")

	# Gemi regolit tasimaz: plan, manifesto, yukleme.
	var sim := Sim.new(db)
	var o := Sim.new(db, String(db.nea_targets()[0].id), sim)
	o.station_id = 1
	sim._next_station_id = 2
	sim.outposts.append(o)
	o._spawn_built("outpost_control", 1, 0)
	o._ensure_capsule_dock()
	o._recalc_station()
	sim._recalc_station()
	for rid: String in ["regolith", "carbon"]:
		o.store[rid] = o.capacity_of(rid)
		o.rules[rid] = [0, 0]                  # hepsini gonder (regolite elle yazilmis eski kural)
		sim.store_capacity[rid] = 500000000    # Safak'ta yer olsa bile
	gte(o.amount_of("regolith"), 1, "deneme: madende regolit yok")
	var plan := sim.transfer_plan(o, sim)
	gte(int(plan.get("carbon", 0)), 1, "deneme: karbon plana girmedi")
	check(not plan.has("regolith"), "regolit tasima planina girdi: %s" % str(plan))
	var sh := Sim.Ship.new()
	sh.id = sim._next_ship_id
	sim._next_ship_id += 1
	sh.design = db.get_ship("tanker").design.duplicate(true)
	sh.def_id = sim.ship_def(sh).id
	sh.state = Sim.ShipState.WAITING
	sh.phase = Sim.ShipPhase.LOAD
	sim.ships.append(sh)
	check(sim.apply_action({ "type": "set_manifest", "ship": sh.id, "on": true, "bring": ["regolith", "carbon"],
		"deliver": { "regolith": 5, "struct": 3 } }), "manifesto acilamadi")
	eq(sh.bring, ["carbon"], "manifestoya regolit yazildi")
	eq(sh.deliver, { "struct": 3 }, "goturulecekler listesine regolit yazildi")
	sh.bring = ["carbon", "regolith"]          # elle yazilsa bile yuklenmez
	sim._ship_load(sh, o, 0)
	gte(int(sh.cargo.get("carbon", 0)), 1, "deneme: gemi karbon yuklemedi")
	check(not sh.cargo.has("regolith"), "gemi regolit yukledi: %s" % str(sh.cargo))
	eq(o.amount_of("regolith"), o.capacity_of("regolith"), "madenin regoliti eksildi")
	check(Sim.limit_group("regolith") == "" and Sim.limit_group("iron") == "made" and Sim.limit_group("nickel") == "made",
		"regolit hala bir sinir grubunda ya da metaller grupsuz")
	check(not sim.apply_action({ "type": "set_limit", "station": 1, "key": "r:regolith", "min": 0, "max": 50 })
		and not o.has_lim("regolith"), "regolite sinir konabildi")
	check(sim.apply_action({ "type": "set_limit", "station": 1, "key": "r:iron", "min": 0, "max": 50 }), "deneme: demire sinir konamadi")

	# Kayit: Safak'ta kurulu regolit modulleri, gemide regolit, regolit emirleri.
	var w := Sim.new(db)
	var m: ContentDb.NeaTarget = null
	for t: ContentDb.NeaTarget in db.nea_targets():
		if t.kind == "M":
			m = t
			break
	check(m != null, "deneme: M tipi aday yok")
	if m == null:
		return
	var wo := Sim.new(db, m.id, w)
	wo.station_id = 1
	w._next_station_id = 2
	w.outposts.append(wo)
	wo._spawn_built("outpost_control", 1, 0)
	wo._spawn_built("truss", 2, 0)
	wo._spawn_built("refinery", 2, 1)
	wo._spawn_built("regolith_silo", 2, -1)
	wo._spawn_built("truss", 3, 0)
	wo._spawn_built("metal_refinery", 3, 1)
	wo._spawn_built("metal_refinery", 3, -1)
	wo._ensure_capsule_dock()
	var free := true
	for x in range(1, 9):
		free = free and w.module_at(x, 0) == null and w.module_at(x, 1) == null
	check(free, "deneme: Safak'in dogusu dolu")
	for x in range(1, 8):
		w._spawn_built("truss", x, 0)
	var gone := { 1: "refinery", 2: "metal_refinery", 3: "pgm_refinery", 4: "ree_refinery", 5: "regolith_silo" }
	for x: int in gone.keys():
		w._spawn_built(String(gone[x]), x, 1)
	w._spawn_built("metal_silo", 6, 1)
	w._spawn_built("metal_refinery", 7, 1)
	var planned := w.module_at(7, 1)
	planned.state = Sim.ModuleState.AWAITING
	planned.staged = { "struct": 2 }
	w._spawn_built("regolith_silo_2", 8, 0)
	check(w.module_at(8, 0).foot_dir != "", "deneme: buyuk silonun alani yok")
	w._recalc_station()
	gte(w.capacity_of("regolith"), 1, "deneme: eski Safak'ta regolit deposu yok")
	w.store["regolith"] = w.capacity_of("regolith")
	w.rules = { "regolith": [0, 0], "water": [800, -1] }
	w.limits = { "r:regolith": [0, 50], "raw": [0, 60], "made": [0, 60], "r:feni": [5, 50], "r:iron": [10, 70] }
	var ws := Sim.Ship.new()
	ws.id = w._next_ship_id
	w._next_ship_id += 1
	ws.design = db.get_ship("tanker").design.duplicate(true)
	ws.def_id = w.ship_def(ws).id
	ws.state = Sim.ShipState.WAITING
	ws.phase = Sim.ShipPhase.LOAD
	ws.manifest = true
	ws.routes = [1]
	ws.cargo = { "regolith": 4000, "carbon": 300 }
	ws.bring = ["carbon", "regolith"]
	ws.deliver = { "regolith": 5, "struct": 3 }
	w.ships.append(ws)
	var ids: Array = w.modules.map(func(x: Sim.StationModule) -> int: return x.id)
	var truss := db.filler_of(false).id
	var truss0 := w.instance_count(truss)
	var d: Dictionary = JSON.parse_string(JSON.stringify(w.to_dict()))
	(d["ships"][0] as Dictionary)["grade_water"] = 80    # eski kaydin tenor alanlari
	(d["ships"][0] as Dictionary)["grade_metal"] = 300
	# Demir/Nikel oncesi kayit (docs/05, 2026-12-31 karar 4): Manyetik Ayirici ve
	# Karbonil Rafinerisi, Fe-Ni Tanesi ve Saf Metal, iki ayri arastirma.
	for e: Dictionary in d["modules"]:
		if String(e["def_id"]) == "metal_refinery":
			e["def_id"] = "mag_separator" if int(e["x"]) == 2 else "carbonyl_refinery"
	(d["_instance_count"] as Dictionary).erase("metal_refinery")
	d["_instance_count"]["mag_separator"] = 1
	d["_instance_count"]["carbonyl_refinery"] = 1
	var od: Dictionary = d["outposts"][0]
	for e: Dictionary in od["modules"]:
		if String(e["def_id"]) == "metal_refinery":
			e["def_id"] = "mag_separator" if int(e["y"]) == 1 else "carbonyl_refinery"
	(od["_instance_count"] as Dictionary).erase("metal_refinery")
	od["_instance_count"]["mag_separator"] = 1
	od["_instance_count"]["carbonyl_refinery"] = 1
	(d["store"] as Dictionary)["feni"] = 5000
	(d["store"] as Dictionary)["metal"] = 3000
	(d["store"] as Dictionary)["iron"] = 1000
	(od["store"] as Dictionary)["feni"] = 2000
	(d["ships"][0]["cargo"] as Dictionary)["metal"] = 700
	d["ships"][0]["bring"] = ["carbon", "regolith", "feni", "metal"]
	(d["ever_built"] as Array).append("mag_separator")
	d["research"] = { "mad_magsep": 1, "kim_mond": 1 }
	var loaded := Sim.from_dict(db, d)
	check(loaded != null, "Safak'ta rafinerili kayit yuklenemedi")
	if loaded == null:
		return
	for x: int in gone.keys():
		var lm := loaded.module_at(x, 1)
		check(lm != null and lm.def_id == truss and lm.is_built() and lm.foot_dir == "" and not lm.left,
			"kalkan %s yerinde kurulu omurga yok" % gone[x])
	var lp := loaded.module_at(7, 1)
	check(lp != null and lp.def_id == truss and lp.is_built() and lp.staged.is_empty(), "kurulmakta olan ayiricinin yerinde omurga yok")
	var lb := loaded.module_at(8, 0)
	check(lb != null and lb.def_id == truss and lb.foot_dir == "", "buyuk silonun yerinde omurga yok")
	eq(loaded.module_at(6, 1).def_id, "metal_silo", "metal silosu da kalkti")
	eq(loaded.modules.map(func(x: Sim.StationModule) -> int: return x.id), ids, "modul kimlikleri degisti")
	for old: String in ["refinery", "mag_separator", "carbonyl_refinery", "metal_refinery", "pgm_refinery", "ree_refinery",
			"regolith_silo", "regolith_silo_2"]:
		eq(loaded.instance_count(old), 0, "kalkan modul hala sayiliyor: %s" % old)
	eq(loaded.instance_count(truss), truss0 + 7, "omurga sayimi tutmuyor")
	eq(loaded.instance_count("metal_silo"), 1, "metal silosu sayimi bozuldu")
	for lm2 in loaded.modules:
		check(db.get_module(lm2.def_id).allowed_at("leo"), "Safak'ta kurulamayan modul kaldi: %s" % lm2.def_id)
	var lo: Sim = loaded.outposts[0]
	check(lo.module_at(2, 1).def_id == "refinery" and lo.module_at(2, -1).def_id == "regolith_silo", "madendeki rafineri / silo kalkti")
	# Madendeki eski ayirici ve karbonil Metal Rafinerisi olur; stok demire gecer.
	check(lo.module_at(3, 1).def_id == "metal_refinery" and lo.module_at(3, -1).def_id == "metal_refinery"
		and lo.module_at(3, 1).is_built(), "madendeki eski ayirici / karbonil Metal Rafinerisi olmadi")
	eq(lo.instance_count("metal_refinery"), 2, "donusen Metal Rafinerisi sayimi tutmuyor")
	eq(lo.instance_count("mag_separator") + lo.instance_count("carbonyl_refinery"), 0, "kalkan modul madende hala sayiliyor")
	eq(loaded.amount_of("iron"), 9000, "eski Fe-Ni ve Saf Metal demire eklenmedi")
	eq(lo.amount_of("iron"), 2000, "madendeki eski Fe-Ni demire gecmedi")
	check(not loaded.store.has("feni") and not loaded.store.has("metal") and not lo.store.has("feni"), "kalkan kaynak depoda kaldi")
	check(loaded.research_level("mad_metal") == 1 and not loaded.research.has("kim_mond") and not loaded.research.has("mad_magsep"),
		"eski metal arastirmalari Metal rafinasyonuna gecmedi")
	check(loaded.ever_built.has("metal_refinery") and not loaded.ever_built.has("mag_separator"), "eski ayirici kurulmus sayilmiyor")
	var ls: Sim.Ship = loaded.ships[0]
	eq(ls.cargo, { "carbon": 300, "iron": 700 }, "gemideki regolit kalkmadi ya da eski metal demire gecmedi")
	eq(ls.bring, ["carbon", "iron"], "getirilecekler listesinde regolit ya da kalkan kaynak kaldi")
	eq(ls.deliver, { "struct": 3 }, "goturulecekler listesinde regolit kaldi")
	eq(loaded.rules, { "water": [800, -1] }, "regolit kurali kalkmadi")
	eq(loaded.limits, { "made": [0, 60], "r:iron": [10, 70] }, "regolit ya da kalkan grubun siniri kalkmadi")
	loaded.step()
	eq(loaded.capacity_of("regolith"), 0, "Safak'ta regolit deposu kaldi")
	eq(loaded.amount_of("regolith"), 0, "Safak'ta regolit stoku kaldi")
	gte(lo.capacity_of("regolith"), 1, "madenin regolit deposu kalkti")
	var again := Sim.from_dict(db, JSON.parse_string(JSON.stringify(loaded.to_dict())))
	check(again != null and again.modules.size() == loaded.modules.size() and again.fingerprint() == loaded.fingerprint(),
		"donusmus kayit yeniden yuklenince degisti")
	stage_done("regolit_kurali")


## Tanker parcasi icin kisa yoldan dunya: kizak ve liman hazir kurulu,
## cekirdek gemisi aninda biter ve hizli rotayla adaya gidip istasyon kurar.
## Tanker insaati gemi yoldayken baslar (zincirdeki uzun beklemeler yok).
## Donuste getirilecek su ve karbon asteroit deposuna konur.
func _tanker_world(db: ContentDb) -> Sim:
	var sim := Sim.new(db)
	sim.credits = 10000000
	sim.research["kes_spec_water"] = 1
	check(sim.apply_action({ "type": "buy_license", "license": "shipbuilding" }), "lisans alinamadi")
	sim._spawn_built("truss", 1, 0)
	sim._spawn_built("slipway", 2, 0)
	sim._recalc_station()
	give_port(sim)
	for rid in ["struct", "mech", "elec"]:
		sim.store[rid] = sim.capacity_of(rid)
	var slip := sim.module_at(2, 0)
	check(sim.apply_action({ "type": "build_ship", "at": 0, "slipway": slip.id, "ship": "core_ship" }),
		"cekirdek gemisi insasi baslamadi")
	sim.step()
	var sh: Sim.Ship = sim.ships[0]
	sh.progress = sim.ship_work(sh)
	_run_until(sim, func() -> bool: return sh.state == Sim.ShipState.READY)
	var target: ContentDb.NeaTarget = db.nea_targets()[0]
	for rid in ["struct", "mech", "elec"]:
		sim.store[rid] = sim.capacity_of(rid)
	check(sim.apply_action({ "type": "launch", "ship": sh.id, "target": target.id, "fast": true,
		"deliver": { "struct": 30, "mech": 20, "elec": 12 } }), "cekirdek gemisi firlatilamadi")
	sh.fuel = db.get_ship("core_ship").fuel_capacity
	_run_until(sim, func() -> bool: return sh.slipway == 0 and sh.state == Sim.ShipState.TRANSIT)
	_run_until(sim, func() -> bool: return not sim.outposts.is_empty())
	check(not sim.outposts.is_empty(), "tanker dunyasinda asteroit istasyonu kurulmadi")
	if not sim.outposts.is_empty():
		var o: Sim = sim.outposts[0]
		for rid in ["water", "carbon"]:
			o.store[rid] = o.capacity_of(rid)
	return sim


func _test_targets(db: ContentDb) -> void:
	var targets := db.nea_targets()
	eq(targets.size(), db.nea.count + db.nea.extra + db.nea.m_count, "aday sayisi tutmuyor")
	# Adaylar gozlemevi bulmadan gorunmez (docs/09 §4); tarama Spektroskopi I
	# ve calisanli bir gozlemevi ister, adaylari tek tek bulur.
	var s0 := Sim.new(no_maint())
	eq(s0.visible_targets().size(), 0, "aranmadan aday gorundu")
	eq(s0.asteroid_search_blocker(), "research", "spektroskopisiz tarama")
	s0.research["kes_spec_water"] = 1
	eq(s0.asteroid_search_blocker(), "none", "gozlemevisiz tarama")
	s0.run_ticks(60)
	eq(s0.nea_search_pts, 0, "gozlemevisiz tarama ilerledi")
	var obs := _place_built(s0, "observatory")
	check(obs != null, "gozlemevi konamadi")
	# Dunya kumandasi bir calisan sayilir; baslangic robotlari kendiliginden katilir.
	eq(s0.asteroid_search_blocker(), "", "kadrosuz gozlemevi taramadi")
	eq(s0.observe_rate(), (Sim.OBS_REMOTE + s0.robot_count()) * 1000, "Dunya kumandasi hizi yanlis")
	# Is gucu dagilimi: laboratuvar yokken herkes gozlemde (yer yettigince), sigmayan bosta.
	_place_built(s0, "robot_station")
	s0.robots_built = 4
	var split := s0.staff_split()
	check(not split["busy"], "is yokken is var gorundu")
	eq(int(split["look"][1]), mini(s0.robot_count(), 5) * 1000, "gozlemevi kadrosu yanlis")
	eq(int(split["build"][1]), s0.robot_count() * 1000 - int(split["look"][1]), "sigmayan robot kayip")
	eq(int(split["obs_short"]), 0, "yari payla yer yetmiyor")
	s0.apply_action({ "type": "set_science_share", "value": 0 })
	eq(int(s0.staff_split()["obs_short"]), maxi(s0.robot_count() - 5, 0) * 1000, "gozlemevi yetersiz sayisi")
	# Is cikinca %60 insaata gider, bitince doner.
	var site := Sim.StationModule.new()
	site.def_id = "truss"
	site.state = Sim.ModuleState.BUILDING
	s0.modules.append(site)
	split = s0.staff_split()
	check(split["busy"], "insaat is sayilmadi")
	eq(int(split["build"][1]), s0.robot_count() * 600, "is varken insaat payi yanlis")
	eq(int(split["look"][1]), s0.robot_count() * 400, "is varken gozlem payi yanlis")
	s0.modules.erase(site)
	var rate := s0.observe_rate()
	eq(rate, 1000 + mini(s0.robot_count(), 5) * 1000, "kadrolu tarama hizi yanlis")
	var need := (s0.nea_search_need() - s0.nea_search_pts + rate - 1) / rate
	s0.run_ticks(need - 1)
	eq(s0.visible_targets().size(), 0, "tarama bitmeden aday gorundu")
	check(s0.asteroid_search_permille() > 900, "tarama ilerlemesi yanlis")
	s0.run_ticks(1)
	eq(s0.visible_targets().size(), 1, "ilk aday bulunmadi")
	check(s0.asteroids_known(), "bulunan aday bilinmiyor")
	var back := Sim.from_dict(db, s0.to_dict())
	eq(back.visible_targets().size(), 1, "kayit bulunan adaylari unuttu")
	eq(back.science_share, 0, "kayit is gucu payini unuttu")
	var guard := 0
	while s0.asteroid_search_blocker() == "" and guard < 100000:
		s0.step()
		guard += 1
	eq(s0.asteroid_search_blocker(), "done", "tarama bitmedi")
	eq(s0.visible_targets().size(), db.nea.count, "taramadan sonra gorunen aday sayisi tutmuyor")
	# Buyuk gozlemevi 10 kat koltuk ve %10 verim.
	var big := db.get_module("observatory_2")
	check(big != null and big.observers == 50 and big.staff_eff() == 1100, "buyuk gozlemevi tanimi yanlis")
	var core2 := db.get_module("rd_core_2")
	check(core2 != null and core2.researchers == 40 and core2.rd_core, "buyuk ARGE cekirdegi tanimi yanlis")
	var again := ContentLoader.new().load_all().nea_targets()
	for i in targets.size():
		var a: ContentDb.NeaTarget = targets[i]
		var b: ContentDb.NeaTarget = again[i]
		check(a.name == b.name and a.dv_min == b.dv_min and a.phase == b.phase,
			"ayni seed farkli aday uretti")
		var is_m := i >= db.c_target_total()
		eq(a.kind, "M" if is_m else "C", "aday sinifi sirasina uymuyor")
		var wr: Array[int] = db.nea.m_water_permille if is_m else db.nea.water_permille
		gte(a.water_permille, wr[0], "su orani araligin altinda")
		lte(a.water_permille, wr[1], "su orani araligin ustunde")
		if is_m:
			gte(a.metal_permille, db.nea.metal_permille[0], "metal orani araligin altinda")
			lte(a.metal_permille, db.nea.metal_permille[1], "metal orani araligin ustunde")
			# Metalin bir kismi nikel, kalani demir (kabaca %90 / %10).
			gte(a.nickel_permille, a.metal_permille * db.nea.nickel_share_permille[0] / 1000, "nikel payi araligin altinda")
			lte(a.nickel_permille, a.metal_permille * db.nea.nickel_share_permille[1] / 1000, "nikel payi araligin ustunde")
			gte(a.nickel_permille, 1, "M-tipi adayda nikel yok")
			eq(a.iron_permille() + a.nickel_permille, a.metal_permille, "demir + nikel metal oranina esit degil")
			gte(a.iron_permille(), a.nickel_permille * 4, "demir nikelden cok degil")
			eq(a.nickel_permille, b.nickel_permille, "ayni seed farkli nikel payi uretti")
		else:
			eq(a.metal_permille, 0, "C-tipi adayda metal var")
			eq(a.nickel_permille, 0, "C-tipi adayda nikel var")
		# Takvim: pencere merkezinde dv_min, yarim periyotta dv_min + span.
		var center := (a.period - a.phase) % a.period
		eq(a.dv_at(center), a.dv_min, "pencere merkezinde dv en dusuk degil")
		eq(a.dv_at(center + a.period / 2), a.dv_min + a.dv_span, "yarim periyotta dv en yuksek degil")
		check(a.is_green(center) and not a.is_green(center + a.period / 2), "yesil pencere yanlis")
		var wait := a.ticks_to_green(center + a.period / 2)
		check(wait > 0 and a.is_green(center + a.period / 2 + wait), "yesile kalan sure yanlis")
		check(not a.is_green(center + a.period / 2 + wait - 1), "yesile kalan sure bir tick gec")
		gte(a.green_left(center), 1, "pencere icinde kalan sure sifir")
	check(targets[0].name != targets[1].name or targets[0].dv_min != targets[1].dv_min,
		"adaylar birbirinin aynisi")
	stage_done("adaylar")
	_test_metal(db)


## B asamasi (docs/14; docs/05 2026-12-31 karar 4): M-tipi adaylar
## Spektroskopi II ile gorunur; metal zinciri Metal Rafinerisi ->
## dokumhane/makine atolyesi diye acilir. Rafineri regoliti demir ve nikele
## ayirir; tuketiciler ayrilmis metali kullanir.
func _test_metal(db: ContentDb) -> void:
	var sim := Sim.new(db)
	sim.asteroids_found = true    # arama _test_targets'in konusu
	var kinds := func() -> Array:
		return sim.visible_targets().map(func(t: ContentDb.NeaTarget) -> String: return t.kind)
	check(not kinds.call().has("M"), "Spektroskopi II'siz M-tipi aday gorundu")
	eq(sim.research_blocker("kes_spec_feni"), "prereq", "Spektroskopi I'siz Spektroskopi II acildi")
	sim.research["kes_spec_water"] = 1
	sim.research["kes_spec_feni"] = 1
	sim._rebuild_effects()
	eq(kinds.call().count("M"), mini(2, db.nea.m_count), "Spektroskopi II M-tipi adaylari gostermedi")
	eq(sim.visible_targets().size(), db.nea.count + mini(2, db.nea.m_count), "C-tipi gorunurlugu degisti")

	# Kilit zinciri: arastirma + bir onceki modul.
	sim.ever_built["regolith_digger"] = true
	check(not sim.module_unlocked("metal_refinery"), "arastirmasiz Metal Rafinerisi acildi")
	check(sim.unlock_near("metal_refinery"), "Metal Rafinerisi tek adim uzakta degil")
	sim.research["mad_metal"] = 1
	check(sim.module_unlocked("metal_refinery"), "Metal rafinasyonu Metal Rafinerisi'ni acmadi")
	sim.research["mal_casting"] = 1
	sim.research["rob_machining"] = 1
	check(not sim.module_unlocked("foundry") and not sim.module_unlocked("machine_shop"),
		"Metal Rafinerisi kurulmadan dokum/isleme acildi")
	check(sim.unlock_near("foundry"), "rafineri kurulunca acilacak dokumhane yakin degil")
	sim.ever_built["metal_refinery"] = true
	check(sim.module_unlocked("foundry") and sim.module_unlocked("machine_shop"),
		"dokumhane ve makine atolyesi acilmadi")
	check(db.get_science("kim_mond") == null and db.get_science("mad_magsep") == null
		and db.get_module("mag_separator") == null and db.get_module("carbonyl_refinery") == null
		and db.get_resource("feni") == null and db.get_resource("metal") == null, "kalkan zincirin bir parcasi iceride kaldi")

	# Metal Rafinerisi regolitin metalini demir ve nikele ayirir; Regolit
	# Rafinerisi metali gormez.
	sim.grade_water = 20
	sim.grade_carbon = 10
	sim.grade_metal = 400
	sim.grade_nickel = 40
	var sep := sim._outputs_of(db.get_module("metal_refinery").process, "metal_refinery")
	eq(sep, { "iron": 7200, "nickel": 800 }, "Metal Rafinerisi demir ve nikeli tenore gore ayirmadi")
	var ref := sim._outputs_of(db.get_module("refinery").process, "refinery")
	eq(ref, { "water": 400, "carbon": 200 }, "rafineri ciktisi degisti")
	var back := Sim.from_dict(db, JSON.parse_string(JSON.stringify(sim.to_dict())))
	check(back != null and back.grade_metal == 400 and back.grade_nickel == 40, "metal ve nikel tenoru kayittan donmedi")

	# Tuketici ayrilmis metali kullanir (ham karisim girdi degildir): yapi
	# elemani ve mekanizma demirden, elektronik nikel + PGM + nadir topraktan.
	# Tarifin kutlesi yapi tasinin kalkis agirligidir.
	var recipes := { "foundry": ["struct", ["iron"]], "composite_shop": ["struct", ["carbon"]], "machine_shop": ["mech", ["iron"]],
		"electronics_fab": ["elec", ["nickel", "pgm", "ree"]] }
	for mid: String in recipes.keys():
		var p := db.get_module(mid).process
		var block := String(recipes[mid][0])
		var rids: Array = p.inputs.keys()
		rids.sort()
		eq(rids, recipes[mid][1], "%s girdileri beklenen metaller degil" % mid)
		eq(int(p.outputs.get(block, 0)), 1, "%s bir cevrimde bir %s uretmiyor" % [mid, block])
		var grams := 0
		for rid in p.inputs.keys():
			grams += int(p.inputs[rid])
		eq(grams, db.get_resource(block).launch() * 1000, "%s tarifinin kutlesi kalkis agirligina esit degil" % mid)

	# Dunya'ya ikisi de satilir: nikel degerli, demir ucuz.
	var buyer := db.scenario.buyer
	check(buyer.sells("nickel") and buyer.sells("iron"), "nikel ya da demir satilmiyor")
	gte(int(buyer.prices["nickel"]), int(buyer.prices["iron"]) * 20, "nikel demirden belirgin pahali degil")
	_test_metal_run(db)
	stage_done("metal")
	_test_pgm(db)


## Metal zinciri calisirken: M-tipi madende Metal Rafinerisi regoliti adayin
## tenoruyle demir ve nikele cevirir; Safak'ta dokumhane demirden yapi elemani,
## elektronik fabrikasi nikel + PGM + nadir topraktan elektronik yapar.
func _test_metal_run(db: ContentDb) -> void:
	var m: ContentDb.NeaTarget = null
	for t: ContentDb.NeaTarget in db.nea_targets():
		if t.kind == "M":
			m = t
			break
	if m == null:
		return
	var w := Sim.new(db)
	var o := Sim.new(db, m.id, w)
	o.station_id = 1
	w._next_station_id = 2
	w.outposts.append(o)
	o._spawn_built("outpost_control", 1, 0)
	for x in range(2, 8):
		o._spawn_built("truss", x, 0)
	for x in range(2, 5):
		o._spawn_built("solar", x, 1)
		o._spawn_built("radiator", x, -1)
	o._spawn_built("battery", 5, 1)
	o._spawn_built("metal_refinery", 6, 1)
	o._spawn_built("metal_silo", 7, 1)
	o._ensure_capsule_dock()
	o._recalc_station()
	o.battery_charge = o.battery_capacity
	o.grade_metal = m.metal_permille
	o.grade_nickel = m.nickel_permille
	var feed := int(db.get_module("metal_refinery").process.inputs["regolith"])
	var cycles := o.capacity_of("regolith") / feed    # depo ne kadar regolit tutuyorsa
	gte(cycles, 2, "deneme: madenin regolit deposu iki cevrime yetmiyor")
	o.store["regolith"] = feed * cycles
	check(o.capacity_of("iron") > 0 and o.capacity_of("nickel") > 0, "deneme: madende metal deposu yok")
	var guard := 0
	while o.amount_of("regolith") > 0 and guard < 2000:
		w.step()
		guard += 1
	for i in 30:
		w.step()    # son cevrim de bitsin
	eq(o.amount_of("regolith"), 0, "Metal Rafinerisi regoliti islemedi")
	eq(o.amount_of("iron"), cycles * (feed * m.iron_permille() / 1000), "demir adayin demir tenoruyle cikmadi")
	eq(o.amount_of("nickel"), cycles * (feed * m.nickel_permille / 1000), "nikel adayin nikel tenoruyle cikmadi")
	gte(o.amount_of("iron"), o.amount_of("nickel") * 4, "demir nikelden cok cikmadi")
	check(o.amount_of("water") == 0 and o.amount_of("carbon") == 0, "Metal Rafinerisi su ya da karbon verdi")

	# Safak: dokumhane demiri, elektronik fabrikasi nikeli tuketir.
	for x in range(1, 9):
		w._spawn_built("truss", x, 0)
	for x in range(1, 6):
		w._spawn_built("solar", x, 1)
		w._spawn_built("radiator", x, -1)
	w._spawn_built("battery", 6, 1)
	w._spawn_built("warehouse", 6, -1)
	w._spawn_built("foundry", 7, 1)
	w._spawn_built("metal_silo", 7, -1)
	w._spawn_built("electronics_fab", 8, 1)
	w._recalc_station()
	w.battery_charge = w.battery_capacity
	w.altitude = 600000    # deneme boyunca dusmesin
	var fp := db.get_module("foundry").process
	var ep := db.get_module("electronics_fab").process
	w.store["iron"] = int(fp.inputs["iron"]) * 2
	for rid in ep.inputs.keys():
		w.store[rid] = int(ep.inputs[rid])
	var struct0 := w.amount_of("struct")
	var elec0 := w.amount_of("elec")
	guard = 0
	while (w.amount_of("struct") < struct0 + 2 or w.amount_of("elec") < elec0 + 1) and guard < 3000:
		w.step()
		guard += 1
	eq(w.amount_of("struct"), struct0 + 2, "dokumhane iki cevrimlik demirden iki yapi elemani yapmadi")
	eq(w.amount_of("elec"), elec0 + 1, "elektronik fabrikasi nikelden elektronik yapmadi")
	eq(w.amount_of("iron"), 0, "dokumhane demiri tuketmedi")
	eq(w.amount_of("nickel"), 0, "elektronik fabrikasi nikeli tuketmedi")


## C asamasi (docs/14): Spektroskopi III; PGM ve nadir toprak ayrisitirma;
## elektronik fabrikasi; PGM satisi.
func _test_pgm(db: ContentDb) -> void:
	for t in db.nea_targets():
		var a: ContentDb.NeaTarget = t
		if a.kind == "M":
			gte(a.pgm_permille, db.nea.pgm_permille[0], "PGM orani araligin altinda")
			lte(a.pgm_permille, db.nea.pgm_permille[1], "PGM orani araligin ustunde")
			gte(a.ree_permille, db.nea.ree_permille[0], "nadir toprak araligin altinda")
		else:
			check(a.pgm_permille == 0 and a.ree_permille == 0, "C-tipi adayda PGM/nadir toprak var")
	var sim := Sim.new(db)
	sim.research["kes_spec_water"] = 1
	sim.research["kes_spec_feni"] = 1
	eq(sim.research_blocker("kim_pgm"), "prereq", "Spektroskopi III'suz PGM ayristirma acildi")
	sim.research["kes_spec_pgm"] = 1
	sim.research["mad_metal"] = 1
	eq(sim.research_blocker("enj_circuits"), "prereq", "ayristirmasiz devre uretimi acildi")
	sim.research["kim_pgm"] = 1
	sim.research["kim_ree"] = 1
	sim.ever_built["regolith_digger"] = true
	check(not sim.module_unlocked("ree_refinery") and not sim.module_unlocked("pgm_refinery"),
		"Metal Rafinerisi kurulmadan ayristiricilar acildi")
	sim.ever_built["metal_refinery"] = true
	check(sim.module_unlocked("ree_refinery"), "nadir toprak ayristirici acilmadi")
	check(sim.module_unlocked("pgm_refinery"), "PGM ayristirici acilmadi")
	sim.ever_built["pgm_refinery"] = true
	check(not sim.module_unlocked("electronics_fab"), "devre uretimsiz fabrika acildi")
	sim.research["enj_circuits"] = 1
	check(sim.module_unlocked("electronics_fab"), "elektronik fabrikasi acilmadi")

	# Tenor: ayristiricilar regolitin PGM ve nadir toprak payini ayirir.
	sim.grade_pgm = 3
	sim.grade_ree = 8
	eq(sim._outputs_of(db.get_module("pgm_refinery").process, "pgm_refinery"), { "pgm": 60 },
		"PGM ayristirici tenoru ayirmadi")
	eq(sim._outputs_of(db.get_module("ree_refinery").process, "ree_refinery"), { "ree": 160 },
		"nadir toprak ayristirici tenoru ayirmadi")
	var loaded := Sim.from_dict(db, JSON.parse_string(JSON.stringify(sim.to_dict())))
	check(loaded != null and loaded.grade_pgm == 3 and loaded.grade_ree == 8, "tenor kayittan donmedi")
	stage_done("pgm")
	_test_ship_parts(db)


## Gemi tasarimi (docs/11 §2): degerler parcalardan; kurallar (kokpit, motor,
## yakit, halka, tek parca, motor agzi, itki) reddeder; tur parcalardan cikar.
## Surumler (G14): her turun hazir surumleri gecerli, simetrik ve adli.
func _test_ship_parts(db: ContentDb) -> void:
	for sid in db.ship_order:
		var sd := db.get_ship(sid)
		gte(sd.variants.size(), 1, "%s surumsuz" % sid)
		eq(sd.design, (sd.variants[0] as ContentDb.ShipVariant).design, "%s turun tasarimi ilk surum degil" % sid)
		for vv in sd.variants:
			var sv: ContentDb.ShipVariant = vv
			var vd := db.design_def(sv.design)
			eq(db.design_error(sv.design), "", "%s %s gecersiz" % [sid, sv.id])
			eq(db.design_class(sv.design), sid, "%s %s baska tur" % [sid, sv.id])
			check(vd.thrust_ok(), "%s %s dolu kalkamiyor" % [sid, sv.id])
			eq(vd.variant, sv.id, "%s %s surumunu bilmiyor" % [sid, sv.id])
			eq(vd.short_name, db.variant_title(sid, sv.id), "%s %s adi" % [sid, sv.id])
	# Enerji (docs/11 §2.2): paneller tuketimi karsilamali; batarya sayilir.
	var bare_power: Array = []
	for e in db.get_ship("tanker").design:
		if String(e["p"]) != "solar":
			bare_power.append(e.duplicate())
	check(db.design_error(bare_power).begins_with("Enerji az"), "panelsiz tanker kabul edildi: " + db.design_error(bare_power))
	var tkp := db.design_def(db.get_ship("tanker").design)
	eq(tkp.power, 2 * db.get_ship_part("solar").power, "panel enerjisi sayilmadi")
	eq(tkp.power_use, db.get_ship_part("cockpit").power_use, "kokpit tuketimi sayilmadi")
	eq(tkp.battery, db.get_ship_part("battery").battery, "batarya sayilmadi")
	# Isi (docs/11 §2.2): harcanan enerji isiya doner; govde hucre basina az
	# atar, fazlasi icin radyator. Cekirdek gemisinin kolu radyatorsuz isinir.
	var core_d: Array = db.get_ship("core_ship").design
	eq(db.design_error(core_d), "", "cekirdek gemisi gecersiz: " + db.design_error(core_d))
	var no_rad := core_d.filter(func(e: Dictionary) -> bool: return e["p"] != "radiator")
	check(db.design_error(no_rad).begins_with("Isı fazla"), "radyatorsuz kollu gemi isinmadi: " + db.design_error(no_rad))
	gte(db.design_def(core_d).heat_reject, db.design_def(core_d).power_use, "cekirdek gemisinin isisi atilmiyor")
	# Hazir surumler ayna simetrik: kokpitin ekseninde, itki eksende.
	var all_designs: Array = []
	for sid in db.ship_order:
		for vv in db.get_ship(sid).variants:
			all_designs.append(["%s %s" % [sid, (vv as ContentDb.ShipVariant).id], (vv as ContentDb.ShipVariant).design])
	for pair in all_designs:
		var sid: String = pair[0]
		var d: Array = pair[1]
		var axis2 := 0
		var foot := {}
		for e in d:
			var p := db.get_ship_part(String(e["p"]))
			if p.root:
				axis2 = 2 * int(e["x"]) + 1
			for dx in p.w:
				for dy in p.h:
					foot[Vector2i(int(e["x"]) + dx, int(e["y"]) + dy)] = true
		var sym := true
		for c in foot.keys():
			sym = sym and foot.has(Vector2i(axis2 - 1 - (c as Vector2i).x, (c as Vector2i).y))
		check(sym, "%s hazir tasarimi simetrik degil" % sid)
		check(absi(db.design_def(d).axis_offset) < 150, "%s itki ekseninde degil: %d" % [sid, db.design_def(d).axis_offset])
	var lopsided: Array = db.get_ship("tanker").design.duplicate(true)
	lopsided.append({ "p": "cabin", "x": 11, "y": 8 })
	check(db.design_def(lopsided).axis_offset > 150, "yana kayik kutle denge uyarisi vermiyor")
	# Robotik kol (docs/11 G11): kollu gemi cekirdek gemisi.
	var core := db.get_ship("core_ship")
	eq(core.founds, "anchor", "kollu gemi istasyon kurmuyor")
	gte(core.robots, 1, "kol is gucu vermiyor")
	gte(core.layout.size(), 1, "kolun kurulum duzeni yok")
	# Is gemisi (G13, G15): tek surum, kolsuz (istasyonu cekirdek gemisi kurar).
	eq(db.get_ship("work_ship").variants.size(), 1, "is gemisinin tek surumu yok")
	eq(db.get_ship("work_ship").founds, "", "is gemisinde kol var")
	# Adlar (G15): buyukluk ve islev adda; tek surumlu tur turun adini tasir.
	eq(db.design_def(db.get_variant("tanker", "mk2").design).short_name, "Büyük Tanker", "buyuk tanker adi")
	eq(db.design_def(db.get_variant("work_ship", "mk1").design).short_name, "İş Gemisi", "is gemisi adi")
	eq(db.canon_opts("tanker", ["yok"]), null, "tanimsiz secenek kanonik")
	var early := Sim.new(db)
	eq(early.variant_blocker("work_ship", "mk1"), "", "is gemisi kurulamiyor")
	check(early.variant_blocker("core_ship", "mk1") != "", "spektroskopisiz cekirdek gemisi acik")
	check(early.variant_blocker("tanker", "yok") != "", "olmayan surum acik")
	# Arastirma gemisi: Bilim Guvertesi her surumde, inis araci Mk2'de.
	eq(db.get_ship("research_ship").variants.size(), 1, "arastirma gemisinin tek surumu yok")
	eq(db.design_def(db.get_variant("research_ship", "mk1").design).instruments, ["lander", "science_deck"],
		"arastirma gemisinin aletleri")
	early.ever_built["slipway"] = true
	eq(early.variant_blocker("research_ship", "mk1"), "", "kizakli dunyada arastirma gemisi kilitli")
	var base: Array = db.get_ship("tanker").design
	var tk := db.design_def(base)
	# Degerler parcalarin toplami.
	var mass := 0
	var work := 0
	var fuel := 0
	for e in base:
		var p := db.get_ship_part(String(e["p"]))
		mass += p.mass
		work += p.build_work
		fuel += p.fuel_capacity
	eq(tk.mass, mass, "kutle parcalarin toplami degil")
	eq(tk.build_work, work, "is parcalarin toplami degil")
	eq(tk.fuel_capacity, fuel, "yakit parcalarin toplami degil")
	eq(int(tk.cargo_caps.get("liquid", 0)), 4000, "sivi tanki kapasitesi")
	eq(int(tk.cargo_caps.get("solid", 0)), 4000, "kati ambar kapasitesi")
	# Bir yakit tanki daha: kutle ve yakit artar, yakit tuketimi kutleyle buyur.
	var more := base.duplicate(true)
	more.append({ "p": "fuel_tank", "x": 6, "y": 10 })
	var v := db.design_def(more)
	eq(v.fuel_capacity, tk.fuel_capacity + db.get_ship_part("fuel_tank").fuel_capacity, "tank yakit eklemedi")
	gte(v.fuel_for(5000), tk.fuel_for(5000) + 1, "agir tasarim daha cok yakmiyor")
	eq(db.design_error(more), "", "gecerli ek tank reddedildi")
	# Kurallar.
	var without := func(pid: String) -> Array:
		return base.filter(func(e: Dictionary) -> bool: return e["p"] != pid)
	check(db.design_error(without.call("cockpit")) != "", "kokpitsiz tasari gecti")
	check(db.design_error(without.call("dock_ring")) != "", "halkasiz tasari gecti")
	check(db.design_error(without.call("engine")) != "", "motorsuz tasari gecti")
	var over := base.duplicate(true)
	over.append({ "p": "hold", "x": 7, "y": 11 })
	check(db.design_error(over) != "", "ust uste binen parca gecti")
	var loose := base.duplicate(true)
	loose.append({ "p": "hold", "x": 0, "y": 0 })
	check(db.design_error(loose) != "", "kopuk parca gecti")
	var nozzle := base.duplicate(true)
	nozzle.append({ "p": "spine", "x": 7, "y": 12 })
	check(db.design_error(nozzle) != "", "agzi kapali motor gecti")
	var outside := base.duplicate(true)
	outside.append({ "p": "tank_gas", "x": 17, "y": 0 })
	check(db.design_error(outside) != "", "izgara disina tasan parca gecti")
	var heavy := base.duplicate(true)
	heavy.append({ "p": "tank_cryo", "x": 11, "y": 8 })
	check(db.design_error(heavy).begins_with("Motor az"), "motoru yetmeyen tasari gecti: " + db.design_error(heavy))
	heavy.append({ "p": "engine", "x": 8, "y": 11 })
	eq(db.design_error(heavy), "", "ek motorlu agir tasari reddedildi")
	# Tur parcalardan cikar.
	var crewed := base.duplicate(true)
	crewed.append({ "p": "cabin", "x": 11, "y": 8 })
	eq(db.design_class(crewed), "work_ship", "kabinli gemi is gemisi degil")
	eq(db.design_def(crewed).crew, 3, "kabin murettebat eklemedi")
	# Kargo siniflari: su sivi tankina, sonra genel ambara.
	var sim := Sim.new(db)
	sim.credits = 10000000
	sim.ever_built["anchor"] = true
	sim.apply_action({ "type": "buy_license", "license": "shipbuilding" })
	sim.apply_action({ "type": "place", "x": 1, "y": 0, "module": "truss" })
	sim.apply_action({ "type": "place", "x": 2, "y": 0, "module": "slipway" })
	sim.apply_action({ "type": "commit" })
	give_port(sim)
	var slip := sim.module_at(2, 0)
	if slip == null:
		check(false, "kizak konamadi")
		return
	build_now(sim, slip)
	build_now(sim, sim.module_at(1, 0))    # fatura yalniz gemininki kalsin
	var act := func(ship: String, variant: String) -> bool:
		return sim.apply_action({ "type": "build_ship", "at": 0, "slipway": slip.id, "ship": ship, "variant": variant })
	check(not act.call("yok", ""), "tanimsiz tur kabul edildi")
	check(not act.call("tanker", "yok"), "tanimsiz surum kabul edildi")
	check(not act.call("tanker", "mk2"), "kilitli Mk2 kabul edildi")
	check(not sim.apply_action({ "type": "build_ship", "at": 0, "slipway": slip.id, "ship": "tanker",
		"variant": "mk1", "options": ["metan"] }), "kalkan metan secenegi kabul edildi")
	check(not act.call("tanker", "metan"), "eski metan surumu kabul edildi")
	check(act.call("tanker", ""), "ilk surum kurulamadi")
	var sh: Sim.Ship = sim.ships[sim.ships.size() - 1]
	eq(sh.def_id, "tanker", "tur")
	eq(sim.ship_variant(sh), "mk1", "surum verilmeyince ilk surum degil")
	eq(sh.design, base, "gemi surumun tasarimini almadi")
	eq(sim.pending_bill(), sim.ship_def(sh).cost, "kizak faturasi tasarimin bedeli degil")
	eq(sim.cargo_room(sh, "liquid"), 4000, "sivi yeri sivi tanki degil")
	sh.cargo["water"] = 3900 * 1000
	eq(sim.cargo_room(sh, "liquid"), 100, "tankta kalan yer")
	eq(sim.cargo_room(sh, "gas"), 0, "genel ambarsiz tankerde gaz yeri var")
	eq(sim.cargo_room(sh, "solid"), 4000, "kati yeri")
	sh.cargo.clear()
	# Kayit: tasarim ve surum doner; tasarimsiz (eski) gemi silinir.
	var dict: Dictionary = JSON.parse_string(JSON.stringify(sim.to_dict()))
	var loaded := Sim.from_dict(db, dict)
	var back: Sim.Ship = loaded.ships[loaded.ships.size() - 1]
	eq(back.design, sh.design, "tasarim kayittan donmedi")
	eq(sim.ship_variant(back), "mk1", "surum kayittan donmedi")
	(dict["ships"][0] as Dictionary).erase("design")
	eq(Sim.from_dict(db, dict).ships.size(), 0, "tasarimsiz eski gemi silinmedi")
	# Eski kayit: alet yuvali tasarim en yakin surume, metan tankeri tankere.
	var old: Dictionary = JSON.parse_string(JSON.stringify(sim.to_dict()))
	var oe: Dictionary = old["ships"][0]
	oe["def_id"] = "work_ship"
	oe["design"] = [{ "p": "cockpit", "x": 8, "y": 6 }, { "p": "slot", "x": 8, "y": 7, "i": "robotic_arm" }]
	var ow: Sim.Ship = Sim.from_dict(db, old).ships[0]
	eq([ow.def_id, sim.ship_variant(ow)], ["work_ship", "mk1"], "kollu eski is gemisi is gemisine donmedi")
	# Kalkan kollu surumun (gecerli) tasarimi da is gemisine doner.
	oe["design"] = [{ "p": "cockpit", "x": 8, "y": 6 }, { "p": "solar", "x": 5, "y": 7 }, { "p": "cabin", "x": 7, "y": 7 },
		{ "p": "dock_ring", "x": 8, "y": 7 }, { "p": "cabin", "x": 9, "y": 7 }, { "p": "solar", "x": 10, "y": 7 },
		{ "p": "robotic_arm", "x": 7, "y": 8 }, { "p": "radiator", "x": 5, "y": 9 }, { "p": "radiator", "x": 10, "y": 9 },
		{ "p": "hold", "x": 7, "y": 11 }, { "p": "battery", "x": 8, "y": 11 }, { "p": "hold", "x": 9, "y": 11 },
		{ "p": "fuel_tank", "x": 7, "y": 12 }, { "p": "fuel_tank", "x": 8, "y": 12 }, { "p": "fuel_tank", "x": 9, "y": 12 },
		{ "p": "fuel_tank", "x": 7, "y": 13 }, { "p": "fuel_tank", "x": 8, "y": 13 }, { "p": "fuel_tank", "x": 9, "y": 13 },
		{ "p": "engine", "x": 7, "y": 14 }, { "p": "engine", "x": 8, "y": 14 }, { "p": "engine", "x": 9, "y": 14 }]
	var ow2: Sim.Ship = Sim.from_dict(db, old).ships[0]
	eq([ow2.def_id, sim.ship_variant(ow2), sim.ship_def(ow2).founds], ["work_ship", "mk1", ""],
		"kalkan kollu surum is gemisine donmedi")
	oe["def_id"] = "methane_tanker"
	var md: Array = db.get_variant("tanker", "mk1").design.duplicate(true)
	for e in md:
		if String(e["p"]) == "engine":
			e["p"] = "engine_methane"
	oe["design"] = md
	var om: Sim.Ship = Sim.from_dict(db, old).ships[0]
	eq([om.def_id, sim.ship_variant(om), sim.ship_options(om)], ["tanker", "mk1", []],
		"metan tankeri kucuk tanker olmadi")
	_test_refit(db, sim, sh, slip)
	stage_done("gemi_tasarimi")


## Yukseltme (docs/11 G14): gemi kizaga cekilir, fark faturasi ve is odenir,
## sonra limana doner. Iptalde eski surume doner, odenen fark geri gelir.
func _test_refit(db: ContentDb, sim: Sim, sh: Sim.Ship, slip: Sim.StationModule) -> void:
	# Kizaktan cikmis, Safak'ta bekleyen tanker.
	sh.slipway = 0
	sh.state = Sim.ShipState.DOCKING
	sh.progress = 0
	check(sim.refit_blocker(sh, "mk2").contains("araştırması"), "arastirmasiz Mk2'ye yukseltildi")
	check(sim.refit_blocker(sh, "mk1") != "", "ayni surume yukseltildi")
	sim.research["mal_composite"] = 1
	eq(sim.refit_blocker(sh, "mk2"), "", "Mk2 yukseltmesi engelli: " + sim.refit_blocker(sh, "mk2"))
	check(not sim.apply_action({ "type": "refit_ship", "ship": sh.id, "slipway": 999, "variant": "mk2" }),
		"olmayan kizakta yukseltildi")
	check(sim.apply_action({ "type": "refit_ship", "ship": sh.id, "slipway": slip.id, "variant": "mk2" }),
		"yukseltme baslamadi")
	eq([sh.slipway, sh.state, sim.ship_variant(sh)], [slip.id, Sim.ShipState.AWAITING, "mk2"], "gemi kizaga cekilmedi")
	var mk1 := db.get_variant("tanker", "mk1").design
	var mk2 := db.get_variant("tanker", "mk2").design
	var diff := sim.refit_cost("tanker", mk1, mk2)
	eq(sim.pending_bill(), diff, "yukseltme faturasi surum farki degil")
	gte(sim.refit_work("tanker", mk2), 1, "yukseltme is istemiyor")
	check(sim.refit_work("tanker", mk2) < db.design_def(mk2).build_work, "yukseltme yeni gemi kadar is")
	check(not sim.apply_action({ "type": "build_ship", "at": 0, "slipway": slip.id, "ship": "tanker" }),
		"yukseltilen geminin kizagina yeni gemi kondu")
	check(sim.refit_blocker(sh, "mk1") != "", "kizaktaki gemi yeniden yukseltilebildi")
	# Kayit yukseltmeyi tasir.
	var back: Sim.Ship = Sim.from_dict(db, JSON.parse_string(JSON.stringify(sim.to_dict()))).get_ship(sh.id)
	eq([sim.ship_variant(back), back.slipway, back.refit.get("design", [])], ["mk2", slip.id, mk1],
		"yukseltme kayittan donmedi")
	# Iptal: eski surum, kizaktan cikis.
	check(sim.apply_action({ "type": "cancel_ship", "ship": sh.id }), "yukseltme iptal edilemedi")
	eq([sim.ship_variant(sh), sh.slipway, sh.design], ["mk1", 0, mk1], "iptal eski surume donmedi")
	check(sim.ships.has(sh), "yukseltme iptali gemiyi sildi")
	# Bastan sona: malzeme odenir, is biter, gemi Mk2 olarak limana doner.
	check(sim.apply_action({ "type": "refit_ship", "ship": sh.id, "slipway": slip.id, "variant": "mk2" }),
		"ikinci yukseltme baslamadi")
	for rid in ["struct", "mech", "elec"]:
		sim.store[rid] = sim.capacity_of(rid)
	var struct_before := sim.amount_of("struct")
	sim.step()
	eq(sh.state, Sim.ShipState.BUILDING, "malzeme varken yukseltme baslamadi")
	eq(sim.amount_of("struct"), struct_before - int(diff.get("struct", 0)), "fark faturasi odenmedi")
	_run_until(sim, func() -> bool: return sh.slipway == 0)
	eq([sh.slipway, sim.ship_variant(sh), sh.refit.is_empty()], [0, "mk2", true], "yukseltme bitmedi")
	gte(sh.state, Sim.ShipState.DOCKING, "yukseltilen gemi limana donmedi")
	eq(sim.ship_def(sh).cargo_caps.get("solid", 0), 8000, "Mk2'nin kargosu gelmedi")


## Kosul saglanana dek (en cok LIMIT tick) ilerletir: kurulum is ister.
func _run_until(sim: Sim, cond: Callable) -> void:
	var guard := 0
	while not cond.call() and guard < LIMIT:
		sim.step()
		guard += 1


## Safak'a kizak kurar ve cekirdek gemisini insa eder.
func _test_ship_build(db: ContentDb) -> Sim:
	var sim := Sim.new(db)
	sim.credits = 10000000
	# Cekirdek gemisi yorungede Spektroskopi I ister (docs/14); arastirma
	# test_science'in konusu.
	sim.research["kes_spec_water"] = 1
	# Yer kurallari: kazici asteroitte, itici Safak'ta.
	eq(sim.place_error(1, 0, "regolith_digger"), Sim.PlaceError.SITE, "kazici Safak'a konabildi")
	eq(sim.place_error(1, 0, "anchor"), Sim.PlaceError.UNKNOWN, "asteroit koku elle konabildi")
	eq(sim.place_error(1, 0, "outpost_control"), Sim.PlaceError.UNKNOWN, "kolun modulu elle konabildi")
	stage_done("yer_kurallari")

	check(sim.apply_action({ "type": "place", "x": 1, "y": 0, "module": "truss" }), "omurga konamadi")
	# Kizak gemi insa lisansiyla acilir (docs/13).
	eq(sim.place_error(2, 0, "slipway"), Sim.PlaceError.LOCKED, "lisanssiz kizak konabildi")
	check(sim.apply_action({ "type": "buy_license", "license": "shipbuilding" }), "lisans alinamadi")
	check(sim.apply_action({ "type": "place", "x": 2, "y": 0, "module": "slipway" }), "kizak konamadi")
	check(sim.apply_action({ "type": "commit" }), "tasari onaylanamadi")
	give_port(sim)
	sim.store["struct"] = sim.capacity_of("struct")
	sim.store["mech"] = sim.capacity_of("mech")
	sim.store["elec"] = sim.capacity_of("elec")
	# Robotlar kurar (docs/12): kizak karmasik is, saatler surer.
	_run_until(sim, func() -> bool: return sim.module_at(2, 0).is_built())
	var slip := sim.module_at(2, 0)
	check(slip != null and slip.is_built(), "kizak kurulmadi")
	if slip == null:
		return null
	check(not sim.apply_action({ "type": "build_ship", "at": 0, "slipway": 1, "ship": "core_ship" }),
		"kizak olmayan modulde gemi insa edildi")
	check(sim.apply_action({ "type": "build_ship", "at": 0, "slipway": slip.id, "ship": "core_ship" }),
		"cekirdek gemisi insasi baslamadi")
	check(not sim.apply_action({ "type": "build_ship", "at": 0, "slipway": slip.id, "ship": "tanker" }),
		"dolu kizakta ikinci gemi baslatildi")
	eq(sim.remove_error(slip.id), Sim.RemoveError.SHIP_ON_SLIPWAY, "uzerinde gemi olan kizak sokulebilir")
	# Surukleme yavaslamasi kutleyle ters orantili; yakit bedeli ise ALANLA
	# orantili (kutle iki yonde sadelesir). Alanin etkisi: dusus x kutle.
	# Bu pakette surukleme kapali; bu olcum icin iki tick acilir. Irtifa adimi
	# gemi adimindan once kosar: ilk tick gemisiz olcer, ikinci gemiyle.
	db.scenario.drag_factor_milli = 3000
	var struct_before := sim.amount_of("struct")
	sim.step()
	var drag_before := sim.drag_per_tick * sim.station_mass
	var sh: Sim.Ship = sim.ships[0]
	sim.step()
	db.scenario.drag_factor_milli = 0
	sim._touched = true    # icerik kosu ortasinda degisti
	eq(sh.state, Sim.ShipState.BUILDING, "malzeme varken gemi insaati baslamadi")
	eq(sim.amount_of("struct"), struct_before - int(db.get_ship("core_ship").cost["struct"]),
		"gemi faturasi odenmedi")
	gte(sim.drag_per_tick * sim.station_mass, drag_before + 1, "kizaktaki gemi surukleme alani eklemedi")
	gte(sim.station_mass, db.get_ship("core_ship").mass, "kizaktaki gemi kutle eklemedi")
	_run_until(sim, func() -> bool: return sh.state == Sim.ShipState.READY)
	eq(sh.state, Sim.ShipState.READY, "gemi insaati bitmedi")
	eq(sh.progress >= db.get_ship("core_ship").build_work, true, "gemi isi tamamlanmadan hazir oldu")
	stage_done("gemi_insasi")
	return sim


func _test_core_flight(db: ContentDb, sim: Sim) -> void:
	var sh: Sim.Ship = sim.ships[0]
	var target: ContentDb.NeaTarget = db.nea_targets()[0]
	# Kit: Safak'in deposundan; yakit dogrudan verilir (Safak'ta kriyo tank yok).
	sim.store["struct"] = sim.capacity_of("struct")
	sim.store["mech"] = sim.capacity_of("mech")
	sim.store["elec"] = sim.capacity_of("elec")
	check(not sim.apply_action({ "type": "launch", "ship": sh.id, "target": "yok" }), "tanimsiz adaya fÄ±rlatildi")
	check(sim.apply_action({ "type": "launch", "ship": sh.id, "target": target.id,
		"deliver": { "struct": 30, "mech": 20, "elec": 12 } }), "cekirdek gemisi fÄ±rlatilamadi")
	# Kurmaya giden gemi gidis + donusun %50 fazlasi (2,5 bacak) yakit ister.
	var green: int = target.dv_min + target.dv_span * target.green_half() * 2 / target.period
	eq(sim.ship_reserve(sh), mini(sim.ship_fuel_for(sh, green) * 5 / 2, db.get_ship("core_ship").fuel_capacity),
		"cekirdek gemisi donus yakitini yaninda getirmiyor")
	check(sim.ship_fuel_for(sh, green) * 5 / 2 <= db.get_ship("core_ship").fuel_capacity,
		"cekirdek gemisinin deposu donus payina yetmiyor")
	sh.fuel = db.get_ship("core_ship").fuel_capacity
	sim.step()
	# Ayni tick'te limana yanasir, yukler, yakit alir; sonra limandan cikip
	# yakinda park eder ve pencereyi orada bekler.
	eq(int(sh.cargo.get("mech", 0)), 20, "kit yuklenmedi")
	check(sh.state == Sim.ShipState.WAITING or sh.state == Sim.ShipState.TRANSIT,
		"yuklenen gemi limandan cikip park etmiyor")
	eq(sh.berth, 0, "park eden gemi limani tutuyor")
	check(sh.fuel > 0, "gemi yakit almadan park etti")
	check(sh.berth == 0 or sim.content.get_module(sim.get_module(sh.berth).def_id).port_area > 0,
		"gemi limandan baska yere yanasti")
	sim.step()
	eq(int(sh.cargo.get("mech", 0)), 20, "limanda bekleyen gemi her tick yeniden yukluyor")
	# Ekonomik kalkis: yalnizca yesil pencerede.
	var guard := 0
	while sh.state != Sim.ShipState.TRANSIT and guard < LIMIT:
		sim.step()
		guard += 1
		if sh.state != Sim.ShipState.TRANSIT and target.is_green(sim.tick):
			break
	if sh.state != Sim.ShipState.TRANSIT:
		sim.step()
	eq(sh.state, Sim.ShipState.TRANSIT, "gemi pencerede kalkmadi")
	check(target.is_green(sh.depart_tick), "gemi pencere disinda ekonomik kalkti")
	eq(sh.arrive_tick - sh.depart_tick, target.transit_eco, "ekonomik yolculuk suresi yanlis")
	while sim.outposts.is_empty() and sim.tick <= sh.arrive_tick:
		sim.step()
	eq(sim.outposts.size(), 1, "varista asteroit istasyonu kurulmadi")
	# Gemi kaybolmaz (docs/11 G12): istasyonda kalir, kolu orada calisir.
	eq(sim.ships.size(), 1, "cekirdek gemisi varista kayboldu")
	if sim.outposts.is_empty():
		return
	var o: Sim = sim.outposts[0]
	eq(o.site, target.id, "istasyon yanlis adaya kuruldu")
	eq(o.station_id, 1, "ilk asteroit istasyonu 1 numara olmali")
	eq(o.tick, sim.tick, "asteroit istasyonunun saati dunyayla ayni degil")
	eq(sh.at, o.station_id, "gemi kurdugu istasyonda degil")
	eq(sh.target, "", "gemi gorevi bitmedi")
	eq(o.modules[0].def_id, "anchor", "kok modul Capa degil")
	check(o.modules[0].is_built(), "Capa kurulu gelmedi")
	var placed: Array = []
	for m in o.modules:
		placed.append(m.def_id)
	eq(placed, ["anchor", "outpost_control", "ship_port", "docking"], "kol ilk modulleri koymadi")
	# Kapsul iskelesi kurulu gelir; Capa'nin agzi kapsul almaz.
	var dock := o.get_module(o.capsule_dock_id())
	check(dock != null and dock.is_built() and dock.def_id == "docking", "kapsul iskelesi kurulu gelmedi")
	check(dock != null and (dock.x != 0 or dock.y != 1), "iskele kazicinin yerini (Capa'nin guneyi) aldi")
	check(o._find_free_berth({}) != o._root_id(), "kapsul Capa'ya yanasabiliyor")
	eq(o.module_at(1, 0).state, Sim.ModuleState.AWAITING, "kolun modulu aninda kuruldu")
	check(o.sunlit and o.altitude == 0, "asteroitte golge ya da irtifa var")
	# Kol modulleri ambardaki kitle ve kendi is gucuyle kurar.
	sim.step()
	eq(o.robot_count(), db.get_ship("core_ship").robots, "kol istasyonun is gucune katilmadi")
	_run_until(sim, func() -> bool:
		for m in o.modules:
			if not m.is_built():
				return false
		return true)
	for m in o.modules:
		check(m.is_built(), "%s kurulmadi" % m.def_id)
	var bill := {}
	for mid in ["outpost_control", "ship_port"]:
		var c: Dictionary = db.get_module(mid).cost
		for rid in c.keys():
			bill[rid] = int(bill.get(rid, 0)) + int(c[rid])
	eq(o.amount_of("mech"), 20 - int(bill.get("mech", 0)), "kitten kalan istasyona inmedi")
	eq(int(sh.cargo.get("mech", 0)), 0, "kit gemide kaldi")
	sim.step()
	check(sim.ship_in_port(sh), "gemi bitince limana yanasmadi")
	eq(o.robot_count(), db.get_ship("core_ship").robots + db.get_module("outpost_control").robots,
		"Kontrol robotlari is gucune katilmadi")
	for rid: String in ["water", "carbon", "regolith", "iron", "nickel", "pgm", "ree", "struct", "mech", "elec"]:
		eq(o.capacity_of(rid), int(db.get_module("outpost_control").storage.get(rid, 0)) + int(db.get_module("anchor").storage.get(rid, 0))
			+ int(db.get_module("ship_port").storage.get(rid, 0)) + int(db.get_module("docking").storage.get(rid, 0)),
			"yeni madenin ilk deposu Kontrol'den gelmiyor: %s" % rid)
		gte(int(db.get_module("outpost_control").storage.get(rid, 0)), 1, "Kontrol %s tutmuyor" % rid)
	check(not sim.apply_action({ "type": "launch", "ship": 99, "target": target.id }), "olmayan gemi fÄ±rlatildi")
	stage_done("cekirdek")


func _test_outpost(db: ContentDb, sim: Sim) -> void:
	var o: Sim = sim.outposts[0]
	var target := db.get_target(o.site)
	eq(o.place_error(0, 1, "thruster"), Sim.PlaceError.SITE, "itici asteroite konabildi")
	check(not sim.apply_action({ "type": "order", "station": 1, "supplier": "earth",
		"items": { "struct": 1 } }), "asteroite Dunya'dan siparis verildi")
	check(sim.apply_action({ "type": "place", "station": 1, "x": 0, "y": 1, "module": "regolith_digger" }),
		"kazici asteroite konamadi")
	# Kazici 4x4 alan kaplar: alanina modul konamaz; kayitta kalir, eski (alansiz)
	# kazici kayittan silinir.
	var dig := o.module_at(0, 1)
	eq(dig.foot_dir, "s", "kazicinin alan yonu")
	var fr := o.foot_rect(0, 1, "s", 4)
	eq(int(fr["x1"]) - int(fr["x0"]) + 1, 4, "kazici alaninin eni")
	eq(int(fr["y1"]) - int(fr["y0"]) + 1, 4, "kazici alaninin boyu")
	eq(o.foot_owner_at(0, 3), dig.id, "alanin hucresi kaziciya ait degil")
	eq(o.place_error(0, 2, "truss"), Sim.PlaceError.IN_FOOTPRINT, "kazici alanina omurga kondu")
	var saved: Dictionary = JSON.parse_string(JSON.stringify(sim.to_dict()))
	var back := Sim.from_dict(db, saved)
	check(back != null and (back.outposts[0] as Sim).module_at(0, 1) != null, "kazici kayittan donmedi")
	for e in (saved["outposts"][0] as Dictionary)["modules"]:
		if String(e["def_id"]) == "regolith_digger":
			e.erase("foot_dir")
	var old := Sim.from_dict(db, saved)
	check(old != null and (old.outposts[0] as Sim).module_at(0, 1) == null
		and (old.outposts[0] as Sim).instance_count("regolith_digger") == 0, "eski kucuk kazici kayittan silinmedi")
	# Rafineri bir kazici KURULUNCA acilir (docs/13): tasarida olmasi yetmez.
	eq(o.place_error(0, 2, "refinery"), Sim.PlaceError.LOCKED, "kazicisiz dunyada rafineri konabildi")
	check(sim.apply_action({ "type": "commit", "station": 1 }), "asteroit tasarisi onaylanamadi")
	eq(sim.planned_count(), 0, "Safak'ta tasari olustu (eylem yanlis istasyona gitti)")
	for rid in ["struct", "mech", "elec"]:
		o.store[rid] = o.capacity_of(rid)
	_run_until(sim, func() -> bool: return o.module_at(0, 1).is_built())
	# Kazici 4x4 alan kaplar: rafineri usse bitisik ilk uygun hucreye.
	var rc := Vector2i(99, 99)
	for c in o._frontier():
		if o.place_error(c.x, c.y, "refinery") == Sim.PlaceError.OK:
			rc = c
			break
	check(sim.apply_action({ "type": "place", "station": 1, "x": rc.x, "y": rc.y, "module": "refinery" }),
		"kazici kurulunca rafineri konamadi")
	check(sim.apply_action({ "type": "commit", "station": 1 }), "rafineri tasarisi onaylanamadi")
	var credits := sim.credits
	_run_until(sim, func() -> bool: return o.amount_of("water") > 0 and o.amount_of("carbon") > 0)
	gte(o.module_at(0, 1).state, Sim.ModuleState.IDLE, "kazici kurulmadi")
	gte(o.amount_of("water"), 1, "rafineri su vermedi")
	gte(o.amount_of("carbon"), 1, "rafineri karbon vermedi")
	eq(o.grade_water, target.water_permille, "regolit tenoru adayin bileÅŸimi degil")
	eq(sim.credits, credits, "asteroit uretimi krediye dokundu")
	stage_done("asteroit_uretim")


func _test_b5(db: ContentDb, sim: Sim) -> void:
	# Kompozit atolyesi: rafineri KURULU olunca (herhangi bir istasyonda) acilir.
	var fresh := Sim.new(db)
	fresh.apply_action({ "type": "place", "x": 1, "y": 0, "module": "truss" })
	eq(fresh.place_error(1, 1, "composite_shop"), Sim.PlaceError.LOCKED,
		"rafinerisiz dunyada kompozit atolyesi konabildi")
	# Kompozit ayrica karbon kompozit arastirmasini ister (docs/14).
	eq(sim.place_error(3, 1, "composite_shop"), Sim.PlaceError.LOCKED,
		"arastirmasiz kompozit atolyesi konabildi")
	sim.research["mal_composite"] = 1
	eq(sim.place_error(3, 1, "composite_shop") == Sim.PlaceError.LOCKED, false,
		"asteroitteki rafineri Safak'taki atolyeyi acmadi")
	stage_done("b5_kilidi")


func _test_tanker(db: ContentDb, sim: Sim) -> void:
	var slip := sim.module_at(2, 0)
	var o: Sim = sim.outposts[0]
	# Madenin %90 bilesen istegi kapali: Safak'in taslari tankere kalsin.
	sim.apply_action({ "type": "set_limit", "shared": true, "key": "comp", "clear": true })
	sim.store["struct"] = sim.capacity_of("struct")
	sim.store["mech"] = sim.capacity_of("mech")
	sim.store["elec"] = sim.capacity_of("elec")
	check(sim.apply_action({ "type": "build_ship", "at": 0, "slipway": slip.id, "ship": "tanker" }),
		"tanker insasi baslamadi")
	var tk: Sim.Ship = sim.ships[sim.ships.size() - 1]
	_run_until(sim, func() -> bool: return tk.state == Sim.ShipState.READY)
	eq(tk.state, Sim.ShipState.READY, "tanker bitmedi")
	check(not sim.apply_action({ "type": "set_route", "ship": tk.id, "route": 7 }), "olmayan istasyona rota verildi")
	check(sim.apply_action({ "type": "set_route", "ship": tk.id, "route": o.station_id,
		"deliver": { "struct": 10 }, "bring": ["water", "carbon"], "fast": true }), "rota verilemedi")
	tk.fuel = db.get_ship("tanker").fuel_capacity
	var guard := 0
	while tk.state != Sim.ShipState.TRANSIT and guard < 50:
		sim.step()
		guard += 1
	eq(tk.state, Sim.ShipState.TRANSIT, "hizli rotadaki tanker kalkmadi")
	eq(int(tk.cargo.get("struct", 0)), 10, "goturulecek yapi elemani yuklenmedi")
	var t := db.get_target(o.site)
	eq(tk.arrive_tick - tk.depart_tick, t.transit_fast(), "hizli yolculuk suresi yanlis")
	var struct_there := o.amount_of("struct")
	while tk.at != 0 or tk.state == Sim.ShipState.TRANSIT:
		sim.step()
		guard += 1
		if guard > LIMIT:
			break
	gte(o.amount_of("struct"), mini(struct_there + 10, o.capacity_of("struct")), "yapi elemani asteroite inmedi")
	# Donus bacagi: su ve karbon kargoda.
	gte(int(tk.cargo.get("water", 0)) + sim.amount_of("water"), 1, "tanker su getirmedi")
	var arrive := tk.arrive_tick
	while sim.tick <= arrive + 2:
		sim.step()
	eq(sim.amount_of("water"), sim.capacity_of("water"), "Safak'a su inmedi")
	stage_done("tanker")


func _test_save(db: ContentDb, sim: Sim) -> void:
	# Onceki asama arastirmayi elle degistirdi: kayit, cizelgenin gordugu bir
	# durumdan alinsin (elle degisiklik ilk adimda islenir, oyunda boyle bir an yok).
	sim.run_ticks(3)
	var data: Variant = JSON.parse_string(JSON.stringify(sim.to_dict()))
	var loaded := Sim.from_dict(db, data)
	check(loaded != null, "asteroitli kayit yuklenemedi")
	if loaded == null:
		return
	eq(loaded.fingerprint(), sim.fingerprint(), "yuklenen dunya kaydedilenden farkli")
	eq(loaded.outposts[0].world(), loaded, "alt istasyonun dunyasi kurulmadi")
	for _i in 300:
		sim.step()
		loaded.step()
	eq(loaded.fingerprint(), sim.fingerprint(), "yuklenen dunya 300 tick sonra ayristi")
	var copy := sim.clone()
	copy.step()
	check(copy.fingerprint() != sim.fingerprint(), "kopya asliyla ayni nesne")
	stage_done("kayit")


## Dengeyi kuran kurallar (docs/10 Â§5): donus penceresi yarim periyot kayik;
## deposu olmayan kargo gemiyi tutmaz; dolu karbon silosu suyu kesmez;
## "hep hizli" rota yakit yetmezse yesilde ekonomik kalkar.
func _test_rules(db: ContentDb) -> void:
	var sim := Sim.new(db)
	var t: ContentDb.NeaTarget = db.nea_targets()[0]
	var o := Sim.new(db, t.id, sim)
	o.station_id = 1
	sim._next_station_id = 2
	sim.outposts.append(o)
	o._spawn_built("outpost_control", 0, 1)   # robotlar; su ve karbon deposu da onda
	var sh := Sim.Ship.new()
	sh.id = 1
	sim._next_ship_id = 2
	sh.def_id = "tanker"
	sh.state = Sim.ShipState.READY
	sim.ships.append(sh)
	check(sim.apply_action({ "type": "set_route", "ship": 1, "route": 1, "bring": ["water"] }), "rota verilemedi")
	eq(sim.ship_leg_tick(sh), sim.tick, "gidis bacagi takvimi kaymis")
	sh.at = 1
	eq(sim.ship_leg_tick(sh), sim.tick + t.period / 2, "donus penceresi yarim periyot kaymiyor")

	# Safak'ta karbon deposu yok: karbon gemide kalir, gemi bosaltmayi bitirir.
	sim.store["water"] = 0
	sh.cargo = { "carbon": 50000, "water": 1000 }
	check(not sim._ship_unload(sh, sim), "deposu olmayan karbon gemiyi tutuyor")
	eq(int(sh.cargo.get("carbon", 0)), 50000, "deposu olmayan karbon indi")
	eq(int(sh.cargo.get("water", 0)), 0, "su inmedi")

	# Dolu karbon silosu: rafineri yine de su verir, karbonu atar. (Tanker
	# disarida: yoksa asteroitte yanasip suyu alirdi.)
	sim.ships.erase(sh)
	# Kural testi: rafineri kilidini acan kilometre tasi (kazici) verilmis sayilir.
	sim.ever_built["regolith_digger"] = true
	for a in [{ "x": 1, "y": 0, "module": "refinery" }]:
		a["type"] = "place"
		a["station"] = 1
		check(sim.apply_action(a), "rafineri konamadi")
	sim.apply_action({ "type": "commit", "station": 1 })
	for rid in ["struct", "mech", "elec"]:
		o.store[rid] = o.capacity_of(rid)
	_run_until(sim, func() -> bool: return o.module_at(1, 0).is_built())
	o.store["carbon"] = o.capacity_of("carbon")
	o.store["regolith"] = o.capacity_of("regolith")
	o.grade_water = t.water_permille
	o.grade_carbon = t.carbon_permille
	var water := o.amount_of("water")
	sim.run_ticks(20)
	var rf := o.module_at(1, 0)
	gte(o.amount_of("water"), water + 1, "dolu karbon silosu rafineriyi durdurdu (durum %d/%d)" % [
		rf.state, rf.stall_reason])
	eq(o.amount_of("carbon"), o.capacity_of("carbon"), "karbon kapasiteyi asti")

	# Hep hizli rota, hizliya yetmeyen yakit: yesilde ekonomik kalkar.
	sim.ships.append(sh)
	sh.at = 0
	sh.leg = 1    # Safak'ta secilmis sefer (docs/11 L2)
	sh.cargo = {}
	sh.fast = true
	sh.state = Sim.ShipState.WAITING
	sh.phase = Sim.ShipPhase.READY
	sh.fuel = db.get_ship("tanker").fuel_for(t.dv_min + t.dv_span / 5) + 1
	sim.tick = t.period - t.phase % t.period + t.period * 3    # pencere merkezi
	check(t.is_green(sim.tick), "deneme ani yesil degil")
	var fast_need := sim.ship_leg_fuel(sh, true)
	check(sh.fuel < fast_need, "deneme yakiti hizliya yetiyor")
	sim._ship_try_depart(sh, 1)
	eq(sh.state, Sim.ShipState.TRANSIT, "yakiti hizliya yetmeyen hizli rota ekonomik kalkmadi")
	eq(sh.arrive_tick - sh.depart_tick, t.transit_eco, "geri dusulen kalkis ekonomik degil")
	stage_done("kurallar")


## Modulu ilk uygun hucreye koyar ve kurulmus sayar (testin konusu insaat degil).
func _place_built(sim: Sim, def_id: String) -> Sim.StationModule:
	for r in range(1, 8):
		for y in range(-r, r + 1):
			for x in range(-r, r + 1):
				if sim.place_error(x, y, def_id) == Sim.PlaceError.OK:
					sim.apply_action({ "type": "place", "x": x, "y": y, "module": def_id })
					sim.apply_action({ "type": "commit" })
					var m := sim.module_at(x, y)
					build_now(sim, m)
					return m
	return null
