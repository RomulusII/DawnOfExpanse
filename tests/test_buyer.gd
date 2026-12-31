extends TestCase
## Kati urun alicisi (docs/11 F3): Safak'taki satis esikleri, fiyat egrisi,
## alicinin kendiliginden gelmesi, Gemi Limani'na yanasip yuklenmesi, odeme,
## pazarin toparlanmasi ve kayit.

const LIMIT := 2000


func expected_stages() -> Array[String]:
	return ["esik", "fiyat", "plan", "sefer", "liman", "egri", "kayit"]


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
