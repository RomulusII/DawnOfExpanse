extends TestCase
## Kilitler (docs/13): baslangicta yalnizca su -> elektroliz -> yakit zinciri
## acik; kizak, montaj tezgahi ve romorkor Dunya'dan gemi insa lisansiyla;
## asteroit modulleri ilk asteroit istasyonuyla; rafineri bir kazici kurulunca.
## Kilometre taslari kalicidir. Arayuz "tek adim uzaktakileri" soluk gosterir.


func expected_stages() -> Array[String]:
	return ["baslangic", "zincir", "lisans", "tek_adim", "kalici", "gemiler", "kayit", "hizli_kurulum", "govde_payi"]


func run() -> void:
	var db := ContentLoader.new().load_all()
	_test_start(db)
	_test_chain(db)
	_test_license(db)
	_test_near(db)
	_test_permanent(db)
	_test_ships(db)
	_test_save(db)
	_test_quick_build()
	_test_hull_room()


## Tasarim ekranina girmeden kurulum: her modul kurallara uyan bir yere (gerekirse
## omurgayla) konur, dogrudan malzeme kuyruguna girer; laboratuvarlar ARGE
## cekirdegine bitisir; liman gemi alani bos bir uca konur; deterministik.
func _test_quick_build() -> void:
	var db := ContentLoader.new().load_all()
	for mid in db.module_order:
		var d := db.get_module(mid)
		d.requires_license = ""
		d.requires_research = ""
		d.requires_anywhere = ""
	var a := Sim.new(db)
	var b := Sim.new(db)
	var order: Array[String] = []
	for mid in db.module_order:
		if db.get_module(mid).tier > 1:
			continue  # boy basamaklari test_sizes'ta (alanlari izgarayi doldurur)
		if a.quick_block(mid) == Sim.PlaceError.OK or db.get_module(mid).requires_module != "":
			order.append(mid)
	# ARGE (cekirdek + laboratuvarlar) sirada once: yer ihtiyaci en secici. Sona kalinca govde her yandan gemi yollariyla cevrili
	# olabilir; sonuc listedeki modul sayisina gore sansa kalir.
	var first: Array[String] = []
	for mid in order:
		var d := db.get_module(mid)
		if d.rd_core or not d.rd_addon.is_empty():
			first.append(mid)
	for mid in first:
		order.erase(mid)
	var rest := order.duplicate()
	order = first
	order.append_array(rest)
	# Her biri iki kez: ayni turler yan yana toplanmali.
	for round in 2:
		for mid in order:
			var n := a.modules.size()
			var block := a.quick_block(mid)
			var ok := a.apply_action({ "type": "quick_build", "module": mid })
			b.apply_action({ "type": "quick_build", "module": mid })
			if block != Sim.PlaceError.OK:
				check(not ok, "%s engelliyken kuruldu" % mid)
				continue
			check(ok, "%s hizli kurulamadi (tur %d)" % [mid, round])
			if ok:
				var m: Sim.StationModule = a.modules[a.modules.size() - 1]
				eq(m.def_id, mid, "son eklenen %s degil" % mid)
				check(a.modules.size() - n <= 3, "%s icin ikiden cok omurga" % mid)
				for i in range(n, a.modules.size()):
					eq((a.modules[i] as Sim.StationModule).state, Sim.ModuleState.AWAITING, "%s kuyruga girmedi" % mid)
				var md := db.get_module(mid)
				if md.port_area > 0:
					# Liman kuruldugu anda ucta: tek komsu, gemi alaninda govdenin azi.
					eq(a.neighbors_of(m.x, m.y).size(), 1, "liman ucta degil")
					var pr := a.port_rect(m.x, m.y, md)
					var inside := 0
					for o in a.modules:
						if Sim._rect_has(pr, o.x, o.y):
							inside += 1
					check(inside * 2 <= a.modules.size(), "liman govdenin ortasinda: alaninda %d/%d modul" % [inside, a.modules.size()])
	# Buyume payi: iki turdan sonra govde hala buyuyebilmeli; basincli
	# moduller bir tur daha omurgasiz ya da az omurgayla kurulabilmeli.
	gte(a.pressure_growth(), Sim.GROWTH_MIN, "basincli govdenin buyume payi tukendi")
	for mid in order:
		var md := db.get_module(mid)
		if not md.pressurized or md.max_instances >= 0 or a.quick_block(mid) != Sim.PlaceError.OK:
			continue
		var n := a.modules.size()
		var ok := a.apply_action({ "type": "quick_build", "module": mid })
		b.apply_action({ "type": "quick_build", "module": mid })
		check(ok, "%s ucuncu turda kurulamadi: govde sikisti" % mid)
		if ok:
			var m: Sim.StationModule = a.modules[a.modules.size() - 1]
			var hull := false
			for nid in a.neighbors_of(m.x, m.y):
				if db.get_module(a.get_module(nid).def_id).pressurized:
					hull = true
			check(hull, "%s govdeye bitismiyor" % mid)
			check(a.modules.size() - n <= 3, "%s icin ikiden cok omurga (tur 3)" % mid)
	eq(a.modules.size(), b.modules.size(), "hizli kurulum deterministik degil")
	for i in mini(a.modules.size(), b.modules.size()):
		var ma: Sim.StationModule = a.modules[i]
		var mb: Sim.StationModule = b.modules[i]
		check(ma.def_id == mb.def_id and ma.x == mb.x and ma.y == mb.y, "hizli kurulum farkli yere koydu")
	var core: Sim.StationModule = null
	for m in a.modules:
		if db.get_module(m.def_id).rd_core:
			core = m
			break
	# Cekirdegin dort yani laboratuvarlara kalir (dortten fazlasi bitisemez).
	var labs_touch := 0
	var labs := 0
	for m in a.modules:
		var d := db.get_module(m.def_id)
		if not d.rd_addon.is_empty() and core != null:
			labs += 1
			if absi(m.x - core.x) + absi(m.y - core.y) == 1:
				labs_touch += 1
	check(core == null or labs_touch >= mini(labs, 3), "laboratuvarlar ARGE cekirdegine bitismiyor: %d/%d" % [labs_touch, labs])
	stage_done("hizli_kurulum")


func _test_start(db: ContentDb) -> void:
	var sim := Sim.new(db)
	for mid in ["truss", "warehouse", "solar", "battery", "radiator", "tank_water", "tank_gas",
			"tank_cryo", "electrolyzer", "propellant_plant", "o2_vent", "o2_transfer", "thruster",
			"fuel_depot", "robot_station", "habitat"]:
		check(sim.module_unlocked(mid), "%s baslangicta kilitli" % mid)
	for mid in ["slipway", "assembler", "tug", "regolith_digger", "refinery", "methane_plant",
			"carbon_silo", "methalox_tank", "composite_shop",
			"shelter", "regolith_silo"]:
		check(not sim.module_unlocked(mid), "%s baslangicta acik" % mid)
	sim.apply_action({ "type": "place", "x": 1, "y": 0, "module": "truss" })
	eq(sim.place_error(2, 0, "slipway"), Sim.PlaceError.LOCKED, "kilitli kizak konabildi")
	eq(sim.place_error(1, 1, "refinery"), Sim.PlaceError.LOCKED, "kilitli rafineri konabildi")
	eq(sim.place_error(1, 1, "electrolyzer"), Sim.PlaceError.OK, "elektrolizor konamadi")
	stage_done("baslangic")


## Her kilit zinciri sonlu ve sonunda bir lisansa ya da kosulsuz bir module
## varir (dongu yok).
func _test_chain(db: ContentDb) -> void:
	for mid in db.module_order:
		var seen := {}
		var cur: String = mid
		while cur != "" and not seen.has(cur):
			seen[cur] = true
			cur = db.get_module(cur).requires_anywhere
		eq(cur, "", "%s kilit zincirinde dongu var" % mid)
	stage_done("zincir")


func _test_license(db: ContentDb) -> void:
	var sim := Sim.new(db)
	var lic := db.get_license("shipbuilding")
	check(lic != null and lic.credits > 0, "gemi insa lisansi tanimli degil")
	if lic == null:
		return
	check(not sim.apply_action({ "type": "buy_license", "license": "yok" }), "tanimsiz lisans alindi")
	var credits := sim.credits
	sim.credits = lic.credits - 1 - db.scenario.credit_limit
	check(not sim.apply_action({ "type": "buy_license", "license": "shipbuilding" }), "kredi yetmeden lisans alindi")
	sim.credits = credits
	check(sim.apply_action({ "type": "buy_license", "license": "shipbuilding" }), "lisans alinamadi")
	eq(sim.credits, credits - lic.credits, "lisans bedeli dusmedi")
	check(not sim.apply_action({ "type": "buy_license", "license": "shipbuilding" }), "lisans iki kez alindi")
	for mid in ["slipway", "assembler", "tug"]:
		check(sim.module_unlocked(mid), "lisans %s kilidini acmadi" % mid)
	check(not sim.module_unlocked("refinery"), "lisans rafineriyi acti")
	stage_done("lisans")


## Soluk/gizli ayrimi: yalnizca eksigi tek adim olan kilitliler "yakin".
func _test_near(db: ContentDb) -> void:
	var sim := Sim.new(db)
	check(sim.unlock_near("slipway"), "alinabilir lisansla acilan kizak yakin degil")
	check(not sim.unlock_near("electrolyzer"), "acik modul yakin sayildi")
	check(not sim.unlock_near("refinery"), "iki adim uzaktaki rafineri yakin sayildi")
	check(not sim.unlock_near("methane_plant"), "uc adim uzaktaki metan unitesi yakin sayildi")
	sim.apply_action({ "type": "buy_license", "license": "shipbuilding" })
	check(not sim.unlock_near("slipway"), "acilmis kizak hala yakin")
	check(sim.unlock_near("anchor"), "kizak acilinca asteroit koku yakin degil")
	sim.ever_built["anchor"] = true
	check(sim.unlock_near("regolith_digger") == false and sim.module_unlocked("regolith_digger"),
		"asteroit istasyonu kazici kilidini acmadi")
	check(sim.unlock_near("refinery"), "kazici acilinca rafineri yakin degil")
	check(not sim.unlock_near("methane_plant"), "rafinerisiz metan unitesi yakin sayildi")
	stage_done("tek_adim")


## Bir kez kurulan modul kilidi kalici acar: sokulse de geri kilitlenmez.
func _test_permanent(db: ContentDb) -> void:
	var sim := Sim.new(db)
	sim.apply_action({ "type": "buy_license", "license": "shipbuilding" })
	check(sim.apply_action({ "type": "place", "x": 1, "y": 0, "module": "truss" }), "omurga konamadi")
	check(sim.apply_action({ "type": "place", "x": 2, "y": 0, "module": "slipway" }), "kizak konamadi")
	check(sim.apply_action({ "type": "commit" }), "tasari onaylanamadi")
	check(not sim.ship_unlocked("core_ship"), "kurulmamis kizak cekirdek gemisini acti")
	var slip := sim.module_at(2, 0)
	slip.state = Sim.ModuleState.IDLE    # kurulum testi test_work'te; burada kilit
	sim.step()
	check(sim.ever_built.has("slipway"), "kurulan kizak kilometre tasi olarak yazilmadi")
	# Cekirdek gemisi ayrica yorungede Spektroskopi I ister (docs/14).
	check(not sim.ship_unlocked("core_ship"), "spektroskopisiz cekirdek gemisi acildi")
	sim.research["kes_spec_water"] = 1
	check(sim.ship_unlocked("core_ship"), "kurulu kizak cekirdek gemisini acmadi")
	check(sim.apply_action({ "type": "remove", "module": slip.id }), "kizak sokulemedi")
	sim.step()
	check(sim.ship_unlocked("core_ship") and sim.module_unlocked("anchor"),
		"sokulen kizakla kilit geri kapandi")
	stage_done("kalici")


func _test_ships(db: ContentDb) -> void:
	var sim := Sim.new(db)
	check(not sim.ship_unlocked("tanker"), "asteroit istasyonu olmadan tanker acik")
	check(not sim.variant_unlocked("tanker", "mk1", ["metan"]), "metan unitesi olmadan metan tankeri acik")
	check(sim.ship_unlocked("work_ship"), "is gemisi kilitli")
	var t: ContentDb.NeaTarget = db.nea_targets()[0]
	var o := Sim.new(db, t.id, sim)
	o.station_id = 1
	sim.outposts.append(o)
	sim.step()
	check(sim.ship_unlocked("tanker"), "asteroit istasyonu tankeri acmadi")
	check(o.module_unlocked("regolith_digger"), "asteroit istasyonu kaziciyi acmadi")
	stage_done("gemiler")


func _test_save(db: ContentDb) -> void:
	var sim := Sim.new(db)
	sim.apply_action({ "type": "buy_license", "license": "shipbuilding" })
	sim.ever_built["refinery"] = true
	var data: Variant = JSON.parse_string(JSON.stringify(sim.to_dict()))
	var loaded := Sim.from_dict(db, data)
	check(loaded != null, "kayit yuklenemedi")
	if loaded == null:
		return
	check(loaded.has_license("shipbuilding"), "lisans kayittan donmedi")
	check(loaded.module_unlocked("carbon_silo"), "kilometre tasi kayittan donmedi")
	eq(loaded.fingerprint(), sim.fingerprint(), "yuklenen durum farkli")
	stage_done("kayit")


## Oyuncu gibi karisik hizli kurulum (once enerji ve yakit, sonra yasam):
## basinczsiz moduller basincli govdenin cevresini kapatmamali; govdenin
## yanindaki bos hucrelerden en az biri disari acilmali.
func _test_hull_room() -> void:
	var db := ContentLoader.new().load_all()
	for mid in db.module_order:
		var d := db.get_module(mid)
		d.requires_license = ""
		d.requires_research = ""
		d.requires_anywhere = ""
	var a := Sim.new(db)
	var plan := ["solar", "solar", "battery", "radiator", "tank_water", "electrolyzer", "tank_gas",
		"propellant_plant", "tank_cryo", "solar", "solar", "radiator", "radiator", "robot_station",
		"battery", "electrolyzer", "propellant_plant", "tank_water", "tank_gas", "radiator", "radiator",
		"solar", "solar", "o2_vent", "warehouse", "solar_2", "radiator_2", "battery", "tank_cryo"]
	for mid in plan:
		check(a.apply_action({ "type": "quick_build", "module": mid }), "%s hizli kurulamadi" % mid)
	gte(a.pressure_growth(), Sim.GROWTH_MIN, "basincli govdenin cevresi kapandi")
	# Govde alani (Buyuk/Dev basincli moduller icin): basincsiz modul girmedi.
	var res := a.hull_reserve()
	check(not res.is_empty(), "govde alani yok")
	for m in a.modules:
		var md := db.get_module(m.def_id)
		if md.pressurized or not md.rd_addon.is_empty():
			continue
		for c in a.module_cells(m):
			check(not Sim._rect_has(res, c.x, c.y), "%s govde alanina girdi (%d,%d)" % [m.def_id, c.x, c.y])
	# Yasam birimleri art arda: her biri govdeye bitisir.
	for i in 4:
		check(a.apply_action({ "type": "quick_build", "module": "habitat" }), "%d. yasam birimi kurulamadi" % (i + 1))
	gte(a.pressure_growth(), Sim.GROWTH_MIN, "yasam birimlerinden sonra govde sikisti")
	var in_res := 0
	for m in a.modules:
		if m.def_id == "habitat" and Sim._rect_has(res, m.x, m.y):
			in_res += 1
	eq(in_res, 4, "yasam birimleri govde alanina kurulmadi")
	stage_done("govde_payi")
