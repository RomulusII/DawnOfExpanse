extends TestCase
## Kati urun alicisi (docs/11 F3): Safak'taki satis esikleri, fiyat egrisi,
## alicinin kendiliginden gelmesi, Gemi Limani'na yanasip yuklenmesi, odeme,
## pazarin toparlanmasi ve kayit.

const LIMIT := 2000


func expected_stages() -> Array[String]:
	return ["esik", "fiyat", "plan", "sefer", "liman", "egri", "kayit", "teslimat", "hedef", "enerji"]


func run() -> void:
	var db := ContentLoader.new().load_all()
	db.scenario.drag_factor_milli = 0
	_test_threshold(db)
	_test_price(db)
	_test_plan(db)
	_test_trip(db)
	_test_port(db)
	_test_curve(db)
	_test_save(db)
	_test_delivery(db)
	_test_goals()
	_test_energy()


## Safak: karbon ve metal deposu, istenirse Gemi Limani.
func _station(db: ContentDb, port := true) -> Sim:
	var sim := Sim.new(db)
	sim._spawn_built("carbon_silo", 10, 10)
	sim._spawn_built("metal_silo", 13, 10)
	if port:
		sim._spawn_built("ship_port", 16, 10)
	sim._recalc_station()
	return sim


func _run_until(sim: Sim, cond: Callable) -> int:
	var guard := 0
	while not cond.call() and guard < LIMIT:
		sim.step()
		guard += 1
	return guard


func _test_threshold(db: ContentDb) -> void:
	var sim := _station(db)
	sim.store["carbon"] = 100000
	eq(sim.sellable("carbon"), 0, "esiksiz kaynak satisa ayrildi")
	check(sim.apply_action({ "type": "set_sell", "resource": "carbon", "above": 40000 }), "satis esigi konamadi")
	eq(sim.sell_above("carbon"), 40000, "esik okunmuyor")
	eq(sim.sellable("carbon"), 60000, "esik ustu yanlis")
	check(not sim.apply_action({ "type": "set_sell", "resource": "water", "above": 0 }), "su satisa kondu")
	check(not sim.apply_action({ "type": "set_sell", "resource": "carbon", "above": -2 }), "gecersiz esik kabul edildi")
	check(not sim.apply_action({ "type": "set_sell", "station": 1, "resource": "carbon", "above": 0 }),
		"istasyonsuz asteroide esik kondu")
	check(sim.apply_action({ "type": "set_sell", "resource": "carbon", "above": -1 }), "esik kaldirilamadi")
	check(not sim.sell_rules.has("carbon"), "esik kalkmadi")
	stage_done("esik")


func _test_price(db: ContentDb) -> void:
	var sim := _station(db)
	var b := db.scenario.buyer
	eq(sim.price_permille("carbon"), 1000, "bos pazarda fiyat tam degil")
	# 1 kg karbon taban fiyattan (egri ihmal edilecek kadar kucuk).
	var one := sim.sale_value("carbon", 1000)
	check(one > 0 and one <= int(b.prices["carbon"]), "1 kg karbonun degeri taban fiyati asti")
	# Derinlik kadar satilmissa fiyat yariya iner.
	sim.market["carbon"] = int(b.depth["carbon"]) * 1000
	eq(sim.price_permille("carbon"), 500, "derinlikte fiyat yari degil")
	# Cok satmak birim fiyati dusurur.
	sim.market.clear()
	var small := sim.sale_value("carbon", 10000)
	var big := sim.sale_value("carbon", 1000000)
	check(big * 10000 < small * 1000000, "buyuk parti birim fiyati dusurmedi")
	stage_done("fiyat")


func _test_plan(db: ContentDb) -> void:
	var sim := _station(db)
	var b := db.scenario.buyer
	sim.store["carbon"] = 300000
	sim.store["nickel"] = 200000
	sim.store["pgm"] = 2000
	for rid in ["carbon", "nickel", "pgm"]:
		sim.apply_action({ "type": "set_sell", "resource": rid, "above": 0 })
	var plan := sim.buyer_plan()
	# En degerli urun once: PGM tamami girer.
	eq(int(plan.get("pgm", 0)), 2000, "PGM partiye tam girmedi")
	eq(int(plan.get("carbon", 0)), 300000, "yer varken karbon tam girmedi")
	eq(int(plan.get("nickel", 0)), 200000, "yer varken nikel tam girmedi")
	# Kucuk gemi: en degerliden baslar, dolunca keser.
	var cap := b.capacity
	b.capacity = 100
	plan = sim.buyer_plan()
	b.capacity = cap
	eq(int(plan.get("pgm", 0)), 2000, "kucuk gemide PGM once girmedi")
	var used := 0
	for rid in plan.keys():
		var r := db.get_resource(rid)
		used += Fixed.div_ceil(int(plan[rid]) * r.payload, r.scale)
	check(used <= 100, "parti gemi kapasitesini asti")
	check(used >= 99, "gemi dolmadan parti kesildi")
	# Esik altina inilmez.
	sim.apply_action({ "type": "set_sell", "resource": "carbon", "above": 290000 })
	check(int(sim.buyer_plan().get("carbon", 0)) <= 10000, "esik altindaki karbon satisa girdi")
	stage_done("plan")


func _test_trip(db: ContentDb) -> void:
	var sim := _station(db)
	var b := db.scenario.buyer
	sim.store["carbon"] = 100000
	# Deger esigin altindayken alici kendiliginden gelmez.
	sim.apply_action({ "type": "set_sell", "resource": "carbon", "above": 99000 })
	sim.run_ticks(5)
	eq(sim.buyer_state, Sim.BuyerState.NONE, "az mal icin alici geldi")
	# Elle cagrilabilir.
	eq(sim.buyer_blocker(), "", "alici cagrilamiyor")
	sim.apply_action({ "type": "set_sell", "resource": "carbon", "above": 0 })
	sim.store["carbon"] = 300000
	sim.step()
	eq(sim.buyer_state, Sim.BuyerState.TRANSIT, "deger yetince alici yola cikmadi")
	check(not sim.apply_action({ "type": "call_buyer" }), "yoldaki alici yeniden cagrildi")
	_run_until(sim, func() -> bool: return sim.buyer_state == Sim.BuyerState.LOADING)
	eq(sim.buyer_state, Sim.BuyerState.LOADING, "alici limana yanasip yuklenmedi")
	check(sim.buyer_port != 0 and sim._occupied_berths().has(sim.buyer_port), "alici limani tutmuyor")
	var credits_before := sim.credits
	var carbon_before := sim.amount_of("carbon")
	var expect := sim.plan_value(sim.buyer_plan())
	_run_until(sim, func() -> bool: return sim.buyer_state == Sim.BuyerState.NONE)
	eq(sim.buyer_state, Sim.BuyerState.NONE, "alici ayrilmadi")
	var sold := carbon_before - sim.amount_of("carbon")
	eq(sold, mini(carbon_before, b.capacity * 1000), "alici esik ustunu almadi")
	eq(int(sim.buyer_last.get("credits", 0)), expect, "odeme plan degerinden farkli")
	check(sim.credits >= credits_before + expect - 100000, "odeme bakiyeye gecmedi")
	eq(int(sim.ledger_totals(1).get("sale:carbon", 0)), expect, "satis deftere yazilmadi")
	check(int(sim.market.get("carbon", 0)) > 0, "satis pazar havuzuna yazilmadi")
	stage_done("sefer")


func _test_port(db: ContentDb) -> void:
	# Limansiz Safak'ta alici gelmez.
	var bare := _station(db, false)
	bare.store["carbon"] = 300000
	bare.apply_action({ "type": "set_sell", "resource": "carbon", "above": 0 })
	bare.run_ticks(5)
	eq(bare.buyer_state, Sim.BuyerState.NONE, "limansiz istasyona alici geldi")
	eq(bare.buyer_blocker(), "port", "limansizlik engel olarak gorunmuyor")
	# Liman doluysa alici bekler. Limani Safak'ta calisan is gemisi tutar: isi
	# olmayan tanker limani birakip park eder.
	var sim := _station(db)
	sim.store["carbon"] = 300000
	var port: Sim.StationModule = null
	for m in sim.modules:
		if m.def_id == "ship_port":
			port = m
	var sh := Sim.Ship.new()
	sh.id = sim._next_ship_id
	sim._next_ship_id += 1
	sh.design = db.get_ship("work_ship").design.duplicate(true)
	sh.def_id = sim.ship_def(sh).id
	sh.state = Sim.ShipState.BERTHED
	sh.berth = port.id
	sh.phase = Sim.ShipPhase.READY
	sim.ships.append(sh)
	sim.apply_action({ "type": "call_buyer" })
	check(sim.buyer_state == Sim.BuyerState.NONE, "esiksiz stok icin alici cagrildi")
	sim.apply_action({ "type": "set_sell", "resource": "carbon", "above": 0 })
	sim.run_ticks(db.scenario.buyer.transit_ticks + 5)
	eq(sim.buyer_state, Sim.BuyerState.WAITING, "dolu limanda alici beklemiyor")
	sh.state = Sim.ShipState.WAITING
	sh.berth = 0
	sim.run_ticks(2)
	eq(sim.buyer_state, Sim.BuyerState.DOCKING, "liman bosalinca alici yanasmadi")
	stage_done("liman")


func _test_curve(db: ContentDb) -> void:
	var sim := _station(db)
	var depth := int(db.scenario.buyer.depth["carbon"]) * 1000
	sim.market["carbon"] = depth
	var low := sim.price_permille("carbon")
	sim.run_ticks(Fixed.TICKS_PER_HOUR * 24)
	var later := sim.price_permille("carbon")
	check(later > low, "fiyat zamanla toparlanmadi")
	check(int(sim.market.get("carbon", 0)) < depth * 6 / 10, "havuz bir gunde yeterince erimedi")
	stage_done("egri")


func _test_save(db: ContentDb) -> void:
	var sim := _station(db)
	sim.store["carbon"] = 300000
	sim.apply_action({ "type": "set_sell", "resource": "carbon", "above": 1000 })
	sim.market["nickel"] = 5000
	sim.step()
	_run_until(sim, func() -> bool: return sim.buyer_state == Sim.BuyerState.LOADING)
	var copy := Sim.from_dict(db, sim.to_dict())
	eq(copy.sell_rules, sim.sell_rules, "esikler kayittan donmedi")
	eq(copy.market, sim.market, "pazar kayittan donmedi")
	eq(copy.buyer_state, sim.buyer_state, "alici durumu kayittan donmedi")
	eq(copy.buyer_port, sim.buyer_port, "alici limani kayittan donmedi")
	eq(copy.buyer_tick, sim.buyer_tick, "alici zamani kayittan donmedi")
	_run_until(sim, func() -> bool: return sim.buyer_state == Sim.BuyerState.NONE)
	_run_until(copy, func() -> bool: return copy.buyer_state == Sim.BuyerState.NONE)
	eq(copy.buyer_last, sim.buyer_last, "kayittan devam eden satis farkli")
	eq(copy.fingerprint(), sim.fingerprint(), "kayittan devam eden oyun ayristi")
	stage_done("kayit")


## Dunya'ya teslimat sayaci (docs/05 karar 8): alicinin goturdugu miktar son 12
## ayin kayan penceresinde sayilir.
func _test_delivery(db: ContentDb) -> void:
	var sim := _station(db)
	eq(sim.goal_ids(), ["pgm", "nickel", "energy"] as Array[String], "hedefler veri sirasinda degil")
	eq(sim.goal_target("pgm"), 400000 * 1000, "PGM hedefi 400 t degil")
	eq(sim.goal_target("nickel"), 3000000000 * 1000, "nikel hedefi 3 Mt degil")
	eq(sim.goal_target("energy"), 20000 * 1000, "enerji hedefi 20.000 GW degil")
	eq(sim.goal_value("nickel"), 0, "satissiz teslimat var")
	eq(sim.won_tick(), -1, "satissiz zafer")
	sim.store["nickel"] = 100000
	sim.apply_action({ "type": "set_sell", "resource": "nickel", "above": 0 })
	sim.step()
	_run_until(sim, func() -> bool: return not sim.buyer_last.is_empty())
	var sold := int((sim.buyer_last.get("items", {}) as Dictionary).get("nickel", 0))
	eq(sold, 100000, "nikel satilmadi")
	eq(sim.delivered_year("nickel"), sold, "satis teslimata yazilmadi")
	eq(int(sim.delivered_total.get("nickel", 0)), sold, "toplam teslimat yazilmadi")
	eq(sim.goal_value("nickel"), sold, "hedefin olcusu teslimat degil")
	eq(sim.goal_permille("nickel"), 0, "100 kg nikel 3 Mt hedefte gorunuyor")
	eq(sim.goal_met_tick("nickel"), -1, "hedefe erken ulasildi")
	# Pencere 12 ay: alti ay sonra hepsi sayilir, 12. ayin icinde erir, 13. ayda biter.
	var p := Sim.DELIVERY_PERIOD
	eq(p * Sim.DELIVERY_MONTHS, 365 * Fixed.TICKS_PER_DAY, "12 ay bir yil etmiyor")
	var m0 := sim.tick / p
	sim.tick = (m0 + 6) * p + 100
	eq(sim.delivered_year("nickel"), sold, "alti ay sonra teslimat dustu")
	sim.tick = (m0 + 12) * p
	eq(sim.delivered_year("nickel"), sold, "12. ayin basinda teslimat dustu")
	sim.tick = (m0 + 12) * p + p / 2
	eq(sim.delivered_year("nickel"), sold / 2, "12. ayin ortasinda yarisi kalmadi")
	sim.tick = (m0 + 13) * p
	eq(sim.delivered_year("nickel"), 0, "13 ay onceki satis hala sayiliyor")
	# Yeni satis kutulari kaydirir; toplam oyun boyunca birikir.
	sim._note_delivery("nickel", 500)
	eq(sim.delivered_year("nickel"), 500, "yeni satis sayilmadi")
	eq(int(sim.delivered_total["nickel"]), sold + 500, "toplam teslimat birikmedi")
	eq((sim.delivered["nickel"] as Array).size(), Sim.DELIVERY_MONTHS + 1, "ay kutusu sayisi")
	# Kayit: sayac ve pencere birebir doner.
	var copy := Sim.from_dict(db, JSON.parse_string(JSON.stringify(sim.to_dict())))
	eq(copy.delivered, sim.delivered, "teslimat kutulari kayittan donmedi")
	eq(copy.delivered_month, sim.delivered_month, "teslimat ayi kayittan donmedi")
	eq(copy.delivered_total, sim.delivered_total, "toplam teslimat kayittan donmedi")
	eq(copy.delivered_year("nickel"), 500, "yuklenen oyunda 12 aylik teslimat farkli")
	stage_done("teslimat")


## Hedefler (docs/05 karar 7): teslimat hedefe varinca ulasilir ve ulasilmis
## kalir; hepsi dolunca zafer, skor son hedefin tick'idir.
func _test_goals() -> void:
	var db := ContentLoader.new().load_all()
	db.scenario.drag_factor_milli = 0
	db.scenario.goal_delivery = { "pgm": 500, "nickel": 1000 }
	db.scenario.goal_energy_gw = 0
	var sim := _station(db)
	eq(sim.goal_ids(), ["pgm", "nickel"] as Array[String], "enerji hedefi yokken listede")
	# Yalniz nikel: bir hedef dolar, zafer yok.
	sim.store["nickel"] = 50000
	sim.apply_action({ "type": "set_sell", "resource": "nickel", "above": 0 })
	sim.step()
	_run_until(sim, func() -> bool: return not sim.buyer_last.is_empty())
	var first := int(sim.buyer_last.get("tick", -1))
	eq(sim.goal_met_tick("nickel"), first, "nikel hedefine satis aninda ulasilmadi")
	eq(sim.goal_permille("nickel"), 1000, "dolan hedef binde 1000 degil")
	eq(sim.goal_met_tick("pgm"), -1, "satilmayan PGM hedefi doldu")
	eq(sim.won_tick(), -1, "tek hedefle zafer")
	# PGM de dolunca zafer; skor son hedefin tick'i.
	sim.buyer_last = {}
	sim.store["pgm"] = 1000
	sim.apply_action({ "type": "set_sell", "resource": "pgm", "above": 0 })
	_run_until(sim, func() -> bool: return not sim.buyer_last.is_empty())
	var second := int(sim.buyer_last.get("tick", -1))
	check(second > first, "ikinci satis ilkinden sonra degil")
	eq(sim.goal_met_tick("pgm"), second, "PGM hedefine ulasilmadi")
	eq(sim.won_tick(), second, "zafer son hedefin aninda degil")
	# Ulasilan hedef kalicidir: teslimat pencereden cikinca da.
	sim.tick += 14 * Sim.DELIVERY_PERIOD
	eq(sim.goal_value("nickel"), 0, "14 ay sonra teslimat sayiliyor")
	eq(sim.goal_met_tick("nickel"), first, "ulasilan hedef geri alindi")
	eq(sim.won_tick(), second, "zafer geri alindi")
	var copy := Sim.from_dict(db, JSON.parse_string(JSON.stringify(sim.to_dict())))
	eq(copy.goals_met, sim.goals_met, "ulasilan hedefler kayittan donmedi")
	eq(copy.won_tick(), second, "zafer kayittan donmedi")
	# Enerji hedefi varken teslimat tek basina zafer getirmez.
	db.scenario.goal_energy_gw = 5
	eq(sim.won_tick(), -1, "enerji hedefi dolmadan zafer")
	stage_done("hedef")


## Gunes ve radyatoru yeten bir Safak; bir uydu hatti ve bes cevrimlik bilesen.
func _energy_base(db: ContentDb) -> Sim:
	var sim := Sim.new(db)
	var x := 0
	for id in ["solar", "solar", "solar", "solar", "solar", "solar", "radiator", "radiator", "radiator",
			"battery", "battery", "sps_yard"]:
		sim._spawn_built(id, 1000 + x, 0)
		x += 20
	sim._recalc_station()
	sim.store["struct"] = 60
	sim.store["mech"] = 30
	sim.store["elec"] = 20
	return sim


## Gunes uydusu (docs/05 adim 4): hat bilesenleri tuketir, GEO'ya guc ekler; guc
## gun basinda gelir getirir ve enerji hedefine sayilir.
func _test_energy() -> void:
	var db := ContentLoader.new().load_all()
	db.scenario.drag_factor_milli = 0
	var d := db.get_module("sps_yard")
	check(d != null and d.process.launch_mw == 1, "uydu hatti yok ya da guc vermiyor")
	eq(d.requires_research, "enj_sps", "uydu hattini bilim acmiyor")
	eq(d.process.inputs, { "struct": 6, "mech": 3, "elec": 2 }, "uydu yalniz uc mamulden yapilmiyor")
	eq(db.get_module("sps_yard_4").process.launch_mw, 1000, "Devasa hat 1000 MW/cevrim degil")
	var sim := _energy_base(db)
	eq(sim.geo_mw_per_day(), 12, "bir hat gunde 12 MW degil")
	eq(sim.energy_income_per_day(), 0, "uydusuz gelir var")
	sim.run_ticks(600)
	eq(sim.geo_mw, 5, "bes cevrimde 5 MW GEO'ya gitmedi")
	eq(sim.amount_of("struct"), 30, "hat yapi elemani tuketmedi")
	eq(sim.amount_of("elec"), 10, "hat elektronik tuketmedi")
	# Bilesen bitince durur; uydu yerinde kalir.
	sim.run_ticks(1200)
	eq(sim.geo_mw, 10, "bilesen bitince guc 10 MW'ta kalmadi")
	eq(sim.amount_of("struct") + sim.amount_of("mech") + sim.amount_of("elec"), 0, "bilesen artti")
	# Gun basinda gelir: o andaki guc x fiyat.
	eq(sim.energy_price(), 59, "10 MW'ta fiyat 59 degil")
	eq(int(sim.ledger_totals(1).get("sale:energy", 0)), 590, "enerji geliri deftere yazilmadi")
	# Adim boyu yalniz hizdir: dakika dakika ayni sonuc.
	var slow := _energy_base(db)
	for _i in 1800:
		slow.run_ticks(1)
	eq(slow.geo_mw, sim.geo_mw, "dakika dakika kosuda guc farkli")
	eq(slow.fingerprint(), sim.fingerprint(), "dakika dakika kosu ayristi")
	# Fiyat guc buyudukce duser, tabanin altina inmez; gelir hep artar.
	eq(sim.energy_price(0), 60, "ilk MW'in fiyati 60 degil")
	eq(sim.energy_price(2000), 33, "half_mw'ta farkin yarisi kalmadi")
	eq(sim.energy_price(20000000), 6, "fiyat tabana inmedi")
	var last := 0
	for mw in [1, 100, 2000, 20000, 2000000, 20000000]:
		var income: int = mw * sim.energy_price(mw)
		check(income > last, "guc artinca gelir artmadi: %d MW" % mw)
		last = income
	# Kayit: guc ve kesri birebir doner.
	var half := _energy_base(db)
	half.run_ticks(301)
	var copy := Sim.from_dict(db, JSON.parse_string(JSON.stringify(half.to_dict())))
	eq(copy.geo_mw, half.geo_mw, "GEO gucu kayittan donmedi")
	half.run_ticks(1500)
	copy.run_ticks(1500)
	eq(copy.geo_mw, 10, "kayittan devam eden hat 10 MW'a varmadi")
	eq(copy.fingerprint(), half.fingerprint(), "kayittan devam eden oyun ayristi")
	# Enerji hedefi: gun basinda bakilir, ulasilinca kalir.
	db.scenario.goal_delivery = {}
	db.scenario.goal_order.clear()
	db.scenario.goal_energy_gw = 1
	eq(sim.goal_ids(), ["energy"] as Array[String], "tek hedef enerji degil")
	eq(sim.goal_value("energy"), 10, "hedefin olcusu GEO gucu degil")
	eq(sim.goal_permille("energy"), 10, "10 MW, 1 GW hedefin binde 10'u degil")
	sim.geo_mw = 999
	sim.run_ticks(Fixed.TICKS_PER_DAY)
	eq(sim.won_tick(), -1, "999 MW ile 1 GW hedefine ulasildi")
	sim.geo_mw = 1000
	sim.run_ticks(Fixed.TICKS_PER_DAY)
	var day := sim.tick / Fixed.TICKS_PER_DAY * Fixed.TICKS_PER_DAY
	eq(sim.goal_met_tick("energy"), day, "enerji hedefine gun basinda ulasilmadi")
	eq(sim.won_tick(), day, "enerji hedefiyle zafer gelmedi")
	stage_done("enerji")
