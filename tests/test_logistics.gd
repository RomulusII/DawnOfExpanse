extends TestCase
## Lojistik (docs/11 §3): istasyon kurallari (en az / en cok), cok uslu tahsis
## (sirayla, isi olmayan atlanir), yuk yoksa Safak'ta bekleme, sabit manifesto,
## danisman (gereken tasima, "X gunde depo dolar", Uygula) ve kayit.

const LIMIT := 20000


func expected_stages() -> Array[String]:
	return ["kural", "plan", "yoldaki", "sira", "bekleme", "sefer", "manifesto", "danisman", "kayit", "eski_kayit", "ikmal_payi", "bilesen", "bilesen_ussu", "sinir", "sinir_safak", "otomatik_gemi"]


func run() -> void:
	var db := ContentLoader.new().load_all()
	db.scenario.drag_factor_milli = 0
	_test_rules(db)
	_test_plan(db)
	_test_incoming(db)
	_test_rotation(db)
	_test_wait(db)
	_test_trip(db)
	_test_manifest(db)
	_test_advisor(db)
	_test_save(db)
	_test_old_save(db)
	_test_refuel_keep(db)
	_test_components(db)
	_test_outpost_components(db)
	_test_outpost_fuel(db)
	_test_limits(db)
	_test_home_limits(db)
	_test_auto_haul(db)


## Asteroit istasyonu: bilesen kapsulu Safak'in deposundan gelir; Safak'ta
## yetmezse siparis bekler (comp_wait), gelince yola cikar.
func _test_outpost_components(db: ContentDb) -> void:
	var sim := _world(db)
	var o: Sim = sim.outposts[0]
	for rid in Sim.COMPONENTS:
		check(o.capacity_of(rid) > 0, "asteroitte %s deposu yok" % rid)
		o.store[rid] = 0
	o.store["struct"] = o.capacity_of("struct")
	eq(o.comp_supplier(), Sim.STATION_SUPPLY, "asteroit kaynagi Safak degil")
	check(not sim.apply_action({ "type": "auto_comp", "station": o.station_id, "mode": "sell", "on": true }),
		"asteroitte otomatik satis acildi")
	check(sim.apply_action({ "type": "auto_comp", "station": o.station_id, "mode": "buy", "on": true }),
		"asteroitte otomatik alis acilmadi")
	check(sim.apply_action({ "type": "comp_limit", "station": o.station_id, "buy": 5, "sell": o.comp_sell_pct }),
		"asteroit siniri konamadi")
	var want: Dictionary = o.comp_order_plan().get("items", {})
	check(not want.has("struct") and int(want.get("elec", 0)) > 0, "asteroit plani: %s" % str(want))
	# Kucuk bir eksik (Safak'in baslangic deposu kucuk): mekanizma 10, elektronik 15.
	o.store["mech"] = o.capacity_of("mech") - 10
	o.store["elec"] = o.capacity_of("elec") - 15
	check(sim.apply_action({ "type": "comp_limit", "station": o.station_id, "buy": 95,
		"sell": 100 }), "asteroit siniri yukseltilemedi")
	# Safak'ta yok: bekler, uyari doludur, kredi ve stok degismez.
	for rid in Sim.COMPONENTS:
		sim.store[rid] = 0
	var credits := sim.credits
	sim.step()
	eq(o.orders.size(), 0, "Safak bosken kapsul yola cikti")
	check(not o.comp_wait.is_empty(), "bekleme uyarisi yok")
	# Safak'ta yetecek kadar: stoktan duser, kapsul yola cikar, kredi istemez.
	for rid in Sim.COMPONENTS:
		sim.store[rid] = mini(sim.capacity_of(rid), 500)
	var before := {}
	for rid in Sim.COMPONENTS:
		before[rid] = sim.amount_of(rid)
	sim.step()
	eq(o.orders.size(), 1, "Safak doluyken kapsul cikmadi")
	check(o.comp_wait.is_empty(), "uyari kalkmadi")
	if o.orders.is_empty():
		return
	var cap: Sim.Order = o.orders[0]
	eq(cap.supplier_id, Sim.STATION_SUPPLY, "kapsulun kaynagi")
	for rid in cap.items.keys():
		check(sim.amount_of(rid) <= int(before[rid]) - int(cap.items[rid]) + 0, "%s Safak'tan dusmedi" % rid)
	check(sim.credits >= credits - 1000000, "kapsul kredi harcadi")
	sim.step()
	eq(o.orders.size(), 1, "yoldaki sayilmadi, ikinci kapsul")
	# Varis: asteroitin deposuna iner.
	var elec := o.amount_of("elec")
	_run_until(sim, func() -> bool: return o.orders.is_empty())
	check(o.amount_of("elec") > elec, "kapsul asteroite inmedi")
	# Malzeme bekleyen modul: stok alis sinirinin ustunde olsa da eksik icin
	# kapsul gelir; Capa'nin agzini gemi tutsa da kapsul baglanir.
	for rid in Sim.COMPONENTS:
		o.store[rid] = o.capacity_of(rid) / 2
		sim.store[rid] = sim.capacity_of(rid)
	check(sim.apply_action({ "type": "comp_limit", "station": o.station_id, "buy": 1, "sell": o.comp_sell_pct }),
		"alis siniri dusurulemedi")
	var spot := o.quick_spot("tank_water")
	check(not spot.is_empty() and sim.apply_action({ "type": "quick_build", "station": o.station_id,
		"module": "tank_water" }), "bekleyen modul kurulamadi")
	var bill := o.pending_bill()
	for rid in Sim.COMPONENTS:
		o.store[rid] = mini(o.store[rid], maxi(int(bill.get(rid, 0)) - 1, 0))
	_run_until(sim, func() -> bool: return o.awaiting_count() == 0)
	eq(o.awaiting_count(), 0, "eksik bilesen icin kapsul gelmedi, modul bekliyor")
	# Kayit.
	var loaded := Sim.from_dict(db, JSON.parse_string(JSON.stringify(sim.to_dict())))
	check(loaded != null and (loaded.outposts[0] as Sim).auto_comp_buy and (loaded.outposts[0] as Sim).comp_buy_pct == o.comp_buy_pct,
		"asteroit bilesen ayarlari kayittan donmedi")
	stage_done("bilesen_ussu")


## Asteroit istasyonunun yakiti: %90'in altinda Safak'tan kapsulle gelir;
## Safak'ta yoksa bekler (fluid_wait).
func _test_outpost_fuel(db: ContentDb) -> void:
	var sim := _world(db)
	var o: Sim = sim.outposts[0]
	var fuel := "propellant"
	var cap := o.capacity_of(fuel)
	check(cap >= 500000, "asteroitte yakit deposu kucuk: %d" % cap)
	check(o.fluid_auto_buy(fuel) and o.fluid_buy_pct(fuel) == 50, "asteroit yakit varsayilani %50 oto alis degil")
	check(not o.fluid_auto_sell(fuel), "asteroitte yakit satisi acik")
	check(not sim.apply_action({ "type": "auto_fluid", "station": o.station_id, "resource": fuel, "mode": "sell", "on": true }),
		"asteroitte yakit satisi acildi")
	o.store[fuel] = 0
	o.orders.clear()
	sim.store[fuel] = 0
	sim.step()
	eq(o.incoming_of(fuel), 0, "Safak bosken yakit kapsulu cikti")
	check(o.fluid_wait.has(fuel), "yakit bekleme uyarisi yok")
	var copy := Sim.from_dict(db, JSON.parse_string(JSON.stringify(sim.to_dict())))
	check(copy != null and (copy.outposts[0] as Sim).fluid_wait.has(fuel), "yakit beklemesi kayittan donmedi")
	# Safak'in kendi deposu kucuk: kriyo tank kurulur, doldurulur.
	sim._spawn_built("tank_cryo", 20, 20)
	sim._recalc_station()
	sim.store[fuel] = sim.capacity_of(fuel)
	var before := sim.amount_of(fuel)
	sim.step()
	check(o.incoming_of(fuel) > 0, "yakit kapsulu cikmadi")
	check(not o.fluid_wait.has(fuel), "kapsul cikti ama uyari kalkmadi")
	eq(before - sim.amount_of(fuel), o.incoming_of(fuel), "Safak'tan dusen yakit kapsuldekine esit degil")
	check(sim.amount_of(fuel) >= sim.capacity_of(fuel) * Sim.REFUEL_KEEP_PERMILLE / 1000, "Safak ikmal payini verdi")
	sim.step()
	eq(o.orders.size(), 1, "yoldaki sayilmadi, ikinci yakit kapsulu")
	_run_until(sim, func() -> bool: return o.orders.is_empty() or o.orders[0].state == Sim.OrderState.DOCKING)
	check(not o.orders.is_empty() and o.orders[0].berth_module == o.capsule_dock_id(),
		"yakit kapsulu kapsul iskelesine baglanmadi")
	_run_until(sim, func() -> bool: return o.orders.is_empty())
	check(o.amount_of(fuel) > 0, "yakit asteroite inmedi")
	# Alis siniri: %0'a cekilince siparis yok.
	check(sim.apply_action({ "type": "fluid_limit", "station": o.station_id, "resource": fuel, "buy": 0, "sell": 100 }),
		"asteroit yakit siniri konamadi")
	o.store[fuel] = 0
	sim.step()
	eq(o.incoming_of(fuel), 0, "%0 sinirda yakit ismarlandi")
	# Varsayilan: %50'nin altinda gelir, %80'e doldurur. Fazlasi ancak
	# arastirmayla Safak'a gider; Safak madenin %50'sine dokunmaz.
	var w := _world(db)
	var m: Sim = w.outposts[0]
	eq(m.fluid_buy_pct(fuel), 50, "maden yakit esigi")
	m.store[fuel] = m.capacity_of(fuel) / 2
	w.store[fuel] = w.capacity_of(fuel)
	m._station_fluid_order(fuel)
	eq(m.incoming_of(fuel), 0, "%50'de kapsul cikti")
	m.store[fuel] = m.capacity_of(fuel)
	w.store[fuel] = 0
	check(not w.transfer_plan(m, w).has(fuel), "arastirmasiz madenden yakit gonderildi")
	eq(m.place_error(3, 3, "electrolyzer"), Sim.PlaceError.LOCKED, "arastirmasiz madende yakit unitesi")
	check(w.module_unlocked("electrolyzer"), "Safak'ta yakit unitesi kilitlendi")
	w.research[Sim.NEA_FUEL_RESEARCH] = 1
	check(m.module_unlocked("electrolyzer"), "arastirma madende yakit unitesini acmadi")
	eq(int(w.transfer_plan(m, w).get(fuel, 0)), mini(m.capacity_of(fuel) / 5, w.capacity_of(fuel)), "%80 ustu gonderilmedi")
	stage_done("yakit_ussu")


## Bilesen otomatik alisi: kapsul sayilari esitler; satis siniri ustu satilir.
func _test_components(db: ContentDb) -> void:
	var sim := Sim.new(db)
	for rid in Sim.COMPONENTS:
		check(sim.capacity_of(rid) > 0, "Safak'ta %s deposu yok" % rid)
	check(sim.comp_supplier() != "", "bilesen getiren hat yok")
	sim.store["struct"] = 60
	sim.store["mech"] = 20
	sim.store["elec"] = 0
	var plan := sim.comp_order_plan()
	var items: Dictionary = plan.get("items", {})
	check(not items.has("struct"), "en cok olan da ismarlandi: %s" % str(items))
	# Elektronik once mekanizmaya yetisir, sonra ikisi depolari dolana kadar birlikte artar.
	check(int(items.get("elec", 0)) > int(items.get("mech", 0)), "elektronik az: %s" % str(items))
	check(int(items.get("elec", 0)) - int(items.get("mech", 0)) <= 20 + 1, "esitlemiyor: %s" % str(items))
	var s := db.get_supplier(String(plan.get("supplier", "")))
	check(s != null and db.order_payload(items) <= s.max_payload, "kapsul tasima sinirini asti")
	# Sinirlar: alis satistan buyuk olamaz.
	check(not sim.apply_action({ "type": "comp_limit", "buy": 30, "sell": 10 }),
		"alis satistan buyuk kabul edildi")
	check(sim.apply_action({ "type": "comp_limit", "buy": 10, "sell": 30 }), "sinir kabul edilmedi")
	# Sinir uc bilesende ortak.
	check(not sim.apply_action({ "type": "comp_limit", "buy": 10, "sell": 101 }), "%100 ustu kabul edildi")
	check(sim.apply_action({ "type": "comp_limit", "buy": 0, "sell": 100 }), "uclar kabul edilmedi")
	check(sim.apply_action({ "type": "comp_limit", "buy": 10, "sell": 30 }), "sinir kabul edilmedi")
	# Yuzde ortak, adet her bilesenin kendi deposuna gore.
	for rid in Sim.COMPONENTS:
		eq(sim.comp_buy_below(rid), sim.capacity_of(rid) * 10 / 100, "%s alis siniri" % rid)
		eq(sim.comp_sell_above(rid), sim.capacity_of(rid) * 30 / 100, "%s satis siniri" % rid)
	sim.apply_action({ "type": "auto_fluid", "resource": "propellant", "mode": "buy", "on": false })
	# Otomatik alis kapaliyken siparis yok; acinca bir kapsul, yoldaki sayilinca ikincisi yok.
	sim.step()
	eq(sim.orders.size(), 0, "kapaliyken siparis verildi")
	sim.apply_action({ "type": "auto_comp", "mode": "buy", "on": true })
	sim.step()
	eq(sim.orders.size(), 1, "otomatik bilesen siparisi verilmedi")
	sim.step()
	eq(sim.orders.size(), 1, "yoldaki sayilmadi, ikinci kapsul")
	# Satis: kapaliyken satilmaz; acikken satis sinirinin ustu.
	sim.store["mech"] = sim.comp_sell_above("mech") + 5
	eq(sim.sellable("mech"), 0, "otomatik satis kapaliyken satiliyor")
	sim.apply_action({ "type": "auto_comp", "mode": "sell", "on": true })
	eq(sim.sellable("mech"), 5, "satis siniri ustu")
	var loaded := Sim.from_dict(db, JSON.parse_string(JSON.stringify(sim.to_dict())))
	check(loaded != null and loaded.auto_comp_buy and loaded.auto_comp_sell and loaded.comp_sell_pct == 30,
		"bilesen ayarlari kayittan donmedi")
	stage_done("bilesen")


## Us gemiye yakit verirken kapasitesinin %5'ini kendine ayirir.
func _test_refuel_keep(db: ContentDb) -> void:
	var sim := _world(db)
	sim._spawn_built("tank_cryo", 20, 20)    # depo modulu yoksa yakit satilmaz
	sim._recalc_station()
	var sh := _tanker(sim)
	var fuel := sim.ship_def(sh).fuel
	var cap := sim.capacity_of(fuel)
	check(cap > 0, "Safak'ta yakit deposu yok")
	var keep := cap * Sim.REFUEL_KEEP_PERMILLE / 1000
	sh.fuel = 0
	sim.store[fuel] = keep - 1
	sim._ship_refuel(sh, sim)
	check(sh.fuel == 0 and sim.amount_of(fuel) == keep - 1, "payin altindaki us gemiye yakit verdi")
	sim.store[fuel] = keep + 500
	sim._ship_refuel(sh, sim)
	check(sim.amount_of(fuel) == keep, "us payina kadar vermedi: %d / %d" % [sim.amount_of(fuel), keep])
	check(sh.fuel == mini(500, sim.ship_def(sh).fuel_capacity), "gemi fazlayi almadi: %d" % sh.fuel)
	# Yakit satisi: varsayilan acik, %20 ustu; sinir %10'un altina inmez.
	check(sim.fluid_auto_sell(fuel) and sim.fluid_auto_buy(fuel),
		"yakit varsayilanlari yanlis")
	eq(sim.fluid_buy_pct(fuel), 5, "yakit alis varsayilani")
	eq(sim.fluid_sell_pct(fuel), 20, "yakit satis varsayilani")
	sim.store[fuel] = cap * 30 / 100
	eq(sim.sellable(fuel), cap * 30 / 100 - cap * 20 / 100, "yakit %20 ustu satilmiyor")
	check(not sim.apply_action({ "type": "fluid_limit", "resource": fuel, "buy": 0, "sell": 9 }),
		"satis siniri %10'un altina indi")
	check(not sim.apply_action({ "type": "fluid_limit", "resource": fuel, "buy": 50, "sell": 40 }),
		"alis satisin ustune cikti")
	check(sim.apply_action({ "type": "fluid_limit", "resource": fuel, "buy": 0, "sell": 10 }), "%10 kabul edilmedi")
	eq(sim.sellable(fuel), cap * 30 / 100 - cap * 10 / 100, "%10 ustu satilmiyor")
	sim.store[fuel] = cap * 5 / 100
	check(sim.sellable(fuel) == 0, "%%10'un altindaki yakit satilabiliyor")
	check(not sim.apply_action({ "type": "set_sell", "resource": fuel, "above": 0 }), "yakita eski esik kondu")
	for g in ["o2"]:
		check(sim.content.scenario.buyer.sells(g), "%s satilmiyor" % g)
	# Otomatik alis: kapaliyken siparis yok; acik ve alis sinirinin altindaysa
	# satis sinirina kadar ismarlanir.
	sim.store[fuel] = 0
	sim.orders.clear()
	check(sim.apply_action({ "type": "fluid_limit", "resource": fuel, "buy": 30, "sell": 40 }), "sinir konamadi")
	sim.apply_action({ "type": "auto_fluid", "resource": fuel, "mode": "buy", "on": false })
	sim.step()
	eq(sim.incoming_of(fuel), 0, "otomatik alis kapaliyken yakit ismarlandi")
	check(sim.apply_action({ "type": "auto_fluid", "resource": fuel, "mode": "buy", "on": true }), "oto alis acilmadi")
	var plan := sim.fluid_order_plan(fuel)
	if sim.fluid_supplier(fuel) != "":
		check(not plan.is_empty() and int(plan["amount"]) <= cap * 40 / 100, "yakit plani yanlis: %s" % str(plan))
	sim.apply_action({ "type": "auto_fluid", "resource": fuel, "mode": "sell", "on": false })
	var loaded := Sim.from_dict(db, JSON.parse_string(JSON.stringify(sim.to_dict())))
	check(loaded != null and loaded.fluid_auto_buy(fuel) and not loaded.fluid_auto_sell(fuel)
		and loaded.fluid_buy_pct(fuel) == 30 and loaded.fluid_sell_pct(fuel) == 40, "yakit ayarlari kayittan donmedi")
	stage_done("ikmal_payi")


## Safak + bir ya da iki asteroit istasyonu (depolu), elle kurulmus.
func _world(db: ContentDb, count := 1) -> Sim:
	var sim := Sim.new(db)
	give_port(sim)
	for i in count:
		var t: ContentDb.NeaTarget = db.nea_targets()[i]
		var o := Sim.new(db, t.id, sim)
		o.station_id = sim._next_station_id
		sim._next_station_id += 1
		sim.outposts.append(o)
		o._spawn_built("outpost_control", -1, 0)
		o._ensure_capsule_dock()
		o._recalc_station()
	return sim


func _tanker(sim: Sim) -> Sim.Ship:
	var sh := Sim.Ship.new()
	sh.id = sim._next_ship_id
	sim._next_ship_id += 1
	sh.design = sim.content.get_ship("tanker").design.duplicate(true)
	sh.def_id = sim.ship_def(sh).id
	sh.state = Sim.ShipState.WAITING
	sh.phase = Sim.ShipPhase.LOAD
	sh.fuel = sim.ship_def(sh).fuel_capacity
	sim.ships.append(sh)
	return sh


func _run_until(sim: Sim, cond: Callable) -> void:
	var guard := 0
	while not cond.call() and guard < LIMIT:
		sim.step()
		guard += 1


func _test_rules(db: ContentDb) -> void:
	var sim := _world(db)
	var o: Sim = sim.outposts[0]
	check(sim.apply_action({ "type": "set_rule", "station": 1, "resource": "water", "min": 0, "max": 0 }),
		"en cok kurali konamadi")
	eq(o.rules, { "water": [0, 0] }, "kural istasyona yazilmadi")
	eq(sim.rules, {}, "asteroit kurali Safak'a yazildi")
	check(sim.apply_action({ "type": "set_rule", "resource": "water", "min": 500, "max": -1 }),
		"Safak'a en az kurali konamadi")
	eq(sim.rule_min("water"), 500, "en az okunmuyor")
	eq(sim.rule_max("water"), -1, "ust sinir yokken en cok -1 degil")
	check(not sim.apply_action({ "type": "set_rule", "resource": "water", "min": 500, "max": 100 }),
		"en coku en azdan kucuk kural kabul edildi")
	check(not sim.apply_action({ "type": "set_rule", "resource": "yok", "min": 1, "max": -1 }),
		"tanimsiz kaynaga kural kondu")
	check(not sim.apply_action({ "type": "set_rule", "resource": "water", "min": -1, "max": -1 }),
		"negatif en az kabul edildi")
	check(sim.apply_action({ "type": "set_rule", "resource": "water", "min": 0, "max": -1 }), "kural silinemedi")
	check(not sim.rules.has("water"), "bos kural kaldi")
	stage_done("kural")


func _test_plan(db: ContentDb) -> void:
	var sim := _world(db)
	var o: Sim = sim.outposts[0]
	eq(sim.transfer_plan(o, sim), {}, "kuralsiz plan bos degil")
	sim.rules["water"] = [0, -1]    # "madenden iste" kapali: yalniz itme
	# Itme: asteroitte en cok 1000; fazlasi Safak'ta yer oldukca.
	o.rules["water"] = [0, 1000]
	o.store["water"] = 5000
	sim.store["water"] = 0
	eq(sim.transfer_plan(o, sim), { "water": mini(4000, sim.capacity_of("water")) }, "en cok fazlasi itilmiyor")
	sim.store["water"] = sim.capacity_of("water") - 100
	eq(sim.transfer_plan(o, sim), { "water": 100 }, "itme Safak'taki yerle sinirli degil")
	# Safak'ta en cok kurali hedefin ustunu de sinirlar.
	sim.store["water"] = 0
	sim.rules["water"] = [0, 300]
	eq(sim.transfer_plan(o, sim), { "water": 300 }, "hedefin en cok kurali uyulmadi")
	sim.rules.erase("water")
	# Cekme: Safak'ta en az 2000; kaynak kendi en azinin altina inmez.
	o.rules["water"] = [4500, -1]
	sim.rules["water"] = [2000, -1]
	eq(sim.transfer_plan(o, sim), { "water": 500 }, "cekme kaynagin en azini delmedi mi")
	o.rules.erase("water")
	eq(sim.transfer_plan(o, sim), { "water": 2000 }, "en az eksigi cekilmiyor")
	sim.store["water"] = 1500
	eq(sim.transfer_plan(o, sim), { "water": 500 }, "cekme mevcut stoku saymiyor")
	# Hedefte deposu olmayan kaynak tasinmaz.
	sim.rules["carbon"] = [100, -1]
	o.store["carbon"] = 1000
	if sim.capacity_of("carbon") == 0:
		check(not sim.transfer_plan(o, sim).has("carbon"), "deposu olmayan yere karbon planlandi")
	stage_done("plan")


## Yoldaki ve yuklenmis kargo eksik sayilir: iki gemi ayni eksige kosmaz.
func _test_incoming(db: ContentDb) -> void:
	var sim := _world(db)
	var o: Sim = sim.outposts[0]
	o.rules["water"] = [3000, -1]
	sim.store["water"] = 10000
	eq(sim.transfer_plan(sim, o), { "water": 3000 }, "asteroitin eksigi planlanmadi")
	var a := _tanker(sim)
	a.state = Sim.ShipState.TRANSIT
	a.at = 1
	a.cargo = { "water": 1200 }
	eq(sim.incoming(1, "water"), 1200, "yoldaki kargo sayilmadi")
	eq(sim.transfer_plan(sim, o), { "water": 1800 }, "yoldaki kargo eksikten dusulmedi")
	eq(sim.transfer_plan(sim, o, a), { "water": 3000 }, "gemi kendi kargosunu saydi")
	stage_done("yoldaki")


## Cok uslu tahsis: sirayla, isi olmayan atlanir (docs/11 L2).
func _test_rotation(db: ContentDb) -> void:
	var sim := _world(db, 2)
	var sh := _tanker(sim)
	check(sim.apply_action({ "type": "allocate", "ship": sh.id, "to": 1, "on": true }), "tahsis edilemedi")
	check(sim.apply_action({ "type": "allocate", "ship": sh.id, "to": 2, "on": true }), "ikinci tahsis edilemedi")
	check(not sim.apply_action({ "type": "allocate", "ship": sh.id, "to": 2, "on": true }), "cift tahsis kabul edildi")
	check(not sim.apply_action({ "type": "allocate", "ship": sh.id, "to": 9, "on": true }), "olmayan istasyona tahsis")
	eq(sh.routes, [1, 2], "tahsis sirasi yanlis")
	sim.store["water"] = 0    # Safak'ta yer olsun
	for o in sim.outposts:
		o.rules["water"] = [0, 0]
		o.store["water"] = 2000
	eq(sim._pick_leg(sh), 1, "ilk sefer ilk istasyona degil")
	eq(sim._pick_leg(sh), 2, "ikinci sefer siradakine degil")
	eq(sim._pick_leg(sh), 1, "sira donmuyor")
	(sim.outposts[0] as Sim).store["water"] = 0
	eq(sim._pick_leg(sh), 2, "isi olmayan istasyon atlanmadi")
	eq(sim._pick_leg(sh), 2, "tek isli istasyona yeniden gidilmiyor")
	(sim.outposts[1] as Sim).store["water"] = 0
	eq(sim._pick_leg(sh), 0, "is yokken sefer secildi")
	# Ayni fazlaya ikinci gemi kosmaz: yoldakinin bos yeri karsiliyor.
	(sim.outposts[0] as Sim).store["water"] = 100
	var b := _tanker(sim)
	sim.apply_action({ "type": "allocate", "ship": b.id, "to": 1, "on": true })
	sh.leg = 1
	check(not sim.hauler_has_work(b, 1), "kucuk fazlaya ikinci gemi gonderiliyor")
	sh.leg = 0
	check(sim.hauler_has_work(b, 1), "giden yokken fazla is sayilmadi")
	check(sim.apply_action({ "type": "allocate", "ship": sh.id, "to": 1, "on": false }), "tahsis kaldirilamadi")
	eq(sh.routes, [2], "tahsis cikmadi")
	stage_done("sira")


## Yuk yoksa Safak'ta bekler; kural is dogurunca kalkar (docs/11 L3).
func _test_wait(db: ContentDb) -> void:
	var sim := _world(db)
	var o: Sim = sim.outposts[0]
	var sh := _tanker(sim)
	sim.step()
	eq(sh.stall, Sim.ShipStall.NO_ROUTE, "tahsissiz gemi rota beklemiyor")
	sim.apply_action({ "type": "allocate", "ship": sh.id, "to": 1, "on": true })
	for i in 5:
		sim.step()
	eq(sh.stall, Sim.ShipStall.NO_WORK, "kuralsiz tahsisli gemi beklemiyor")
	check(sh.state != Sim.ShipState.TRANSIT and sh.at == 0, "yuksuz gemi kalkti")
	check(sh.state != Sim.ShipState.BERTHED, "bekleyen gemi iskeleyi tutuyor")
	o.rules["water"] = [0, 0]
	o.store["water"] = 0
	sim.store["water"] = 0
	sim.step()
	eq(sh.stall, Sim.ShipStall.NO_WORK, "toplanacak su yokken gemi kalkmaya hazirlandi")
	o.store["water"] = 3000
	sim.store["water"] = 0
	sim.step()
	eq(sh.leg, 1, "su birikince sefer secilmedi")
	# Safak'ta yer yoksa toplanacak su is sayilmaz (deposu dolu).
	var sh2 := _tanker(sim)
	sim.apply_action({ "type": "allocate", "ship": sh2.id, "to": 1, "on": true })
	sim.store["water"] = sim.capacity_of("water")
	sh.leg = 0
	check(not sim.hauler_has_work(sh2, 1), "Safak deposu doluyken su toplamaya gidiliyor")
	stage_done("bekleme")


## Tam sefer: Safak'taki fazla asteroite, asteroitteki su Safak'a.
func _test_trip(db: ContentDb) -> void:
	var sim := _world(db)
	var o: Sim = sim.outposts[0]
	var sh := _tanker(sim)
	sim.apply_action({ "type": "allocate", "ship": sh.id, "to": 1, "on": true })
	sim.apply_action({ "type": "set_rule", "station": 1, "resource": "water", "min": 0, "max": 0 })
	# Eski kural yalniz sinir konmamissa gecer (%90 bilesen istegi kaldirilir).
	sim.apply_action({ "type": "set_limit", "shared": true, "key": "comp", "clear": true })
	sim.apply_action({ "type": "set_rule", "station": 1, "resource": "struct", "min": 10, "max": -1 })
	o.store["water"] = 4000
	sim.store["struct"] = 30
	sim.store["water"] = 0
	_run_until(sim, func() -> bool: return sh.state == Sim.ShipState.TRANSIT)
	eq(sh.at, 1, "gemi asteroite kalkmadi")
	eq(int(sh.cargo.get("struct", 0)), 10, "asteroitin eksigi kadar yapi elemani yuklenmedi")
	eq(sim.amount_of("struct"), 20, "Safak'tan fazla yapi elemani alindi")
	_run_until(sim, func() -> bool: return sh.at == 1 and sh.state == Sim.ShipState.TRANSIT)
	_run_until(sim, func() -> bool: return sh.at == 0 and sh.state == Sim.ShipState.TRANSIT)
	eq(o.amount_of("struct"), 10, "yapi elemani asteroite inmedi")
	gte(int(sh.cargo.get("water", 0)), 1, "su yuklenmedi")
	eq(o.amount_of("water") + int(sh.cargo.get("water", 0)), 4000, "su kayboldu ya da coğaldı")
	eq(sh.leg, 0, "donuste sefer temizlenmedi")
	var carried := int(sh.cargo.get("water", 0))
	_run_until(sim, func() -> bool: return sh.at == 0 and sh.state != Sim.ShipState.TRANSIT and sh.cargo.is_empty())
	gte(sim.amount_of("water"), mini(carried, sim.capacity_of("water")) - 50, "su Safak'a inmedi")
	stage_done("sefer")


## Sabit manifesto kurallari gecersiz kilar (docs/11 L4).
func _test_manifest(db: ContentDb) -> void:
	var sim := _world(db)
	var o: Sim = sim.outposts[0]
	var sh := _tanker(sim)
	sim.apply_action({ "type": "allocate", "ship": sh.id, "to": 1, "on": true })
	o.store["water"] = 2000
	check(not sim.hauler_has_work(sh, 1), "kuralsiz ve manifestosuz is var")
	check(sim.apply_action({ "type": "set_manifest", "ship": sh.id, "on": true, "bring": ["water"] }),
		"manifesto acilamadi")
	check(sh.manifest and sh.bring == ["water"], "manifesto yazilmadi")
	check(sim.hauler_has_work(sh, 1), "manifestodaki su is sayilmadi")
	o.rules["water"] = [2000, -1]    # kural suyu birakmaz ama manifesto gecerli
	check(sim.hauler_has_work(sh, 1), "kural manifestoyu ezdi")
	sim.apply_action({ "type": "set_manifest", "ship": sh.id, "on": false })
	check(not sim.hauler_has_work(sh, 1), "manifesto kapaninca kural gecerli degil")
	# Eski tek rotali eylem: tek tahsis + manifesto.
	var b := _tanker(sim)
	check(sim.apply_action({ "type": "set_route", "ship": b.id, "route": 1, "bring": ["water"],
		"deliver": { "struct": 5 } }), "eski rota eylemi reddedildi")
	eq(b.routes, [1], "eski rota tahsis olmadi")
	check(b.manifest and b.route == 0, "eski rota manifesto olmadi")
	check(not sim.apply_action({ "type": "allocate", "ship": 99, "to": 1, "on": true }), "olmayan gemi tahsis edildi")
	stage_done("manifesto")


func _test_advisor(db: ContentDb) -> void:
	var sim := _world(db)
	var o: Sim = sim.outposts[0]
	o._spawn_built("regolith_digger", 0, 1)
	o._recalc_station()
	var flow := o.nominal_flow()
	gte(int(flow.get("regolith", 0)), 1, "kazicinin uretimi olculmedi")
	# Regolit yerel kaynaktir (gemi tasimaz): danisman onu ne toplatir ne de
	# kuralsiz depo diye uyarir; tasima kurali da konamaz.
	var a := sim.advice(1)
	eq(a["unruled"], [], "tasinmayan regolit icin kuralsiz depo uyarisi")
	o.rules["regolith"] = [0, 0]
	a = sim.advice(1)
	check((a["back"] as Dictionary).is_empty() and a["need_back"] == 0 and a["extra"] == 0 and a["full_rid"] == "",
		"danisman regolit tasitiyor: %s" % str(a["back"]))
	o.rules.erase("regolith")
	check(not sim.apply_action({ "type": "set_rule", "station": 1, "resource": "regolith", "min": 0, "max": 0 }),
		"regolite tasima kurali konabildi")
	# Tasinan urun: rafinerinin regolitten ayirdigi karbon.
	o._spawn_built("refinery", -1, 1)
	o.grade_carbon = 50
	o._recalc_station()
	flow = o.nominal_flow()
	gte(int(flow.get("carbon", 0)), 1, "rafinerinin uretimi olculmedi")
	a = sim.advice(1)
	check((a["unruled"] as Array).size() > 0 and String(a["unruled"][0][0]) == "carbon",
		"kuralsiz dolacak depo uyarisi yok: %s" % str(a["unruled"]))
	o.rules["carbon"] = [0, 0]
	a = sim.advice(1)
	eq(int(a["back"].get("carbon", 0)), int(flow["carbon"]), "toplanacak gunluk karbon yanlis")
	check(not (a["back"] as Dictionary).has("regolith"), "danisman regolit de toplatiyor")
	gte(a["need_back"], 1, "gereken tasima yok")
	eq(a["cap_back"], 0, "tahsissiz hatta kapasite var")
	gte(a["full_ticks"], 0, "depo dolma suresi yok")
	eq(a["full_rid"], "carbon", "dolan depo karbon degil")
	eq(a["apply"], [], "bosta gemi yokken oneri var")
	gte(a["extra"], 1, "gereken tanker sayisi yok")
	eq(a["classes"], ["solid"], "kargo sinifi yanlis")
	var sh := _tanker(sim)
	a = sim.advice(1)
	eq(a["apply"], [sh.id], "bosta tanker onerilmedi")
	check(sim.apply_action({ "type": "advisor_apply", "station": 1 }), "oneri uygulanamadi")
	eq(sh.routes, [1], "Uygula gemiyi tahsis etmedi")
	a = sim.advice(1)
	gte(a["cap_back"], 1, "tahsisli geminin kapasitesi sayilmadi")
	eq(a["ships"], [sh.id], "tahsisli gemi listede yok")
	check(not sim.apply_action({ "type": "advisor_apply", "station": 1 }), "bos oneri uygulandi")
	check(not sim.apply_action({ "type": "advisor_apply" }), "Safak'a oneri uygulandi")
	eq(a["round_trip"], sim.round_trip_ticks(db.get_target(o.site)), "gidis-donus suresi")
	stage_done("danisman")


func _test_save(db: ContentDb) -> void:
	var sim := _world(db, 2)
	var sh := _tanker(sim)
	sim.apply_action({ "type": "allocate", "ship": sh.id, "to": 2, "on": true })
	sim.apply_action({ "type": "allocate", "ship": sh.id, "to": 1, "on": true })
	sim.apply_action({ "type": "set_rule", "station": 2, "resource": "water", "min": 0, "max": 0 })
	sim.apply_action({ "type": "set_rule", "resource": "water", "min": 800, "max": -1 })
	(sim.outposts[1] as Sim).store["water"] = 3000
	sim.step()
	var loaded := Sim.from_dict(db, JSON.parse_string(JSON.stringify(sim.to_dict())))
	check(loaded != null, "lojistikli kayit yuklenemedi")
	if loaded == null:
		return
	var lsh: Sim.Ship = loaded.ships[0]
	eq(lsh.routes, [2, 1], "tahsis kayittan donmedi")
	eq(lsh.leg, sh.leg, "sefer kayittan donmedi")
	eq(lsh.next_route, sh.next_route, "sira kayittan donmedi")
	eq((loaded.outposts[1] as Sim).rules, { "water": [0, 0] }, "istasyon kurali kayittan donmedi")
	eq(loaded.rules, { "water": [800, -1] }, "Safak kurali kayittan donmedi")
	for i in 3000:
		sim.step()
		loaded.step()
	eq(loaded.fingerprint(), sim.fingerprint(), "lojistikli kayit ayristi")
	stage_done("kayit")


## Lojistik oncesi kayit: tek rota tahsis + manifesto olur, yoldaki sefer surer.
func _test_old_save(db: ContentDb) -> void:
	var sim := _world(db)
	var sh := _tanker(sim)
	var d: Dictionary = JSON.parse_string(JSON.stringify(sim.to_dict()))
	var e: Dictionary = d["ships"][0]
	e.erase("routes")
	e.erase("leg")
	e.erase("manifest")
	e.erase("next_route")
	e["route"] = 1
	e["bring"] = ["water"]
	var loaded := Sim.from_dict(db, d)
	check(loaded != null, "eski kayit yuklenemedi")
	if loaded == null:
		return
	var lsh: Sim.Ship = loaded.ships[0]
	eq(lsh.routes, [1], "eski rota tahsis olmadi")
	check(lsh.manifest, "eski yuk listesi manifesto olmadi")
	eq(lsh.route, 0, "eski rota alani kaldi")
	eq(lsh.leg, 1, "Safak'ta yuklenen eski seferin hedefi kayboldu")
	stage_done("eski_kayit")


## Sinirlar (Lojistik ekrani): grup ve kaynak siniri, eski kurallarin yerine.
func _test_limits(db: ContentDb) -> void:
	var sim := _world(db)
	var o: Sim = sim.outposts[0]
	# Ortak maden siniri: ayri ayari olmayan tum asteroitler kullanir.
	var sim_s := _world(db, 2)
	check(sim_s.apply_action({ "type": "set_limit", "shared": true, "key": "water", "min": 0, "max": 0 }),
		"ortak siniri konamadi")
	for os in sim_s.outposts:
		eq((os as Sim).rule_max("water"), 0, "ortak sinir asteroite yansimadi")
	check(not sim_s.apply_action({ "type": "set_limit", "station": 1, "shared": true, "key": "water", "min": 0, "max": 0 }),
		"asteroitten ortak sinir kondu")
	var o1: Sim = sim_s.outposts[0]
	check(sim_s.apply_action({ "type": "own_limits", "station": o1.station_id, "on": true }), "ayri ayar acilmadi")
	sim_s.apply_action({ "type": "set_limit", "station": o1.station_id, "key": "water", "min": 0, "max": 100 })
	eq(o1.rule_max("water"), -1, "ayri ayar ortaktan ayrilmadi")
	eq((sim_s.outposts[1] as Sim).rule_max("water"), 0, "diger asteroit ortaktan cikti")
	var back_s := Sim.from_dict(db, sim_s.to_dict())
	check((back_s.outposts[0] as Sim).limits_own and back_s.outpost_limits.has("water"), "ortak/ayri ayar kaydedilmedi")
	check(sim_s.apply_action({ "type": "own_limits", "station": o1.station_id, "on": false }), "ortak ayara donulmedi")
	eq(o1.rule_max("water"), 0, "ortak ayar geri gelmedi")
	# Ayri ayarli asteroit.
	sim.apply_action({ "type": "own_limits", "station": 1, "on": true })
	check(sim.apply_action({ "type": "set_limit", "station": 1, "key": "water", "min": 0, "max": 0 }),
		"asteroit su siniri konamadi")
	check(not sim.limits.has("water"), "asteroit siniri Safak'a yazildi")
	eq(o.rule_max("water"), 0, "en cok 0 kurala yansimadi")
	check(not sim.apply_action({ "type": "set_limit", "key": "water", "min": 60, "max": 40 }), "en az > en cok kabul edildi")
	check(not sim.apply_action({ "type": "set_limit", "key": "yok", "min": 0, "max": 50 }), "tanimsiz grup kabul edildi")
	check(not sim.apply_action({ "type": "set_limit", "key": "r:yok", "min": 0, "max": 50 }), "tanimsiz kaynak kabul edildi")
	o.store["water"] = 4000
	sim.store["water"] = 0
	eq(int(sim.transfer_plan(o, sim).get("water", 0)), mini(4000, sim.capacity_of("water")), "en cok ustu Safak'a gitmiyor")
	# Kaynak siniri grubu ezer; kaldirinca grup doner.
	check(sim.apply_action({ "type": "set_limit", "station": 1, "key": "r:water", "min": 0, "max": 100 }), "kaynak siniri konamadi")
	eq(o.rule_max("water"), -1, "kaynak siniri grubu ezmedi")
	check(sim.apply_action({ "type": "set_limit", "station": 1, "key": "r:water", "clear": true }), "kaynak siniri kalkmadi")
	eq(o.rule_max("water"), 0, "grup siniri geri gelmedi")
	# Asteroitte bilesen eksigini kapsul getirir: gemi plani cekmez.
	sim.apply_action({ "type": "set_limit", "station": 1, "key": "comp", "min": 50, "max": 100 })
	o.store["struct"] = 0
	sim.store["struct"] = 100
	check(not sim.transfer_plan(sim, o).has("struct"), "kapsulun isi gemi planina girdi")
	check(o._comp_lim_buy(), "asteroit bilesen siniri kapsulu acmiyor")
	# Kayit: sinirlar, otomatik gemi ve otomatik alim kaydi.
	var sh := _tanker(sim)
	sh.auto = true
	sim.auto_log = [[sim.tick, 1234]]
	var back := Sim.from_dict(db, sim.to_dict())
	eq((back.outposts[0] as Sim).limits, o.limits, "sinirlar kaydedilmedi")
	check(back.get_ship(sh.id).auto, "otomatik gemi kaydedilmedi")
	eq(back.auto_spent(), 1234, "otomatik alim kaydi kaybolmus")
	stage_done("sinir")


## Safak: en azin alti satin alinir (once kendi usleri), madenin istedigi
## satilmaz ve alinir; yakitta en az ikmal payidir.
func _test_home_limits(db: ContentDb) -> void:
	var sim := _world(db)
	var o: Sim = sim.outposts[0]
	sim.credits = 10000000
	check(sim.capacity_of("water") > 0, "Safak'ta su deposu yok")
	sim.store["water"] = 0
	check(sim.apply_action({ "type": "set_limit", "key": "water", "min": 30, "max": 100 }), "Safak su siniri konamadi")
	o.store["water"] = o.capacity_of("water")
	sim.step()
	var bought := 0
	for ord in sim.orders:
		bought += int(ord.items.get("water", 0))
	check(bought > 0, "en azin altinda su alinmadi")
	check(sim.auto_spent() > 0, "otomatik alim kaydedilmedi")
	# Madenden yola cikmis yuk sayilir: satin alinmaz; stok kritikse beklenmez.
	var sim2 := _world(db)
	var o2: Sim = sim2.outposts[0]
	sim2.credits = 10000000
	var sh := _tanker(sim2)
	sim2.apply_action({ "type": "auto_haul", "ship": sh.id, "on": true })
	sim2.store["water"] = sim2.capacity_of("water") * 25 / 100
	o2.store["water"] = o2.capacity_of("water")
	check(sim2.apply_action({ "type": "set_limit", "key": "water", "min": 50, "max": 100, "req": 90 }), "iste siniri konamadi")
	check(not sim2.apply_action({ "type": "set_limit", "key": "water", "min": 50, "max": 100, "req": 40 }),
		"iste cizgisi alisin altina kondu")
	eq(sim2.req_pct("water"), 90, "iste cizgisi")
	# Iste cizgisi satisin ustune cikabilir: madenden gelen satis cizgisini
	# asar, fazlasi Dunya'ya satilir. Altindaysa eskisi gibi satisa kadar dolar.
	var sim7 := _world(db)
	var o7: Sim = sim7.outposts[0]
	var tk7 := _tanker(sim7)
	tk7.auto = true
	var cap7 := sim7.capacity_of("water")
	check(sim7.apply_action({ "type": "set_limit", "key": "water", "min": 0, "max": 40, "req": 80 }),
		"iste cizgisi satisin ustune konamadi")
	check(not sim7.apply_action({ "type": "set_limit", "key": "water", "min": 0, "max": 40, "req": 101 }),
		"iste cizgisi deponun ustune kondu")
	eq(sim7.req_pct("water"), 80, "satisin ustundeki iste cizgisi tutulmadi")
	eq(sim7._mine_request("water", cap7 * 60 / 100), cap7 * 80 / 100 - cap7 * 60 / 100,
		"satisin ustunde iste cizgisine kadar istenmiyor")
	eq(sim7._mine_request("water", cap7 * 80 / 100), 0, "iste cizgisinde hala isteniyor")
	o7.store["water"] = o7.capacity_of("water")
	sim7.store["water"] = cap7 * 60 / 100
	check(int(sim7.transfer_plan(o7, sim7, tk7).get("water", 0)) > 0, "satis cizgisinin ustunde madenden cekilmiyor")
	check(sim7.amount_of("water") > sim7.lim_hi_amt("water"), "deneme bos: stok satis cizgisinin ustunde degil")
	check(sim7.apply_action({ "type": "set_limit", "key": "water", "min": 0, "max": 90, "req": 50 }), "iste siniri indirilemedi")
	eq(sim7._mine_request("water", cap7 * 40 / 100), cap7 * 90 / 100 - cap7 * 40 / 100,
		"iste satisin altindayken satis cizgisine kadar dolmuyor")
	var saved2 := Sim.from_dict(db, JSON.parse_string(JSON.stringify(sim2.to_dict())))
	eq(saved2.req_pct("water"), 90, "iste cizgisi kaydedilmedi")
	var cargo2 := _tanker(sim2)
	cargo2.state = Sim.ShipState.TRANSIT
	cargo2.at = 0
	cargo2.from_station = 1
	cargo2.arrive_tick = sim2.tick + 100000
	cargo2.cargo = { "water": sim2.capacity_of("water") / 2 }
	check(sim2._buy_want("water", 50, 100).is_empty(), "yoldaki tanker sayilmadi")
	sim2.step()
	var w2 := 0
	for ord in sim2.orders:
		w2 += int(ord.items.get("water", 0))
	eq(w2, 0, "tanker yoldayken Dunya'dan alindi")
	sim2.store["water"] = 0
	check(bool(sim2._buy_want("water", 50, 100).get("urgent", false)), "kritik stokta uzak tanker beklendi")
	sim2.ships.erase(cargo2)
	# Ilk su sevkiyati: bir kez isaretlenir. Sigmayan yuk uyari verir.
	check(not sim2.mine_water, "su gelmeden isaretlendi")
	cargo2.cargo = { "water": sim2.capacity_of("water") * 2 }
	check(sim2._ship_unload(cargo2, sim2), "sigmayan su indi")
	check(sim2.mine_water, "ilk su sevkiyati isaretlenmedi")
	cargo2.state = Sim.ShipState.BERTHED
	cargo2.stall = Sim.ShipStall.NO_SPACE
	sim2.ships.append(cargo2)
	eq(sim2.mine_store_short(), ["water"] as Array[String], "depo yetmiyor uyarisi yok")
	sim2.ships.erase(cargo2)
	sim2.store["water"] = 0
	check(not sim2.transfer_plan(o2, sim2, sh).is_empty(), "Safak'in eksigi asteroitten cekilmiyor")
	# Madenler bilesende %90 ister; Safak'ta yalniz anahtar acikken de sayilir.
	var sim5 := _world(db)
	var o5: Sim = sim5.outposts[0]
	eq(o5.lim("struct"), [90, 100], "madenin bilesen istegi %90 degil")
	for rid in Sim.COMPONENTS:
		o5.store[rid] = 0
	var plain := sim5.capacity_of("struct") * sim5.comp_buy_pct / 100
	sim5.auto_comp_buy = false
	eq(sim5.comp_buy_below("struct"), plain, "otomatik alim kapaliyken madenin istegi sayildi")
	sim5.auto_comp_buy = true
	eq(sim5.comp_buy_below("struct"), plain + sim5.outpost_demand("struct"), "madenin istegi Safak'in alimina eklenmedi")
	for rid in Sim.COMPONENTS:
		sim5.store[rid] = 1000
	check(o5._auto_comp_order() and o5.orders.size() == 1, "madene bilesen kapsulu cikmadi")
	# Madenin Dunya'dan gelen bileseni Safak'a cekilmez, depo uyarisi da vermez;
	# yalniz bilesen ureten maden verir.
	var sim6 := _world(db)
	var o6: Sim = sim6.outposts[0]
	var tk6 := _tanker(sim6)
	tk6.auto = true
	sim6.apply_action({ "type": "set_limit", "key": "comp", "min": 50, "max": 100, "req": 90 })
	for rid in Sim.COMPONENTS:
		sim6.store[rid] = 0
		o6.store[rid] = o6.capacity_of(rid)
	check(not o6.gives("elec") and o6.gives("water"), "uretmeyen maden bilesen veriyor")
	check(not sim6.transfer_plan(o6, sim6).has("elec"), "madenin kendi elektronigi Safak'a cekildi")
	sim6.store["elec"] = sim6.capacity_of("elec")
	check(not sim6.mine_store_short().has("elec"), "uretilmeyen elektronik icin depo uyarisi")
	sim6.store["elec"] = 0
	o6._spawn_built("electronics_fab", 7, 7)
	check(o6.gives("elec") and not o6.gives("mech"), "elektronik fabrikasi bileseni vermiyor")
	check(sim6.transfer_plan(o6, sim6).has("elec"), "uretilen elektronik cekilmedi")
	# Eski kayit: istek konmamissa %90 gelir, konmussa korunur.
	var old := sim5.to_dict()
	old.erase("mine_comp")
	old["outpost_limits"] = {}
	eq(Sim.from_dict(db, old).outpost_limits["comp"], [90, 100], "eski kayitta istek gelmedi")
	old["outpost_limits"] = { "comp": [10, 80] }
	eq(Sim.from_dict(db, old).outpost_limits["comp"], [10, 80], "eski kayitta oyuncunun siniri degisti")
	# Madenin istegi satilmaz; Safak'in en azi 0 olsa da alinir.
	var sim3 := _world(db)
	var o3: Sim = sim3.outposts[0]
	sim3.credits = 10000000
	sim3.apply_action({ "type": "set_limit", "shared": true, "key": "comp", "min": 50, "max": 100 })
	for rid in Sim.COMPONENTS:
		o3.store[rid] = 0
	var demand := sim3.outpost_demand("struct")
	check(demand > 0, "asteroitin bilesen istegi sayilmadi")
	sim3.apply_action({ "type": "set_limit", "key": "comp", "min": 0, "max": 50 })
	sim3.store["struct"] = sim3.capacity_of("struct")
	eq(sim3.sellable("struct"), maxi(0, sim3.capacity_of("struct") - sim3.capacity_of("struct") / 2 - demand),
		"madenin istedigi satisa ayrildi")
	sim3.store["struct"] = 0
	check(sim3._comp_lim_buy(), "madenin istegi Safak alisini acmadi")
	# Yakit en azi ikmal payidir: gemi alir, kapsul alamaz.
	var sim4 := _world(db)
	var f := "propellant"
	if sim4.capacity_of(f) > 0:
		sim4.apply_action({ "type": "set_limit", "key": "fuel", "min": 50, "max": 100 })
		sim4.store[f] = sim4.capacity_of(f) / 2
		var tk := _tanker(sim4)
		var fd := sim4.ship_def(tk).fuel
		if fd == f:
			tk.fuel = 0
			sim4._ship_refuel(tk, sim4)
			check(tk.fuel > 0, "en azdaki yakit gemiye verilmedi")
	stage_done("sinir_safak")


## Otomatik tasiyici: en acil istasyon; acil degilse yari dolu gitmeye deger.
func _test_auto_haul(db: ContentDb) -> void:
	var sim := _world(db)
	var o: Sim = sim.outposts[0]
	var sh := _tanker(sim)
	check(sim.apply_action({ "type": "auto_haul", "ship": sh.id, "on": true }), "otomatik acilamadi")
	check(not sim.apply_action({ "type": "auto_haul", "ship": sh.id, "on": true }), "ayni durum yeniden kabul edildi")
	check(sh.routes.is_empty() and not sh.manifest, "otomatikte tahsis/manifesto kaldi")
	check(not sim.idle_haulers().has(sh), "otomatik gemi bosta sayildi")
	sim.apply_action({ "type": "set_limit", "shared": true, "key": "water", "min": 0, "max": 0 })
	sim.store["water"] = 0
	var cap := o.capacity_of("water")
	# Az su: acil degil, yari yuk yok -> gitmez.
	o.store["water"] = 1000
	sim.step()
	eq(sh.leg, 0, "az yukle sefere cikildi")
	eq(sh.stall, Sim.ShipStall.NO_WORK, "isi olmayan otomatik gemi beklemiyor")
	# Isi olmayan gemi limani tutmaz: yakitini alir, cikar, park eder.
	var port: Sim.StationModule = null
	for m in sim.modules:
		if m.def_id == "ship_port":
			port = m
	sh.state = Sim.ShipState.BERTHED
	sh.berth = port.id
	sh.phase = Sim.ShipPhase.LOAD
	sim.step()
	eq(sh.state, Sim.ShipState.WAITING, "isi olmayan tasiyici limanda kaldi")
	eq(sh.berth, 0, "park eden tasiyici limani tutuyor")
	eq(sim._find_free_port(sim._occupied_berths()), port.id, "liman yuk gemisine acilmadi")
	# Depo %90 dolu: acil -> gider. Park etmis gemi yuklemek icin limana doner.
	o.store["water"] = cap * 95 / 100
	sim.step()
	eq(sh.leg, 1, "dolmak uzere olan asteroite gidilmedi")
	check(sh.phase != Sim.ShipPhase.LOAD or sh.state == Sim.ShipState.BERTHED,
		"is cikan gemi limana donmeden yukluyor")
	_run_until(sim, func() -> bool: return sh.state == Sim.ShipState.TRANSIT)
	eq(sh.state, Sim.ShipState.TRANSIT, "is cikan gemi sefere cikmadi")
	stage_done("otomatik_gemi")
