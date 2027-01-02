extends TestCase
## Insa ekonomisi testi: yapi taslari, siparis, transit, dok ve iade.
##
## Bu katman oyunun omurgasi: modullerin bedava olmasi, konsept dokumunun
## "Dunya'ya bagimliliktan kurtulma" yayini anlamsiz kiliyordu.

const MAX_TICKS := 2400


func expected_stages() -> Array[String]:
	return ["tasari_bedava", "kismi_tedarik", "sokum_iadesi", "siparis_tavanlari",
		"liman_kilidi", "iki_agizli_dok", "oto_su", "su_hatti", "yuk_gemisi", "agir_kapsul", "kredi_hatti", "yorunge", "rezerv", "gaz_kilidi", "kasa_defteri", "kalkis_agirligi", "butce", "ay_hatti", "insaat_yuku"]


func run() -> void:
	_test_design_is_free()
	_test_partial_fulfilment()
	_test_dismantle_refunds()
	_test_order_ceilings()
	_test_port_locks_when_full()
	_test_two_port_dock()
	_test_auto_water()
	_test_water_pipeline()
	_test_freighter()
	_test_heavy_capsule()
	_test_credit_line()
	_test_orbit()
	_test_sale_reserve()
	_test_gas_lock()
	_test_input_source()
	_test_ledger()
	_test_launch_weight()
	_test_budget_is_binding()
	_test_moon_line()
	_test_build_burden()


func _test_design_is_free() -> void:
	var db := ContentLoader.new().load_all()
	var sim := Sim.new(db)
	var before := sim.amount_of("struct")

	check(sim.apply_action({ "type": "attach", "parent": 1, "dir": "e", "module": "truss" }),
		"omurga takilamadi")
	var m := sim.get_module(3)
	eq(m.state, Sim.ModuleState.PLANNED, "yeni modul tasari olarak baslamadi")
	eq(sim.amount_of("struct"), before, "tasari asamasinda malzeme harcandi")
	eq(sim.pending_bill().size(), 0, "onaylanmamis tasari faturaya girdi")

	check(sim.apply_action({ "type": "commit" }), "tasari onaylanamadi")
	eq(m.state, Sim.ModuleState.AWAITING, "onaydan sonra kuyruga girmedi")
	gte(int(sim.pending_bill().get("struct", 0)), 1, "onaydan sonra fatura olusmadi")
	eq(sim.amount_of("struct"), before, "kuyruga girerken malzeme harcandi")

	sim.step()
	eq(m.state, Sim.ModuleState.BUILDING, "malzeme varken insaat baslamadi")
	lte(sim.amount_of("struct"), before - 1, "insaat malzeme harcamadi")
	stage_done("tasari_bedava")


## KISMI TEDARIK: her modul KENDI faturasi karsilandiginda baslar. Aksi halde
## tek eksik elektronik butun tasarimi dondururdu ve bu can sikici olurdu.
func _test_partial_fulfilment() -> void:
	var db := ContentLoader.new().load_all()
	var sim := Sim.new(db)
	# Omurga yalnizca yapi elemani ister; elektrolizor ayrica mekanizma+elektronik.
	sim.apply_action({ "type": "attach", "parent": 1, "dir": "e", "module": "truss" })
	sim.apply_action({ "type": "attach", "parent": 3, "dir": "e", "module": "electrolyzer" })
	sim.apply_action({ "type": "commit" })
	# Elektronigi sifirla: elektrolizor kurulamaz hale gelsin.
	sim.store["elec"] = 0
	sim.step()

	eq(sim.get_module(3).state, Sim.ModuleState.BUILDING,
		"faturasi karsilanan omurga baslamadi")
	eq(sim.get_module(4).state, Sim.ModuleState.AWAITING,
		"faturasi karsilanmayan modul yine de baslatildi")
	stage_done("kismi_tedarik")


## Sokulen modulun faturasi TAM iade edilir: skor sure oldugu icin bedel zaten
## zamandir, malzemeden ayrica kesmek denemeyi cezalandirirdi.
func _test_dismantle_refunds() -> void:
	var db := ContentLoader.new().load_all()
	var sim := Sim.new(db)
	var before := sim.amount_of("struct")
	sim.apply_action({ "type": "attach", "parent": 1, "dir": "e", "module": "truss" })
	sim.apply_action({ "type": "commit" })
	sim.step()
	var during := sim.amount_of("struct")
	lte(during, before - 1, "insaat malzeme harcamadi")

	check(sim.apply_action({ "type": "remove", "module": 3 }), "modul sokulemedi")
	eq(sim.amount_of("struct"), before, "sokum faturayi tam iade etmedi")

	# Odenmemis bir tasarinin iadesi de olmaz.
	sim.apply_action({ "type": "attach", "parent": 1, "dir": "w", "module": "truss" })
	sim.apply_action({ "type": "remove", "module": 4 })
	eq(sim.amount_of("struct"), before, "odenmemis tasari icin iade yapildi")
	stage_done("sokum_iadesi")


func _test_order_ceilings() -> void:
	var db := ContentLoader.new().load_all()
	var sim := Sim.new(db)
	var s := db.get_supplier("earth")
	gte(s.max_payload, 1, "tedarikcinin tasima kapasitesi tanimsiz")

	# Roket kapasitesini asan siparis reddedilir ve kredi harcanmaz.
	var credits := sim.credits
	check(not sim.apply_action({ "type": "order", "supplier": "earth",
		"items": { "struct": 100000 } }), "kapasiteyi asan siparis kabul edildi")
	eq(sim.credits, credits, "reddedilen siparis kredi harcadi")
	eq(sim.orders.size(), 0, "reddedilen siparis kuyruga girdi")

	# Butceyi (bakiye + kredi hatti) asan siparis de reddedilir.
	sim.credits = 10 - db.scenario.credit_limit
	check(not sim.apply_action({ "type": "order", "supplier": "earth",
		"items": { "struct": 10 } }), "butceyi asan siparis kabul edildi")
	sim.credits = credits

	# Gecerli siparis kredi harcar; transit sonunda doka varir, iskeleyi tutar
	# ve kargo ancak kenetlenme (dock_ticks) bitince aktarilir.
	sim.store["struct"] = 0
	check(sim.apply_action({ "type": "order", "supplier": "earth",
		"items": { "struct": 10 } }), "gecerli siparis reddedildi")
	lte(sim.credits, credits - 1, "siparis kredi harcamadi")
	var o: Sim.Order = sim.orders[sim.orders.size() - 1]
	for _i in s.transit_ticks:
		sim.step()
	eq(o.state, Sim.OrderState.DOCKING, "transit sonunda gemi yanasmaya baslamadi")
	eq(int(sim._occupied_berths().get(o.berth_module, 0)), 1, "yanasan gemi iskeleyi tutmuyor")
	var dock := db.scenario.capsule_dock_ticks
	gte(dock, 1, "yanasma suresi yok")
	for _i in dock - 1:
		sim.step()
	eq(sim.amount_of("struct"), 0, "kargo kenetlenme bitmeden aktarildi")
	sim.step()
	gte(sim.amount_of("struct"), 10, "kargo kenetlenme bitince aktarilmadi")
	stage_done("siparis_tavanlari")


## Depoya sigmayan kargo dokta bekler ve o liman KILITLENIR. Depo kapasitesi
## boylece bir sayi degil, zamanlama problemi olur.
func _test_port_locks_when_full() -> void:
	var db := ContentLoader.new().load_all()
	var sim := Sim.new(db)
	var s := db.get_supplier("earth")

	# Su kapasitesi baslangicta yalnizca kontrol modulunun kucuk tanki kadardir
	# ve zaten doludur; gelen su inecek yer bulamaz.
	eq(sim.amount_of("water"), sim.capacity_of("water"), "baslangicta su tanki dolu degil")
	check(sim.apply_action({ "type": "order", "supplier": "earth",
		"items": { "water": 100000 } }), "su siparisi verilemedi")
	for _i in s.transit_ticks + db.scenario.capsule_dock_ticks + 2:
		sim.step()
	check(sim.port_locked, "bosaltilamayan kargo limani kilitlemedi")

	# Iade inmemis malin yarisini verir (kargo ucreti yanar), limani bosaltir.
	var credits := sim.credits
	var stuck := sim.stuck_order()
	check(stuck != null, "kilitli limanda bekleyen siparis bulunamadi")
	var goods: int = stuck.cost - s.cargo_fee
	eq(sim.return_refund(stuck.id), goods / 2, "iade bedeli malin yarisi degil")
	check(sim.apply_action({ "type": "return_order", "order": stuck.id }),
		"siparis iade edilemedi")
	eq(sim.credits, credits + goods / 2, "iade malin yarisini vermedi")
	sim.step()
	check(not sim.port_locked, "iadeden sonra liman hala kilitli")

	# Kismen inmis siparis: yalnizca kalan malin yarisi geri gelir.
	var sim2 := Sim.new(db)
	check(sim2.apply_action({ "type": "order", "supplier": "earth",
		"items": { "water": 100000 } }), "ikinci su siparisi verilemedi")
	check(sim2.apply_action({ "type": "purge", "module": 1 }), "kontrol modulu bosaltilamadi")
	for _i in s.transit_ticks + db.scenario.capsule_dock_ticks + 2:
		sim2.step()
	var left: int = int(sim2.stuck_order().items["water"])
	eq(left, 100000 - sim2.capacity_of("water"), "bos tanka sigan kadar inmedi")
	eq(sim2.return_refund(sim2.stuck_order().id), left * int(s.prices["water"]) / 1000 / 2,
		"kismi iade inmis mali da odedi")
	stage_done("liman_kilidi")


## Para gercekten bir kisit mi? Referans kosu butceyi asmamali ama rahat da
## olmamali — asilirsa ekonomi anlamsiz, cok dar kalirsa oyun denenemez olur.
## Dokun ustte ve altta birer agzi var: ayni anda iki kargo yanasir, ucuncusu
## bekler. Dok sayisinda sinir yok (istasyon cok buyuyebilir).
func _test_two_port_dock() -> void:
	var db := ContentLoader.new().load_all()
	var sim := Sim.new(db)
	sim.apply_action({ "type": "auto_fluid", "resource": "propellant", "mode": "buy", "on": false })
	var s := db.get_supplier("earth")
	eq(db.get_module("docking").berths, 2, "dokun iki agzi yok")
	eq(db.get_module("docking").max_instances, -1, "dok sayisi sinirli")
	check(not db.get_module("docking").needs_free_side, "dok hala bos yan istiyor")
	eq(sim.berth_total(), 2, "tek dokla iki iskele yok")
	sim.credits = 100000000
	for _i in 3:
		check(sim.apply_action({ "type": "order", "supplier": "earth", "items": { "water": 100000 } }),
			"su siparisi verilemedi")
	for _i in s.transit_ticks + db.scenario.capsule_dock_ticks + 2:
		sim.step()
	var berthed := 0
	var waiting := 0
	var dock_id := 0
	for m in sim.modules:
		if m.def_id == "docking":
			dock_id = m.id
	for o in sim.orders:
		if o.state == Sim.OrderState.BERTHED:
			berthed += 1
			eq(o.berth_module, dock_id, "kargo dok disinda bir yere yanasti")
		elif o.state == Sim.OrderState.WAITING_BERTH:
			waiting += 1
	eq(berthed, 2, "tek doka iki kargo birden yanasmadi")
	eq(waiting, 1, "ucuncu kargo beklemiyor")
	stage_done("iki_agizli_dok")


## Otomatik su siparisi: su (stok + yoldaki) kapasitenin %20'sine inince
## depoyu dolduracak kadar, en ucuz acik hattan, kredinin yettigi kadar;
## esik ustunde tam bir roket dolusu sigip kredi yetiyorsa da.
func _test_auto_water() -> void:
	var db := ContentLoader.new().load_all()
	var sim := Sim.new(db)
	sim.apply_action({ "type": "auto_fluid", "resource": "propellant", "mode": "buy", "on": false })
	check(not sim.auto_water, "otomatik su baslangicta acik")
	sim.step()
	eq(sim.orders.size(), 0, "kapaliyken su ismarlandi")
	check(sim.apply_action({ "type": "auto_water", "on": true }), "otomatik su acilamadi")
	var cap := sim.capacity_of("water")
	# Esik ustunde siparis yok.
	sim.store["water"] = cap * 21 / 100
	sim.step()
	eq(sim.orders.size(), 0, "esik ustunde su ismarlandi")
	sim.store["water"] = cap * 20 / 100 - 1
	sim.step()
	eq(sim.orders.size(), 1, "kritik stokta su ismarlanmadi")
	var o: Sim.Order = sim.orders[0]
	eq(o.supplier_id, "earth", "tek acik hat Dunya degil")
	var payload_cap := db.get_supplier("earth").max_payload * 1000
	eq(int(o.items["water"]), mini(cap - cap * 20 / 100 + 1, payload_cap), "depoyu dolduracak kadar ismarlanmadi")
	sim.step()
	eq(sim.orders.size(), 1, "yoldaki su sayilmadi, ikinci siparis verildi")
	# Kredi yetmezse yettigi kadar.
	var poor := Sim.new(db)
	poor.apply_action({ "type": "auto_fluid", "resource": "propellant", "mode": "buy", "on": false })
	poor.apply_action({ "type": "auto_water", "on": true })
	poor.store["water"] = 0
	var earth := db.get_supplier("earth")
	gte(poor.capacity_of("water"), 3000, "test icin su kapasitesi az")
	poor.credits = earth.cargo_fee + int(earth.prices["water"]) * 2 - db.scenario.credit_limit
	poor.step()
	eq(poor.orders.size(), 1, "az krediyle su ismarlanmadi")
	if poor.orders.size() == 1:
		eq(int(poor.orders[0].items["water"]), 2000, "kredinin yettigi kadar su ismarlanmadi")
	eq(poor.credits, -db.scenario.credit_limit, "kredi hatti tam harcanmadi")
	var broke := Sim.new(db)
	broke.apply_action({ "type": "auto_fluid", "resource": "propellant", "mode": "buy", "on": false })
	broke.apply_action({ "type": "auto_water", "on": true })
	broke.store["water"] = 0
	broke.credits = earth.cargo_fee - db.scenario.credit_limit
	broke.step()
	eq(broke.orders.size(), 0, "kargo ucretine yetmeyen krediyle siparis verildi")
	# En ucuz hat toplam bedelle secilir: buyuk sipariste kilogrami ucuz Ay,
	# kucuk sipariste kargo ucreti dusuk Dunya kazanir.
	var moon := Sim.new(db)
	moon.apply_action({ "type": "auto_fluid", "resource": "propellant", "mode": "buy", "on": false })
	moon.unlocked["moon"] = true
	eq(String(moon.buy_plan("water", 300000).get("supplier", "")), "moon", "buyuk sipariste Ay secilmedi")
	eq(String(moon.buy_plan("water", 5000).get("supplier", "")), "earth", "kucuk sipariste Dunya secilmedi")
	moon.credits = 1000 - db.scenario.credit_limit
	check(moon.buy_plan("water", 300000).is_empty(), "kargo ucretine yetmeyen krediyle plan yapildi")
	# Ayar kayda girer.
	var loaded := Sim.from_dict(db, JSON.parse_string(JSON.stringify(sim.to_dict())))
	check(loaded != null and loaded.auto_water, "otomatik su ayari kayitta kayboldu")
	# Buyuk depo: cizginin (%80) altinda ve tam kapsul sigiyorsa ismarlanir.
	var big := Sim.new(db)
	big.apply_action({ "type": "auto_fluid", "resource": "propellant", "mode": "buy", "on": false })
	big.credits = 10000000
	for i in 6:
		_place_built(big, "truss")
		check(_place_built(big, "tank_water") != null, "su tanki konamadi")
	big.step()    # kapasite adimda yeniden hesaplanir
	big.apply_action({ "type": "auto_water", "on": true })
	var bcap := big.capacity_of("water")
	var full := big.full_load("earth", "water")
	eq(full, earth.max_payload * 1000, "roket dolusu su")
	var from := mini(bcap - full, bcap * 80 / 100 - 1)
	big.store["water"] = bcap * 80 / 100
	big.step()
	eq(big.orders.size(), 0, "cizginin ustunde ismarlandi")
	big.store["water"] = from
	big.step()
	eq(big.orders.size(), 1, "cizginin altinda ismarlanmadi")
	if big.orders.size() == 1:
		eq(int(big.orders[0].items["water"]), full, "tam roket dolusu ismarlanmadi")
	# Tam kapsul sigmiyorsa beklenir (ust sinir dar); kritikte sigan kadar.
	big.orders.clear()
	var hi := 75
	check(big.apply_action({ "type": "set_limit", "key": "water", "min": hi, "max": hi }), "su siniri konamadi")
	big.store["water"] = bcap * hi / 100 - full + 1
	check(big.store["water"] > bcap * 20 / 100, "test kritik esigin ustunde degil")
	big.step()
	eq(big.orders.size(), 0, "kapsul sigmadan ismarlandi")
	big.store["water"] = bcap * hi / 100 - full
	big.step()
	eq(big.orders.size(), 1, "kapsul sigdigi halde ismarlanmadi")
	big.orders.clear()
	big.apply_action({ "type": "set_limit", "key": "water", "min": 20, "max": 25 })
	big.store["water"] = bcap * 19 / 100
	big.step()
	eq(big.orders.size(), 1, "kritik stokta beklendi")
	big.orders.clear()
	check(big.apply_action({ "type": "set_limit", "key": "water", "min": 0, "max": 100 }), "su alisi kapatilamadi")
	big.store["water"] = 0
	big.step()
	eq(big.orders.size(), 0, "alt sinir 0 iken su ismarlandi")
	# Kredi tam kapsule yetmiyorsa beklenir; kritikte yettigi kadar.
	var thin := Sim.new(db)
	thin.apply_action({ "type": "auto_fluid", "resource": "propellant", "mode": "buy", "on": false })
	for i in 6:
		_place_built(thin, "truss")
		_place_built(thin, "tank_water")
	thin.step()
	thin.apply_action({ "type": "auto_water", "on": true })
	thin.store["water"] = thin.capacity_of("water") / 2
	thin.credits = earth.cargo_fee + int(earth.prices["water"]) * 10 - db.scenario.credit_limit
	thin.step()
	eq(thin.orders.size(), 0, "kritik degilken yarim roket ismarlandi")
	thin.store["water"] = thin.capacity_of("water") / 10
	thin.step()
	eq(thin.orders.size(), 1, "kritikte kredinin yettigi kadar ismarlanmadi")
	stage_done("oto_su")


## Alim kurali varistaki stoga bakar: tuketim hizliysa ayni anda birden cok
## kapsul yolda olur, tek tankli istasyonda da su bitmez.
func _test_water_pipeline() -> void:
	var db := ContentLoader.new().load_all()
	var sim := Sim.new(db)
	sim.credits = 100000000
	var ids: Array = ["tank_water", "tank_cryo", "tank_cryo", "tank_gas"]
	for n in [["fuel_depot", 12], ["o2_transfer", 4], ["electrolyzer", 4], ["solar", 26], ["battery", 34], ["radiator", 9]]:
		for _i in int(n[1]):
			ids.append(n[0])
	for id in ids:
		var m := Sim.StationModule.new()
		m.id = sim._next_id
		sim._next_id += 1
		m.def_id = id
		m.x = 300 + 20 * sim.modules.size()
		build_now(sim, m)
		sim.modules.append(m)
	sim._recalc_station()
	check(sim.apply_action({ "type": "auto_water", "on": true }), "otomatik su acilamadi")
	var cap := sim.capacity_of("water")
	var full := sim.full_load("earth", "water")
	# Tuketim bilinmiyorken eski kural: dolu depoya siparis yok.
	sim.store["water"] = cap
	check(sim._buy_want("water", 80, 100).is_empty(), "dolu depoda tuketim yokken su istendi")
	# Dort elektroliz dakikada 3,6 kg yakar: yol + yanasma boyunca yanacak kadari
	# depo doluyken de istenir.
	var lead: int = db.get_supplier("earth").transit_ticks + db.scenario.capsule_dock_ticks
	sim.use_rate = { "water": 3600 }
	gte(3600 * lead, cap, "deneme bos: yolda yanan su depodan az")
	eq(int(sim._buy_want("water", 80, 100).get("want", 0)), cap, "yolda yanacak su istenmedi")
	var high := 0
	for line in sim.buy_lines("water"):
		high = maxi(high, int(line))
	gte(high, cap, "alis cizgisi tuketimle yukselmedi")
	sim.use_rate = {}
	# Satis surecleri tuketim sayilmaz: satmak icin yakit alinmaz.
	sim.store["propellant"] = sim.capacity_of("propellant") / 2
	var f := Flow.new(sim)
	f.solve()
	gte(int(f.use_rates().get("water", 0)), 3600, "elektrolizin su tuketimi sayilmadi")
	check(not f.use_rates().has("propellant"), "yakit satisi tuketim sayildi")
	# Gercek kosu: ilk kapsuller geldikten sonra su hic bitmez.
	sim.store["water"] = 0
	sim.store["propellant"] = 0
	sim.run_ticks(700)
	var dry := 0
	var most := 0
	for _i in 600:
		sim.run_ticks(1)
		if sim.amount_of("water") < 3600:
			dry += 1
		most = maxi(most, sim.incoming_of("water"))
	eq(dry, 0, "hat kurulduktan sonra su bitti")
	gte(most, full * 2, "ayni anda birden cok kapsul yolda degil")
	lte(most, cap + 3600 * lead + full, "yoldaki su sinirsiz buyudu")
	stage_done("su_hatti")


func _port_base(db: ContentDb, tanks: int) -> Sim:
	var sim := Sim.new(db)
	sim.credits = 10000000
	for id in ["ship_port"] + range(tanks).map(func(_i): return "tank_water") + ["warehouse", "warehouse", "warehouse"]:
		var m := Sim.StationModule.new()
		m.id = sim._next_id
		sim._next_id += 1
		m.def_id = id
		m.x = 300 + 20 * sim.modules.size()
		build_now(sim, m)
		sim.modules.append(m)
	sim._recalc_station()
	return sim


## Yuk gemisi: liman kurulunca acilir, depo yariya inince buyuk ve ucuz yuk
## getirir, limana yanasir; kritik stokta yine kapsul cagrilir.
func _test_freighter() -> void:
	var db := ContentLoader.new().load_all()
	var bare := Sim.new(db)
	check(not bare.is_supplier_open("earth_ship"), "limansiz yuk gemisi acik")
	var sim := _port_base(db, 10)
	check(sim.is_supplier_open("earth_ship"), "limanla yuk gemisi acilmadi")
	check(not sim.is_supplier_open("moon_ship"), "Ay hatti kapaliyken Ay gemisi acik")
	sim.unlocked["moon"] = true
	check(sim.is_supplier_open("moon_ship"), "Ay hatti acikken Ay gemisi kapali")
	sim.unlocked.erase("moon")
	var cap := sim.capacity_of("water")
	for x in [["earth", "earth_ship"], ["moon", "moon_ship"]]:
		var most := sim.full_load(x[1], "water")
		check(sim.order_cost(x[1], { "water": most }) * 10 < sim.order_cost(x[0], { "water": sim.full_load(x[0], "water") }) \
			* (most / sim.full_load(x[0], "water")) * 8, "%s kapsulden belirgin ucuz degil" % x[1])
	sim.auto_water = true
	sim.store["water"] = cap * 6 / 10
	check(not sim._auto_water_order(), "depo yariya inmeden siparis verildi")
	for line in sim.buy_lines("water"):
		check(line <= cap / 2 + 1, "alis cizgisi yarinin ustunde: %d" % line)
	sim.store["water"] = cap / 2 - 1000
	check(sim._auto_water_order(), "depo yarida yuk gemisi cagrilmadi")
	var o: Sim.Order = sim.orders[-1]
	eq(o.supplier_id, "earth_ship", "su kapsulle geldi")
	eq(int(o.items["water"]), cap - sim.amount_of("water"), "gemi depoyu doldurmuyor")
	check(not sim._auto_water_order(), "gemi yoldayken ikinci siparis")
	# Gemi gec kalacaksa kritik stok kapsulle beslenir; varmak uzereyse beslenmez.
	sim.store["water"] = cap / 10
	o.arrive_tick = sim.tick + 10
	check(not sim._auto_water_order(), "gemi varmak uzereyken kapsul cagrildi")
	o.arrive_tick = sim.tick + 10000
	check(sim._auto_water_order(), "kritik stokta kapsul cagrilmadi")
	eq(sim.orders[-1].supplier_id, "earth", "kritik stokta kapsul gelmedi")
	# Liman agzini tutar; dok agzini degil.
	sim.orders = [o]
	o.arrive_tick = sim.tick
	sim._dock_orders()
	eq(o.state, Sim.OrderState.DOCKING, "yuk gemisi yanasmadi")
	check(db.get_module(sim.get_module(o.berth_module).def_id).port_area > 0, "yuk gemisi limana yanasmadi")
	# Depo bir gemi yukune yetmiyorsa kapsul kalir.
	var small := _port_base(db, 1)
	small.auto_water = true
	small.store["water"] = small.capacity_of("water") / 10
	check(small._auto_water_order(), "kucuk depoda siparis yok")
	eq(small.orders[-1].supplier_id, "earth", "kucuk depoya yuk gemisi geldi")
	# Bilesenler de gemiyle.
	sim.orders = []
	sim.auto_comp_buy = true
	for rid in Sim.COMPONENTS:
		sim.store[rid] = 0
	check(sim._auto_comp_order(), "bilesen siparisi yok")
	eq(sim.orders[-1].supplier_id, "earth_ship", "bilesenler yuk gemisiyle gelmedi")
	stage_done("yuk_gemisi")


## Agir kapsul arastirmasi: her seviye kapsulun yukunu iki katina cikarir.
func _test_heavy_capsule() -> void:
	var db := ContentLoader.new().load_all()
	var sim := Sim.new(db)
	var base := db.get_supplier("earth").max_payload
	var ship := sim.supplier_payload("earth_ship")
	for lv in 3:
		sim.research["itk_capsule"] = lv
		sim._effects_valid = false
		eq(sim.supplier_payload("earth"), base << lv, "kapsul yuku, seviye %d" % lv)
		eq(sim.supplier_payload("moon"), base << lv, "Ay kapsulu, seviye %d" % lv)
		eq(sim.supplier_payload("earth_ship"), ship, "arastirma yuk gemisini degistirdi")
	sim.credits = 1000000
	check(sim.apply_action({ "type": "order", "supplier": "earth", "items": { "water": base * 4000 } }), "x4 kapsul siparisi")
	check(not sim.apply_action({ "type": "order", "supplier": "earth", "items": { "water": base * 4000 + 1000 } }), "x4 ustu siparis")
	stage_done("agir_kapsul")


## Kredi hatti: bakiye limite kadar eksiye iner; borcun faizi yillik %50,
## her dakikanin borcundan birikir ve gun sonunda tahsil edilir.
func _test_credit_line() -> void:
	var db := ContentLoader.new().load_all()
	var limit := db.scenario.credit_limit
	eq(limit, 1000000, "kredi limiti 1 milyon degil")
	eq(db.scenario.credit_annual_permille, 1000, "yillik faiz %100 degil")
	var sim := Sim.new(db)
	sim.credits = 0
	eq(sim.spendable(), limit, "bos kasada kredi hatti kullanilamiyor")
	check(sim.apply_action({ "type": "order", "supplier": "earth", "items": { "struct": 10 } }),
		"kredi hattiyla siparis verilemedi")
	check(sim.credits < 0, "siparis bakiyeyi eksiye indirmedi")
	sim.credits = -limit + 100
	check(not sim.apply_action({ "type": "order", "supplier": "earth", "items": { "struct": 10 } }),
		"kredi limiti asildi")
	# Faiz: gun boyu 365.000 borc -> gunluk 365.000 * 1,0 / 365 = 1000.
	eq(sim.daily_interest(365000 * Fixed.TICKS_PER_DAY), 1000, "gunluk faiz hesabi")
	eq(sim.daily_interest(0), 0, "borcsuz faiz")
	var day := Sim.new(db)
	day.credits = -365000
	while day.tick % Fixed.TICKS_PER_DAY != Fixed.TICKS_PER_DAY - 1:
		day.step()
	day.credits = -365000
	day.debt_minutes = 365000 * (Fixed.TICKS_PER_DAY - 1)
	var before := day.credits
	day.step()
	eq(day.interest_last, 1000, "gun sonunda faiz tahsil edilmedi")
	eq(day.credits, before - 1000, "faiz bakiyeden dusmedi")
	eq(day.debt_minutes, 0, "faiz sayaci sifirlanmadi")
	eq(day.interest_per_day(), sim.daily_interest(366000 * Fixed.TICKS_PER_DAY), "gunluk faiz tahmini")
	# Arti bakiyede faiz yok.
	var rich := Sim.new(db)
	for _i in Fixed.TICKS_PER_DAY:
		rich.step()
	eq(rich.interest_total, 0, "arti bakiyeye faiz islendi")
	var loaded := Sim.from_dict(db, JSON.parse_string(JSON.stringify(day.to_dict())))
	check(loaded != null and loaded.interest_total == 1000, "faiz kaydi kayboldu")
	stage_done("kredi_hatti")


## Yorunge (docs/03 §4): hava yogunlugu her 40 km'de yariya iner; hedef
## irtifa ayarlanir, Dunya siparisi irtifayla pahalanir; itici yetmezse
## istasyon duser ve deorbit_altitude'da kosu biter.
func _test_orbit() -> void:
	var db := ContentLoader.new().load_all()
	var s := db.scenario
	var sim := Sim.new(db)
	var ref := s.drag_ref_altitude
	eq(sim.density_permille(ref), 1000, "ref irtifada yogunluk 1x degil")
	eq(sim.density_permille(ref + s.scale_height), 500, "bir olcek yukarida yarisi degil")
	eq(sim.density_permille(ref - s.scale_height), 2000, "bir olcek asagida iki kati degil")
	eq(sim.density_permille(ref - s.scale_height / 2), 1500, "ara deger dogrusal degil")
	# Hedef irtifa: adima yuvarlanir, sinirlara kisilir.
	eq(sim.target_altitude, s.thrust_setpoint, "varsayilan hedef irtifa")
	check(sim.apply_action({ "type": "set_altitude", "altitude": 455000 }), "hedef irtifa ayarlanamadi")
	eq(sim.target_altitude, 460000, "hedef irtifa adima yuvarlanmadi")
	sim.apply_action({ "type": "set_altitude", "altitude": 900000 })
	eq(sim.target_altitude, s.setpoint_max, "ust sinir")
	sim.apply_action({ "type": "set_altitude", "altitude": 100000 })
	eq(sim.target_altitude, s.setpoint_min, "alt sinir")
	# Fiyat: Dunya siparisi ref irtifadan her 100 km icin %20.
	sim.apply_action({ "type": "set_altitude", "altitude": ref + 100000 })
	eq(sim.supplier_price_permille("earth"), 1000 + s.price_permille_per_100km, "100 km yukarida carpan")
	eq(sim.supplier_price_permille("moon"), 1000, "Ay hatti irtifayla degisti")
	var items := { "struct": 10 }
	var base := db.order_cost("earth", items)
	eq(sim.order_cost("earth", items), Fixed.div_ceil(base * (1000 + s.price_permille_per_100km), 1000),
		"Dunya siparisi irtifayla pahalanmadi")
	var credits := sim.credits
	check(sim.apply_action({ "type": "order", "supplier": "earth", "items": items }), "siparis verilemedi")
	eq(credits - sim.credits, sim.order_cost("earth", items), "siparise irtifa fiyati yansimadi")
	var o: Sim.Order = sim.orders[sim.orders.size() - 1]
	eq(sim.return_refund(o.id), (base - db.get_supplier("earth").cargo_fee) * o.price_permille / 1000 / 2,
		"iade verildigi andaki fiyattan hesaplanmadi")
	# Itici sayisi ve dusus: iticisiz istasyon ~3 gunde duser, zaman durur.
	var idle := Sim.new(db)
	idle.step()
	eq(idle.thrusters_needed(), Fixed.div_ceil(idle.drag_per_tick, idle.thrust_unit()), "gereken itici sayisi")
	eq(idle.thrust_per_tick, 0, "iticisiz istasyonda itki var")
	var t := 0
	while not idle.deorbited and t < Fixed.TICKS_PER_DAY * 10:
		idle.step()
		t += 1
	check(idle.deorbited, "iticisiz istasyon yorungeden dusmedi")
	gte(t, Fixed.TICKS_PER_DAY * 2, "iticisiz istasyon 2 gunden once dustu")
	lte(t, Fixed.TICKS_PER_DAY * 4, "iticisiz istasyon 4 gunde dusmedi")
	lte(idle.altitude, s.deorbit_altitude, "dusen istasyon esigin ustunde")
	var frozen := idle.tick
	idle.step()
	eq(idle.tick, frozen, "dusen istasyonda zaman ilerledi")
	var loaded := Sim.from_dict(db, JSON.parse_string(JSON.stringify(idle.to_dict())))
	check(loaded != null and loaded.deorbited, "dusus kayitta kayboldu")
	_test_small_tank_fuel(db)
	_test_thrust_burn(db)
	stage_done("yorunge")


## Yakit tanki ve uretimi olmayan us: 5 kg'lik depoyla da yakit kendiliginden
## alinir, itici calisir ve istasyon hedef irtifada kalir.
func _test_small_tank_fuel(db: ContentDb) -> void:
	var sim := Sim.new(db)
	var fuel := ContentDb.THRUST_RESOURCE
	_place_built(sim, "truss")
	check(_place_built(sim, "thruster") != null, "itici konamadi")
	eq(sim.amount_of(fuel), 0, "baslangic deposu bos degil")
	check(sim.fluid_auto_buy(fuel), "kucuk depoda yakit alimi kapali")
	sim.credits = 100000000
	for _i in 10 * Fixed.TICKS_PER_DAY:
		sim.step()
	check(not sim.deorbited, "yakit tanki olmayan us dustu")
	eq(sim.altitude, sim.target_altitude, "yakit tanki olmayan us hedefte kalmadi")
	# Depo modulu yoksa yakit satilmaz, alim depoyu doldurur; tank gelince satilir.
	var cap := sim.capacity_of(fuel)
	sim.orders.clear()
	sim.store[fuel] = 0
	eq(int(sim.fluid_order_plan(fuel).get("amount", 0)), cap, "alim kucuk depoyu doldurmuyor")
	sim.store[fuel] = cap
	eq(sim.sellable(fuel), 0, "depo modulu yokken yakit satiliyor")
	check(sim.apply_action({ "type": "set_limit", "key": "r:" + fuel, "min": 5, "max": 20 }), "yakit siniri konamadi")
	eq(sim.sellable(fuel), 0, "sinir konunca depo modulu yokken yakit satiliyor")
	check(sim.apply_action({ "type": "set_limit", "key": "r:" + fuel, "min": 0, "max": 20 }), "yakit alimi kapatilamadi")
	sim.store[fuel] = 0
	check(not sim.fluid_auto_buy(fuel), "alim kapaliyken aciliyor")
	_place_built(sim, "truss")
	check(_place_built(sim, "tank_cryo") != null, "yakit tanki konamadi")
	sim.step()
	cap = sim.capacity_of(fuel)
	sim.store[fuel] = cap
	eq(sim.sellable(fuel), cap - cap * 20 / 100, "tank varken yakit satilmiyor")


## Iticiler yalniz calisirken yakar: yukselirken ve alcalirken tam guc,
## hedefte suruklemeyi karsilayacak kadar kisik; yakit itkiyle orantili.
func _test_thrust_burn(db: ContentDb) -> void:
	var sim := Sim.new(db)
	_place_built(sim, "truss")
	var th := _place_built(sim, "thruster")
	check(th != null, "itici konamadi")
	if th == null:
		return
	var fuel := ContentDb.THRUST_RESOURCE
	var prop := db.get_module("thruster").thrust_propellant
	sim.store[fuel] = sim.capacity_of(fuel)
	sim.step()
	var unit := sim.thrust_unit()
	var tgt := sim.target_altitude
	# Yukselis: hedef cok yukarida, itici tam guc calisir.
	sim.apply_action({ "type": "set_altitude", "altitude": db.scenario.setpoint_max })
	sim.altitude = sim.target_altitude - 50 * unit
	var before := sim.amount_of(fuel)
	sim.step()
	eq(th.pace, 1000, "yukselirken itici tam guc degil")
	lte(absi(sim.thrust_used - unit), 1, "yukselirken itki tam degil")
	eq(before - sim.amount_of(fuel), prop, "yukselirken tam yakit yanmadi")
	# Alcalis: hedef asagida, itici ters yonde tam guc.
	sim.apply_action({ "type": "set_altitude", "altitude": db.scenario.setpoint_min })
	sim.altitude = sim.target_altitude + 50 * unit
	var high := sim.altitude
	before = sim.amount_of(fuel)
	sim.step()
	lte(absi(sim.thrust_used + unit), 1, "alcalirken itici ters yonde tam guc degil")
	eq(before - sim.amount_of(fuel), prop, "alcalirken yakit yanmadi")
	lte(absi(sim.altitude - (high - sim.drag_per_tick - unit)), 2, "alcalis suruklemeyle itkinin toplami degil")
	# Hedefte: itki suruklemeye esit, irtifa sabit, yakit itkiyle orantili.
	sim.apply_action({ "type": "set_altitude", "altitude": tgt })
	sim.altitude = tgt
	before = sim.amount_of(fuel)
	var used := 0
	for _i in 600:
		sim.step()
		used += sim.thrust_used
		eq(sim.altitude, tgt, "hedefte irtifa kaydi")
	eq(used, sim.drag_per_tick * 600, "hedefte itki suruklemeden farkli")
	var burned := before - sim.amount_of(fuel)
	lte(absi(burned - used * prop / unit), 600 * prop / unit + 1, "hedefte yakit itkiyle orantili degil")
	check(burned < prop * 600 / 4, "hedefte iticiler tam guc yakti")
	eq(th.state, Sim.ModuleState.RUNNING, "hedefte kisik itici calisiyor gorunmuyor")
	# Surukleme yoksa hedefte hic yakit yanmaz.
	db.scenario.drag_factor_milli = 0
	sim._touched = true    # icerik kosu ortasinda degisti
	before = sim.amount_of(fuel)
	sim.step()
	eq(sim.amount_of(fuel), before, "suruklemesiz hedefte yakit yandi")
	eq(th.state, Sim.ModuleState.IDLE, "suruklemesiz hedefte itici calisiyor")


## Yakit Unitesi: dolu O2 uretimi durdurmaz (fazlasi atilir); yakit deposu
## dolunca yalniz oksijen uretir; ikisi de doluysa durur. Metan Unitesi
## oksijeni disaridan ister ya da secenekle kendisi uretir.
func _test_gas_lock() -> void:
	var db := ContentLoader.new().load_all()
	var sim := Sim.new(db)
	_place_built(sim, "truss")
	_place_built(sim, "tank_gas")
	_place_built(sim, "tank_cryo")
	var fu := _place_built(sim, "electrolyzer")
	for id in ["solar", "solar", "solar", "solar", "battery", "battery", "radiator", "radiator"]:
		sim._spawn_built(id, 1000 + sim._next_id * 20, 0)
	sim.step()
	var p := db.get_module("electrolyzer").process
	check(p.fallback != null and not p.outputs.has("h2") and p.outputs.has("propellant"), "yakit unitesi tarifi")
	sim.store["water"] = 100000
	sim.store["o2"] = sim.capacity_of("o2")
	sim.step()
	gte(fu.pace, 1, "dolu O2 yakit unitesini durdurdu")
	check(not fu.alt, "yakit yerken yedek surec secildi")
	# Yakit dolu: yedek surec (yalniz O2).
	sim.store["o2"] = 0
	sim.store["propellant"] = sim.capacity_of("propellant")
	sim.step()
	gte(fu.pace, 1, "yakit dolu iken oksijen uretimi baslamadi")
	check(fu.alt and not sim.proc_of(fu).outputs.has("propellant"), "yedek surec yakit uretiyor")
	# Ikisi de dolu: durur, sorun yakit.
	sim.store["o2"] = sim.capacity_of("o2")
	sim.step()
	eq(fu.stall_reason, Sim.StallReason.OUTPUT_FULL, "ikisi doluyken calisiyor")
	eq(sim.stall_items(fu), ["propellant"], "depo dolu sebebi yakit degil")
	sim.store["water"] = 0
	sim.store["propellant"] = 0
	sim.auto_water = false
	sim.step()
	eq(fu.stall_reason, Sim.StallReason.INPUT, "susuz calisiyor")
	eq(sim.stall_items(fu), ["water"], "girdi yok sebebi su degil")
	check(db.get_resource("h2") == null, "hidrojen hala kaynak")
	# Metan Unitesi: oksijen kaynagi denetimi ve kendi oksijeni secenegi.
	var s2 := Sim.new(db)
	s2.research["itk_methane"] = 1
	s2.ever_built["refinery"] = true
	_place_built(s2, "truss")
	var me := _place_built(s2, "methane_plant")
	eq(s2.o2_source_state(me), 2, "kaynaksiz metan uyarmadi")
	var fu2 := _place_built(s2, "electrolyzer")
	eq(s2.o2_source_state(me), 0, "yakit unitesi metana yetmedi")
	var me2 := _place_built(s2, "methane_plant")
	eq(s2.o2_source_state(me), 1, "iki metana tek yakit unitesi yeterli sayildi")
	check(s2.apply_action({ "type": "set_option", "module": me2.id, "on": true }), "secenek acilamadi")
	eq(s2.o2_source_state(me2), 0, "kendi oksijenini ureten metan uyardi")
	eq(s2.o2_source_state(me), 0, "secenekten sonra oksijen yetmedi")
	check(not s2.apply_action({ "type": "set_option", "module": fu2.id, "on": true }), "seceneksiz module secenek acildi")
	eq(s2.proc_of(me2).inputs.has("o2"), false, "secenek surec oksijen istiyor")
	var back := Sim.from_dict(db, JSON.parse_string(JSON.stringify(s2.to_dict())))
	check(back.get_module(me2.id).opt and not back.get_module(me.id).opt, "secenek kayittan donmedi")
	stage_done("gaz_kilidi")


## Girdi kaynagi: Metan Unitesi rafineri kurulana kadar gizli; kurmadan once
## stokta olmayan, uretilmeyen, gelmeyen girdiler eksik sayilir.
func _test_input_source() -> void:
	var db := ContentLoader.new().load_all()
	var sim := Sim.new(db)
	sim.research["itk_methane"] = 1
	check(sim.module_hidden("methane_plant") and not sim.unlock_near("methane_plant"), "metan rafinerisiz gorunuyor")
	sim.ever_built["refinery"] = true
	check(not sim.module_hidden("methane_plant") and sim.module_unlocked("methane_plant"), "rafineriden sonra metan gizli")
	check(not sim.module_hidden("refinery"), "gizlenmeyen modul gizli")
	_place_built(sim, "truss")
	for rid in ["water", "carbon", "o2"]:
		sim.store[rid] = 0
	sim.orders.clear()
	eq(sim.missing_inputs("methane_plant"), ["water", "carbon", "o2"], "eksik girdiler")
	sim.store["carbon"] = 1
	eq(sim.missing_inputs("methane_plant"), ["water", "o2"], "stoktaki karbon eksik sayildi")
	var el := _place_built(sim, "electrolyzer")
	check(el != null, "yakit unitesi yerlesmedi")
	sim.store["carbon"] = 1    # yerlestirme adimi depo sinirini uygular
	eq(sim.missing_inputs("methane_plant"), ["water"], "yakit unitesi oksijen kaynagi sayilmadi")
	check(Sim.proc_makes(db.get_module("refinery").process, "carbon"), "rafineri karbon uretmiyor")
	eq(sim.missing_inputs("truss"), [], "surecsiz modulde eksik girdi")
	var buys := false
	for sid in db.suppliers.keys():
		if db.get_supplier(String(sid)).sells("water") and sim.is_supplier_open(String(sid)):
			buys = true
	eq(sim.can_buy("water"), buys, "satin alma denetimi")
	stage_done("girdi_kaynagi")


## Satis rezervi: yakit satan surecler (ikmal kolu, romorkor) yakitin %10'unu
## depoda birakir; itici icin yakit kalir.
func _test_sale_reserve() -> void:
	var db := ContentLoader.new().load_all()
	var sim := Sim.new(db)
	sim.step()
	var p := db.get_module("fuel_depot").process
	eq(p.reserve_permille, 100, "ikmal kolunda rezerv yok")
	eq(db.get_module("tug").process.reserve_permille, 100, "romorkorde rezerv yok")
	for id in ["solar", "solar", "solar", "battery", "battery", "radiator", "radiator", "tank_cryo", "fuel_depot"]:
		sim._spawn_built(id, 1000 + sim._next_id * 20, 0)
	sim._recalc_station()
	sim.fluid_limits["propellant"] = { "buy": 0, "sell": 100, "auto_buy": false, "auto_sell": false }
	var cap := sim.capacity_of("propellant")
	sim.store["propellant"] = cap / 5
	sim.altitude = sim.target_altitude
	var depot: Sim.StationModule = sim.modules.back()
	sim.step()
	gte(depot.pace, 1, "rezerv ustunde satis durdu: %d" % depot.stall_reason)
	sim.run_ticks(3 * Fixed.TICKS_PER_DAY)
	eq(depot.stall_reason, Sim.StallReason.RESERVE, "rezerve inince satis durmadi")
	gte(sim.amount_of("propellant"), cap / 10 - int(p.inputs["propellant"]), "rezerv bozularak satildi")
	stage_done("rezerv")


## Kasa defteri: her para akisi kategorisiyle bugune yazilir, gun donunce yeni
## gun acilir, 7 gunden eskisi duser, kayda girer.
func _test_ledger() -> void:
	var db := ContentLoader.new().load_all()
	db.scenario.drag_factor_milli = 0    # 9 gun kosar; iticisiz istasyon duserdi
	var sim := Sim.new(db)
	sim.step()
	var items := { "struct": 5 }
	var cost := sim.order_cost("earth", items)
	check(sim.apply_action({ "type": "order", "supplier": "earth", "items": items }), "siparis verilemedi")
	# Mal ve tasima ayri kalemdir; ikisi birlikte odenen bedeldir.
	var freight := Fixed.div_ceil(db.get_supplier("earth").cargo_fee * sim.supplier_price_permille("earth"), 1000)
	eq(int(sim.ledger_totals(1).get("freight_comp", 0)), -freight, "kapsul ucreti tasima kalemine yazilmadi")
	eq(int(sim.ledger_totals(1).get("order_comp", 0)), -(cost - freight), "bilesen siparisi kendi kalemine yazilmadi")
	eq(int(sim.haul_totals(1).get("freight_comp", 0)), 1, "tasima sayaci seferi saymadi")
	eq(int(sim.haul_totals(1).get("freight_comp:kg", 0)), db.order_launch(items), "tasima sayaci agirligi yazmadi")
	check(Sim.CAPITAL_BOOKS.has("freight_comp"), "bilesen tasimasi isletme giderine sayiliyor")
	sim.credits = -500000
	sim.run_ticks(Fixed.TICKS_PER_DAY)
	var interest := int(sim.ledger_totals().get("interest", 0))
	check(interest < 0, "faiz deftere yazilmadi")
	eq(-interest, sim.interest_total, "defterdeki faiz odenene esit degil")
	gte(sim.ledger.size(), 2, "gun donunce yeni gun acilmadi")
	eq(int(sim.ledger_totals(1).get("order_comp", 0)), 0, "dunku siparis bugune yazili")
	eq(int(sim.haul_totals(1).get("freight_comp", 0)), 0, "dunku sefer bugune yazili")
	eq(int(sim.haul_totals().get("freight_comp", 0)), 1, "dunku sefer haftadan dustu")
	# Satis geliri modul adiyla yazilir.
	sim._book("sale:fuel_depot", 1140)
	eq(int(sim.ledger_totals(1).get("sale:fuel_depot", 0)), 1140, "satis deftere yazilmadi")
	var loaded := Sim.from_dict(db, JSON.parse_string(JSON.stringify(sim.to_dict())))
	eq(loaded.ledger_totals(), sim.ledger_totals(), "defter kayitta bozuldu")
	eq(loaded.haul_totals(), sim.haul_totals(), "tasima sayaci kayitta bozuldu")
	sim.run_ticks(Fixed.TICKS_PER_DAY * 8)
	lte(sim.ledger.size(), Sim.LEDGER_DAYS, "defter 7 gunden uzun")
	eq(int(sim.ledger_totals().get("order_comp", 0)), 0, "8 gun onceki siparis dusmedi")
	eq(int(sim.haul_totals().get("freight_comp", 0)), 0, "8 gun onceki sefer dusmedi")
	stage_done("kasa_defteri")


## Kalkis agirligi (docs/05, 2026-12-31 karar 6): yapi elemani agir, mekanizma
## orta, elektronik hafif. Kapsul agirlikla dolar; buyuk siparis kapsullere
## bolunur, tasima bedeli kalemlere agirlik payiyla yazilir.
func _test_launch_weight() -> void:
	var db := ContentLoader.new().load_all()
	var sim := Sim.new(db)
	sim.credits = 10000000
	var kg := {}
	for rid in Sim.COMPONENTS:
		kg[rid] = db.order_launch({ rid: 1 })
	check(int(kg["struct"]) > int(kg["mech"]) and int(kg["mech"]) > int(kg["elec"]),
		"agirlik sirasi yapi > mekanizma > elektronik degil: %s" % str(kg))
	var load := sim.supplier_payload("earth")
	for rid in Sim.COMPONENTS:
		eq(sim.full_load("earth", rid), load / int(kg[rid]), "%s icin tam kapsul yanlis" % rid)
	check(sim.full_load("earth", "elec") >= 10 * sim.full_load("earth", "struct"),
		"kapsule elektronik yapi elemanindan cok fazla sigmiyor")
	# Kapsul agirlikla sinirlanir: tam dolu gider, bir fazlasi gitmez.
	var full := sim.full_load("earth", "struct")
	check(not sim.apply_action({ "type": "order", "supplier": "earth", "items": { "struct": full + 1 } }),
		"kapsul tasiyabileceginden agir yukle kalkti")
	check(sim.apply_action({ "type": "order", "supplier": "earth", "items": { "struct": full } }),
		"tam dolu kapsul verilemedi")
	# Gemi ambari hacimle dolar; kalkis agirligi onu degistirmez.
	eq(db.order_payload({ "struct": 1 }), db.get_resource("struct").payload, "ambar hacmi kalkis agirligina baglandi")
	# Buyuk siparis kapsullere bolunur: hicbiri siniri asmaz, toplam korunur.
	var big := { "struct": 122, "mech": 37, "elec": 36 }
	var caps: Array = sim.capsule_split("earth", big)
	eq(caps.size(), Fixed.div_ceil(db.order_launch(big), load), "kapsul sayisi agirliga gore degil")
	var sum := {}
	for c in caps:
		lte(db.order_launch(c), load, "bolunen kapsul siniri asti")
		for rid in (c as Dictionary).keys():
			sum[rid] = int(sum.get(rid, 0)) + int(c[rid])
	eq(sum, big, "bolunen siparisin toplami degisti")
	check((caps[0] as Dictionary).has("elec") and (caps[0] as Dictionary).has("struct"),
		"ilk kapsul karisik degil: %s" % str(caps[0]))
	eq(sim.capsule_split("earth", {}), [], "bos siparis kapsul cikardi")
	# Dokum: mal + tasima = toplam; tasima agirlik payiyla, en cogu yapi elemanina.
	var b: Dictionary = sim.blocks_breakdown(big)
	eq(int(b["trips"]), caps.size(), "dokumdeki sefer sayisi bolmeyle ayni degil")
	eq(int(b["kg"]), db.order_launch(big), "dokumdeki agirlik yanlis")
	eq(int(b["goods"]) + int(b["freight"]), int(b["total"]), "mal + tasima toplami tutmuyor")
	eq(int(b["total"]), sim.blocks_value(big), "dokum toplami tahmini bedelle ayni degil")
	var goods := 0
	var freight := 0
	var by := {}
	for row in b["rows"]:
		goods += int(row["goods"])
		freight += int(row["freight"])
		by[row["rid"]] = row
	eq(goods, int(b["goods"]), "kalemlerin mal toplami tutmuyor")
	eq(freight, int(b["freight"]), "kalemlerin tasima toplami tutmuyor")
	check(int(by["struct"]["freight"]) > int(by["struct"]["goods"]), "yapi elemaninin tasimasi malindan ucuz")
	check(int(by["elec"]["freight"]) < int(by["elec"]["goods"]), "elektronigin tasimasi malindan pahali")
	# Kapsuller sirayla ismarlanir: odenen, dokumun toplamidir.
	var before := sim.credits
	for c in caps:
		check(sim.apply_action({ "type": "order", "supplier": "earth", "items": c }), "bolunen kapsul verilemedi")
	eq(before - sim.credits, int(b["total"]), "kapsullerin bedeli dokumden farkli")
	stage_done("kalkis_agirligi")


## Modulu ilk uygun hucreye koyar ve kurulmus sayar (testin konusu insaat degil).
func _place_built(sim: Sim, def_id: String) -> Sim.StationModule:
	for r in range(1, 6):
		for y in range(-r, r + 1):
			for x in range(-r, r + 1):
				if sim.place_error(x, y, def_id) == Sim.PlaceError.OK:
					sim.apply_action({ "type": "place", "x": x, "y": y, "module": def_id })
					sim.apply_action({ "type": "commit" })
					var m := sim.module_at(x, y)
					build_now(sim, m)
					return m
	return null


func _test_budget_is_binding() -> void:
	var db := ContentLoader.new().load_all()
	var goal := FuelGoal.new()
	var sim := goal.run(db, SliceSolution.build(true), MAX_TICKS)
	check(goal.reached, "referans kosu yakit hedefine ulasamadi — butce testi anlamsiz olur")
	gte(sim.credits, 0, "kredi negatife dustu")

	var spent := db.scenario.start_credits - sim.credits
	gte(spent, db.scenario.start_credits / 2,
		"referans kosu butcenin yarisini bile harcamiyor — para kisit degil")
	lte(spent, db.scenario.start_credits, "referans kosu butceyi asti")
	stage_done("butce")


## Ay tedarik hatti (docs/09): pencere tarihte acilir, tek seferlik yatirimla
## hat acilir, gec kalan daha pahali oder; acilmamis hatta siparis verilemez.
func _test_moon_line() -> void:
	var db := ContentLoader.new().load_all()
	var moon := db.get_supplier("moon")
	check(moon != null and moon.needs_invest(), "Ay tedarikcisi yok ya da bastan acik")
	if moon == null:
		return
	var earth := db.get_supplier("earth")
	check(moon.prices.get("water", 0) < earth.prices.get("water", 0), "Ay suyu Dunya'dan ucuz degil")

	var sim := Sim.new(db)
	sim.credits = 1000000    # bedel kisiti bu asamanin konusu degil
	var water := { "water": 100000 }
	check(not sim.is_supplier_open("moon"), "Ay hatti bastan acik")
	check(not sim.apply_action({ "type": "order", "supplier": "moon", "items": water }),
		"acilmamis Ay hattina siparis verildi")
	eq(sim.invest_cost("moon"), -1, "pencere acilmadan yatirim bedeli var")
	check(not sim.apply_action({ "type": "invest", "supplier": "moon" }), "pencere acilmadan yatirim yapildi")

	sim.tick = moon.opens_tick
	eq(sim.invest_cost("moon"), moon.invest_credits, "pencere acilinca bedel taban degil")
	sim.tick = moon.opens_tick + moon.late_step_ticks * 2
	eq(sim.invest_cost("moon"), moon.invest_credits + 2 * moon.late_step_credits, "gec kalana zam binmedi")

	var before := sim.credits
	check(sim.apply_action({ "type": "invest", "supplier": "moon" }), "pencere acikken yatirim yapilamadi")
	eq(before - sim.credits, moon.invest_credits + 2 * moon.late_step_credits, "yatirim bedeli yanlis dustu")
	check(sim.is_supplier_open("moon"), "yatirimdan sonra hat acilmadi")
	check(not sim.apply_action({ "type": "invest", "supplier": "moon" }), "acik hatta ikinci kez yatirim yapildi")

	# Hat acikken siparis verilir; Ay'in transit suresi boyunca yolda kalir,
	# sonunda doka varir. (Baslangic tanki dolu: inip inmemesi depo isidir.)
	check(sim.apply_action({ "type": "order", "supplier": "moon", "items": { "water": 1000 } }), "acik Ay hattina siparis verilemedi")
	var order: Sim.Order = sim.orders[sim.orders.size() - 1]
	eq(order.arrive_tick, sim.tick + moon.transit_ticks, "Ay siparisinin varis suresi yanlis")
	for _i in moon.transit_ticks - 1:
		sim.step()
	eq(order.state, Sim.OrderState.TRANSIT, "Ay siparisi transit bitmeden vardi")
	sim.step()
	sim.step()
	check(order.state != Sim.OrderState.TRANSIT or not sim.orders.has(order), "Ay siparisi transit sonunda varmadi")

	# Acik hat kayda girer.
	var back := Sim.from_dict(db, sim.to_dict())
	check(back.is_supplier_open("moon"), "acik Ay hatti kayittan geri gelmedi")
	stage_done("ay_hatti")


## Insaatin kasaya yuku: ucuz insaat hic sorulmaz; pahali insaat bakiye ve
## isletme gelirinin BUILD_PAYBACK_DAYS gunluk kismini asarsa sorulur. Depodaki
## yapi taslari once kullanilir; yatirim kalemleri isletme gelirine katilmaz.
func _test_build_burden() -> void:
	var db := ContentLoader.new().load_all()
	var sim := Sim.new(db)
	var small: Dictionary = db.get_module("solar").cost
	var big: Dictionary = db.get_module("foundry_3").cost
	var b := sim.build_burden(small)
	check(not bool(b["heavy"]), "ucuz insaat soruldu: %s" % str(b))
	b = sim.build_burden(big)
	check(bool(b["heavy"]) and int(b["after"]) < 0, "bakiyeyi asan pahali insaat sorulmadi: %s" % str(b))
	# Depoda yeterince yapi tasi varsa satin alinacak bir sey yok.
	var stock := sim.store.duplicate()
	for rid in big.keys():
		sim.store[rid] = int(big[rid])
	eq(int(sim.build_burden(big)["cash"]), 0, "depodaki yapi taslari bedele sayildi")
	sim.store = stock
	# Isletme geliri gunde 200 bin: 20 gunde karsilanir, sorulmaz.
	sim.ledger = [{ "sale:test": 200000 }]
	eq(sim.operating_per_day(), 200000, "isletme geliri yanlis")
	check(not bool(sim.build_burden(big)["heavy"]), "gelirin karsiladigi insaat soruldu")
	# Bilesen alimi ve yatirim isletme gelirine girmez.
	sim.ledger = [{ "sale:test": 10000, "order_comp": -900000, "invest": -50000, "wages": -4000 }]
	eq(sim.operating_per_day(), 6000, "yatirim kalemleri isletme gelirine girdi")
	# Siradan kaldirilan modulun alinmayacak yapi taslari.
	check(sim.apply_action({ "type": "attach", "parent": 1, "dir": "e", "module": "truss" }), "omurga takilamadi")
	check(sim.apply_action({ "type": "commit" }), "onaylanamadi")
	var m := sim.get_module(3)
	for rid in sim.store.keys():
		if db.block_order.has(rid):
			sim.store[rid] = 0
	var freed := sim.shortfall_freed(m.id)
	eq(freed, m.bill_left(db.get_module("truss").cost), "kaldirilinca alinmayacak yapi taslari yanlis")
	stage_done("insaat_yuku")
