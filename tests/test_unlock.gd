extends TestCase
## Kilitler (docs/13): baslangicta yalnizca su -> elektroliz -> yakit zinciri
## acik; kizak, montaj tezgahi ve romorkor Dunya'dan gemi insa lisansiyla;
## asteroit modulleri ilk asteroit istasyonuyla; rafineri bir kazici kurulunca.
## Kilometre taslari kalicidir. Arayuz "tek adim uzaktakileri" soluk gosterir.


func expected_stages() -> Array[String]:
	return ["baslangic", "zincir", "lisans", "tek_adim", "kalici", "gemiler", "kayit"]


func run() -> void:
	var db := ContentLoader.new().load_all()
	_test_start(db)
	_test_chain(db)
	_test_license(db)
	_test_near(db)
	_test_permanent(db)
	_test_ships(db)
	_test_save(db)


func _test_start(db: ContentDb) -> void:
	var sim := Sim.new(db)
	for mid in ["truss", "warehouse", "solar", "battery", "radiator", "tank_water", "tank_gas",
			"tank_cryo", "electrolyzer", "propellant_plant", "o2_vent", "o2_transfer", "thruster",
			"fuel_depot", "robot_station", "habitat"]:
		check(sim.module_unlocked(mid), "%s baslangicta kilitli" % mid)
	for mid in ["slipway", "assembler", "tug", "regolith_digger", "refinery", "methane_plant",
			"carbon_silo", "methalox_tank", "composite_shop", "carbon_export", "tank_water_large",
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
	check(sim.unlock_near("mining_core"), "kizak acilinca asteroit koku yakin degil")
	sim.ever_built["mining_core"] = true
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
	check(sim.ship_unlocked("core_ship") and sim.module_unlocked("mining_core"),
		"sokulen kizakla kilit geri kapandi")
	stage_done("kalici")


func _test_ships(db: ContentDb) -> void:
	var sim := Sim.new(db)
	check(not sim.ship_unlocked("tanker"), "asteroit istasyonu olmadan tanker acik")
	check(not sim.ship_unlocked("methane_tanker"), "metan unitesi olmadan metan tankeri acik")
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
