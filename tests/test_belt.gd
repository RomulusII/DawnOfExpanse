extends TestCase
## Gunes Kusagi (docs/05): GEO'daki guc ussu. Yer, kurulum, us tipi, dizi ve
## aktarim zinciri, verim bilimi, gelir, enerji hedefi, ikmal ve kayit.

const LIMIT := 20000
const KIT := { "struct": 30, "mech": 20, "elec": 12 }


func expected_stages() -> Array[String]:
	return ["yer", "kurulum", "yerlesim", "zincir", "gelir", "hedef", "ikmal", "alici", "kayit"]


func run() -> void:
	_test_site()
	_test_found()
	_test_chain()
	_test_income()
	_test_goal()
	_test_supply()
	_test_receiver()
	_test_save()


## Sayilari sabit icerik: denge ayari testi bozmasin.
func _db() -> ContentDb:
	var db := ContentLoader.new().load_all()
	db.scenario.drag_factor_milli = 0
	db.scenario.energy_price = 12000
	db.scenario.energy_floor = 300
	db.scenario.energy_half_mw = 5000
	db.scenario.energy_eff = 300
	return db


func _world(db: ContentDb) -> Sim:
	var sim := Sim.new(db)
	sim.credits = 10000000
	sim.research["kes_spec_water"] = 1
	sim.research["enj_sps"] = 1
	sim._effects_valid = false
	sim._spawn_built("warehouse_2", 40, 40)
	sim._recalc_station()
	for rid in ["struct", "mech", "elec"]:
		sim.store[rid] = sim.capacity_of(rid)
	give_port(sim)
	return sim


## Safak'ta bosta, tanki dolu kollu gemi.
func _ship(sim: Sim) -> Sim.Ship:
	var sh := Sim.Ship.new()
	sh.id = sim._next_ship_id
	sim._next_ship_id += 1
	sh.design = sim.content.get_variant("core_ship", "mk1").design.duplicate(true)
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


## Yolculuksuz guc ussu: gemi kurar ve cekilir; dizi ve aktarim modulleri
## dogrudan konur (zincirin hesabi icin).
func _belt(sim: Sim, arrays: int, beams: int) -> Sim:
	var sh := _ship(sim)
	sh.target = "geo"
	sim._found_outpost(sh)
	sim.ships.erase(sh)
	var o: Sim = sim.outposts[sim.outposts.size() - 1]
	for i in arrays:
		o._spawn_built("sps_array", 100 + i * 3, 0)
	for i in beams:
		o._spawn_built("sps_beam", 100 + i * 3, 10)
	o._recalc_station()
	return o


func _test_site() -> void:
	var db := _db()
	eq(db.power_sites.size(), 1, "tek guc yeri (GEO) yok")
	var t := db.get_target("geo")
	check(t != null and t.power, "GEO bir guc yeri degil")
	if t == null:
		return
	check(db.nea_targets().find(t) < 0, "guc yeri asteroit adaylarina karisti")
	eq(t.root, "belt_core", "GEO'nun koku Kusak Cekirdegi degil")
	# Pencere hep acik, delta-v sabit.
	for at in [0, 500, 1439, 100000]:
		check(t.is_green(at), "GEO penceresi kapali: %d" % at)
		eq(t.dv_at(at), t.dv_min, "GEO'nun delta-v'si zamanla degisiyor")
	# Bilimle acilir: once haritada yok, gemi gitmez.
	var sim := Sim.new(db)
	eq(sim.visible_power_sites(), [], "arastirilmadan guc yeri gorunuyor")
	var sh := _ship(sim)
	check(not sim.apply_action({ "type": "launch", "ship": sh.id, "target": "geo", "deliver": KIT }),
		"arastirilmadan GEO'ya gidildi")
	sim.research["enj_sps"] = 1
	sim._effects_valid = false
	eq(sim.visible_power_sites(), [t], "arastirilinca guc yeri gorunmedi")
	check(not sim.visible_targets().has(t), "guc yeri asteroit listesinde")
	# Moduller: dizi ve aktarim yalniz guc ussunde; boylar x10.
	var a := db.get_module("sps_array")
	var b := db.get_module("sps_beam")
	check(a != null and a.array_mw == 1000 and a.sites == (["power"] as Array[String]), "Gunes Dizisi 1 GW degil ya da yeri yanlis")
	check(b != null and b.beam_mw == 10000 and b.sites == (["power"] as Array[String]), "Aktarim Modulu 10 GW degil ya da yeri yanlis")
	eq(db.get_module("sps_array_4").array_mw, 1000000, "Devasa dizi 1 TW degil")
	eq(db.get_module("sps_beam_4").beam_mw, 10000000, "Devasa aktarim 10 TW degil")
	check(db.get_module("sps_yard") == null, "Gunes Uydusu Hatti hala icerikte")
	check(not a.complex and not b.complex, "guc ussu modulu insan isi istiyor (uste insan yok)")
	stage_done("yer")


## Kollu gemi GEO'ya gider, ussu kurar ve doner: us tipi, kok, kapsul iskelesi.
func _test_found() -> void:
	var db := _db()
	var sim := _world(db)
	var sh := _ship(sim)
	var t := db.get_target("geo")
	check(sim.apply_action({ "type": "launch", "ship": sh.id, "target": "geo", "deliver": KIT }),
		"kollu gemi GEO'ya gonderilemedi")
	var left := sim.tick
	_run_until(sim, func() -> bool: return not sim.outposts.is_empty())
	if sim.outposts.is_empty():
		check(false, "gemi guc ussunu kurmadi (durum %d, durak %d)" % [sh.state, sh.stall])
		return
	check(sim.tick - left >= t.transit_eco, "gemi yol suresinden once vardi")
	var o: Sim = sim.outposts[0]
	eq(o.site, "geo", "us GEO'da degil")
	eq(o.base_type(), Sim.BaseType.POWER, "us tipi guc ussu degil")
	eq(o.site_kind(), "power", "guc ussunun yer turu 'power' degil")
	check(o.is_power() and not o.is_mine() and not o.is_home(), "us tipi sorgulari tutarsiz")
	check(sim.is_home() and sim.site_kind() == "leo", "Safak'in us tipi degisti")
	eq(o.modules[0].def_id, "belt_core", "guc ussunun koku Kusak Cekirdegi degil")
	check(o.sunlit, "guc ussunde golge var")
	check(o.capsule_dock_id() != 0, "guc ussunde kapsul iskelesi yok")
	eq(sim.outpost_at("geo"), o, "us yerinden bulunamadi")
	check(not sim.apply_action({ "type": "launch", "ship": sh.id, "target": "geo" }), "ussu olan yere yeniden gidildi")
	# Tasinacak mal yok: gemi limani kurulmaz (9x9 alani buyuk dizileri de
	# engellerdi); kollu gemi isi bitince Safak'a doner.
	check(not o.has_module_type("ship_port"), "guc ussunde gemi limani kuruldu")
	check(o.capacity_of("propellant") == 0, "guc ussu yakit istiyor")
	_run_until(sim, func() -> bool: return _all_built(o) and sh.at == 0 and sh.state != Sim.ShipState.TRANSIT)
	check(_all_built(o), "ilk moduller kurulamadi")
	check(sh.at == 0 and sh.state != Sim.ShipState.TRANSIT, "kollu gemi Safak'a donmedi (durum %d)" % sh.state)
	eq(unmarked(sim), [], "guc ussunde kurulan modul kilometre tasi listesinde yok")
	stage_done("kurulum")
	# Yerlesim: yalniz guc ussunun modulleri.
	var at := o.station_id
	check(sim.apply_action({ "station": at, "type": "quick_build", "module": "sps_array" }), "guc ussunde dizi kurulamadi")
	check(sim.apply_action({ "station": at, "type": "quick_build", "module": "sps_beam" }), "guc ussunde aktarim modulu kurulamadi")
	check(sim.apply_action({ "station": at, "type": "quick_build", "module": "radiator" }), "guc ussunde radyator kurulamadi")
	for mid in ["regolith_digger", "electrolyzer", "habitat", "battery", "foundry", "anchor", "ship_port", "tank_cryo", "rectenna"]:
		check(not sim.apply_action({ "station": at, "type": "quick_build", "module": mid }), "guc ussunde %s kuruldu" % mid)
	for mid in ["sps_array", "sps_beam", "belt_core"]:
		check(not sim.apply_action({ "type": "quick_build", "module": mid }), "Safak'ta %s kuruldu" % mid)
	stage_done("yerlesim")


## Zincir: uretim -> aktarim kapasitesi -> verim -> Dunya.
func _test_chain() -> void:
	var db := _db()
	var sim := _world(db)
	eq(sim.earth_mw(), 0, "ussuz guc var")
	var o := _belt(sim, 12, 1)
	eq(o.array_mw, 12000, "12 dizi 12 GW uretmiyor")
	eq(o.beam_mw, 10000, "bir aktarim modulu 10 GW tasimiyor")
	eq(sim.belt_made_mw(), 12000, "kusagin uretimi dizilerin toplami degil")
	eq(sim.belt_cap_mw(), 10000, "kusagin aktarim kapasitesi yanlis")
	eq(sim.belt_sent_mw(), 10000, "aktarim kapasitesini asan uretim gonderildi")
	eq(sim.beam_eff(), 300, "taban verim binde 300 degil")
	eq(sim.earth_mw(), 3000, "yere inen guc gonderilenin %30'u degil")
	eq(sim.made_mw(), 0, "Safak guc uretiyor")
	# Ikinci aktarim modulu darbogazi acar.
	o._spawn_built("sps_beam", 200, 10)
	o._recalc_station()
	eq(sim.belt_sent_mw(), 12000, "kapasite yetince uretimin hepsi gitmedi")
	eq(sim.earth_mw(), 3600, "12 GW'in %30'u inmedi")
	# Kapatilan dizi sayilmaz.
	var off: Sim.StationModule = null
	for m in o.modules:
		if m.def_id == "sps_array":
			off = m
			break
	check(sim.apply_action({ "station": o.station_id, "type": "toggle", "module": off.id, "enabled": false }), "dizi kapatilamadi")
	eq(sim.belt_made_mw(), 11000, "kapatilan dizi hala sayiliyor")
	# Bilim verimi artirir: iki dugum, ucer seviye, her seviye 10 puan.
	sim.research["enj_beam"] = 2
	sim._effects_valid = false
	eq(sim.beam_eff(), 500, "iki seviye verimi %50'ye cikarmadi")
	eq(sim.earth_mw(), 5500, "verim artinca yere inen guc artmadi")
	sim.research["enj_beam"] = 3
	sim.research["enj_rectenna"] = 3
	sim._effects_valid = false
	eq(sim.beam_eff(), 900, "butun dal verimi %90'a cikarmadi")
	# Yerin gunes katsayisi uretimi carpar (ileride baska yorungeler).
	db.get_target("geo").sun_permille = 2500
	eq(sim.belt_made_mw(), 27500, "gunes katsayisi uretimi carpmadi")
	db.get_target("geo").sun_permille = 1000
	# Maden ussu kusaga sayilmaz.
	var sh := _ship(sim)
	sh.target = db.nea_targets()[0].id
	sim._found_outpost(sh)
	sim.ships.erase(sh)
	var mine: Sim = sim.outposts[1]
	check(mine.is_mine() and mine.site_kind() == "nea", "asteroit ussu maden tipinde degil")
	eq(mine.modules[0].def_id, "anchor", "madenin koku Capa degil")
	eq(mine.made_mw(), 0, "maden guc uretiyor")
	stage_done("zincir")


## Gelir: gun basinda, yere inen guc x GW fiyati. Fiyat guc buyudukce duser.
func _test_income() -> void:
	var db := _db()
	var sim := _world(db)
	_belt(sim, 12, 1)
	eq(sim.energy_price(0), 12000, "ilk MW'in fiyati 12000 / GW degil")
	eq(sim.energy_price(5000), 6150, "half_mw'ta farkin yarisi kalmadi")
	check(sim.energy_price(20000000) >= 300 and sim.energy_price(20000000) < 310, "fiyat tabana inmedi")
	eq(sim.energy_price(), 7612, "3000 MW'ta fiyat 7612 / GW degil")
	eq(sim.energy_income_per_day(), 22836, "3000 MW'in gunluk geliri 22836 degil")
	var last := 0
	for mw in [1000, 3000, 50000, 1000000, 20000000]:
		var income: int = mw * sim.energy_price(mw) / 1000
		check(income > last, "guc artinca gelir artmadi: %d MW" % mw)
		last = income
	var before := sim.credits
	sim.run_ticks(1800)
	eq(int(sim.ledger_totals(1).get("sale:energy", 0)), 22836, "enerji geliri deftere yazilmadi")
	check(sim.credits > before, "enerji geliri kasaya girmedi")
	# Adim boyu yalniz hizdir: dakika dakika ayni sonuc.
	var slow := _world(db)
	_belt(slow, 12, 1)
	for _i in 1800:
		slow.run_ticks(1)
	eq(slow.fingerprint(), sim.fingerprint(), "dakika dakika kosu ayristi")
	stage_done("gelir")


## Enerji hedefi: yere inen guc; gun basinda bakilir, ulasilinca kalir.
func _test_goal() -> void:
	var db := _db()
	db.scenario.goal_delivery = {}
	db.scenario.goal_order.clear()
	db.scenario.goal_energy_gw = 4
	var sim := _world(db)
	var o := _belt(sim, 12, 1)
	eq(sim.goal_ids(), ["energy"] as Array[String], "tek hedef enerji degil")
	eq(sim.goal_target("energy"), 4000, "hedef 4 GW degil")
	eq(sim.goal_value("energy"), 3000, "hedefin olcusu yere inen guc degil")
	eq(sim.goal_permille("energy"), 750, "3 GW, 4 GW hedefin binde 750'si degil")
	sim.run_ticks(Fixed.TICKS_PER_DAY)
	eq(sim.won_tick(), -1, "3 GW ile 4 GW hedefine ulasildi")
	# Verim bilimi hedefe tasir.
	sim.research["enj_beam"] = 1
	sim._effects_valid = false
	eq(sim.goal_value("energy"), 4000, "verimle 4 GW'a cikilmadi")
	sim.run_ticks(Fixed.TICKS_PER_DAY)
	var day := sim.tick / Fixed.TICKS_PER_DAY * Fixed.TICKS_PER_DAY
	eq(sim.goal_met_tick("energy"), day, "enerji hedefine gun basinda ulasilmadi")
	eq(sim.won_tick(), day, "enerji hedefiyle zafer gelmedi")
	# Ulasilan hedef kalicidir: diziler kapansa da.
	for m in o.modules:
		m.enabled = false
	o._recalc_station()
	sim.run_ticks(Fixed.TICKS_PER_DAY)
	eq(sim.goal_value("energy"), 0, "kapali diziler guc veriyor")
	eq(sim.won_tick(), day, "zafer geri alindi")
	stage_done("hedef")


## Ikmal: dizinin bilesenleri Safak'tan kapsulle gelir, robotlar kurar.
func _test_supply() -> void:
	var db := _db()
	var sim := _world(db)
	var o := _belt(sim, 0, 0)
	var had := sim.amount_of("struct")
	check(sim.apply_action({ "station": o.station_id, "type": "quick_build", "module": "sps_array" }), "dizi siraya alinamadi")
	eq(o.array_mw, 0, "kurulmamis dizi guc veriyor")
	_run_until(sim, func() -> bool: return o.array_mw > 0)
	eq(o.array_mw, 1000, "dizi kurulmadi: bilesen ya da is gucu gelmedi")
	check(sim.amount_of("struct") < had, "dizinin yapi elemani Safak'tan gitmedi")
	eq(sim.belt_sent_mw(), 0, "aktarim modulu olmadan guc gonderildi")
	# Buyuk boy: cekirdegin yaninda yer bulur, bedeli depodan buyuk olsa da
	# kapsul kapsul gelir.
	sim.research["rob_truss"] = 3
	sim._effects_valid = false
	check(o.module_unlocked("sps_array_2"), "Buyuk dizinin kilidi acilmadi")
	check(db.get_module("sps_array_2").cost["struct"] > o.capacity_of("struct"), "deneme bos: Buyuk dizi depoya sigiyor")
	check(sim.apply_action({ "station": o.station_id, "type": "quick_build", "module": "sps_array_2" }), "Buyuk dizi siraya alinamadi")
	_run_until(sim, func() -> bool: return o.array_mw > 1000)
	eq(o.array_mw, 11000, "Buyuk dizi kurulmadi")
	stage_done("ikmal")


func _solar_of(sim: Sim) -> int:
	var out := 0
	for m in sim.modules:
		if m.is_built() and m.enabled:
			out += sim.content.get_module(m.def_id).power_solar
	return out


## Guc Alicisi: usler kusaktan golgesiz guc ceker, kalani Dunya'ya gider.
func _test_receiver() -> void:
	var db := _db()
	var per := db.get_module("rectenna").power_beam
	eq(per, 10000, "alici 600 kW (10000 Wh/dk) degil")
	var bare := Sim.new(db)
	check(not bare.module_unlocked("rectenna"), "alici arastirmasiz acik")
	var sim := _world(db)
	check(sim.module_unlocked("rectenna"), "alicinin kilidi kusak bilimiyle acilmadi")
	# Kusak yokken alici bir sey vermez.
	sim._spawn_built("rectenna", 60, 40)
	sim._spawn_built("solar", 64, 40)
	sim.run_ticks(1)
	eq(sim.beam_need, per, "alicinin istegi sayilmadi")
	eq(sim.beam_share, 0, "kusak yokken pay var")
	eq(sim.beam_power(), 0, "kusak yokken alici guc veriyor")
	var solar := _solar_of(sim)
	check(solar > 0, "deneme bos: Safak'ta panel yok")
	# Kusak gelince: gunduz panel + alici, golgede yalniz alici.
	var o := _belt(sim, 1, 1)
	eq(sim.belt_out_mw(), 300, "bir dizi ve bir aktarimla 300 MW inmiyor")
	sim.run_ticks(1)
	eq(sim.beam_share, 1000, "kusak yetiyor ama pay tam degil")
	eq(sim.beam_power(), per, "alici tam guc vermiyor")
	_run_until(sim, func() -> bool: return sim.sunlit)
	eq(sim.power_generated, solar + per, "gunduz uretim panel + alici degil")
	_run_until(sim, func() -> bool: return not sim.sunlit)
	eq(sim.power_generated, per, "golgede alicinin gucu gelmiyor")
	# Uslerin cektigi Dunya'ya gidenden duser (MW'a yukari yuvarlanir).
	eq(sim.beam_used_mw(), 1, "600 kW'lik cekis 1 MW sayilmadi")
	eq(sim.earth_mw(), 299, "uslerin cektigi Dunya'dan dusmedi")
	# Golgeyi batarya degil alici tasir: bataryasiz istasyon kararmaz.
	var dark := _world(db)
	dark._spawn_built("solar", 64, 40)
	dark.run_ticks(1)
	check(dark.shade_dark, "deneme bos: bataryasiz Safak golgede kararmiyor")
	_belt(dark, 1, 1)
	dark._spawn_built("rectenna", 60, 40)
	dark.run_ticks(1)
	check(dark.power_used > 0 and dark.power_used <= per, "deneme bos: alici taban yuku tasimiyor")
	check(not dark.shade_dark and not dark.brownout, "alici golgeyi tasimadi")
	eq(dark.battery_capacity, 0, "deneme bos: Safak'ta batarya var")
	# Maden ussunde de calisir.
	var sh := _ship(sim)
	sh.target = db.nea_targets()[0].id
	sim._found_outpost(sh)
	sim.ships.erase(sh)
	var mine: Sim = sim.outposts[1]
	var mine_solar := _solar_of(mine)
	mine._spawn_built("rectenna", 60, 40)
	sim.run_ticks(1)
	eq(mine.beam_power(), per, "madendeki alici guc almiyor")
	eq(mine.power_generated, mine_solar + per, "madenin uretimine alici eklenmedi")
	eq(sim.beam_used_mw(), 2, "iki alicinin cekisi 2 MW sayilmadi")
	# Kusak yetmezse herkes ayni oranda az alir, Dunya'ya bir sey kalmaz.
	db.scenario.energy_eff = 1
	sim._effects_valid = false
	sim.run_ticks(1)
	eq(sim.belt_out_mw(), 1, "binde 1 verimle 1 MW inmiyor")
	eq(sim.beam_share, 833, "1 MW (16666 Wh/dk) 20000'lik istegin binde 833'u degil")
	eq(sim.beam_power(), 8330, "Safak'in alicisi payini almadi")
	eq(mine.beam_power(), 8330, "madenin alicisi payini almadi")
	eq(sim.earth_mw(), 0, "yetmeyen kusaktan Dunya'ya guc kaldi")
	# Kapatilan alici istemez: kalan tam alir.
	var rx: Sim.StationModule = null
	for m in mine.modules:
		if m.def_id == "rectenna":
			rx = m
	check(sim.apply_action({ "station": mine.station_id, "type": "toggle", "module": rx.id, "enabled": false }), "alici kapatilamadi")
	sim.run_ticks(1)
	eq(sim.beam_share, 1000, "tek alici kalinca pay tama cikmadi")
	eq(mine.beam_power(), 0, "kapali alici guc aliyor")
	# Dizi kapaninca alici susar.
	db.scenario.energy_eff = 300
	for m in o.modules:
		if m.def_id == "sps_array":
			check(sim.apply_action({ "station": o.station_id, "type": "toggle", "module": m.id, "enabled": false }), "dizi kapatilamadi")
	sim.run_ticks(1)
	eq(sim.beam_share, 0, "dizisiz kusak pay veriyor")
	_run_until(sim, func() -> bool: return not sim.sunlit)
	eq(sim.power_generated, 0, "dizisiz kusaktan guc geldi")
	# Pay yolda degisir (dizi kapsulle kurulur): adim boyu sonucu degistirmez.
	var runs: Array = []
	for k in 2:
		var w := _world(db)
		w._spawn_built("rectenna", 60, 40)
		var b := _belt(w, 0, 1)
		check(w.apply_action({ "station": b.station_id, "type": "quick_build", "module": "sps_array" }), "dizi siraya alinamadi")
		runs.append(w)
	var slow: Sim = runs[0]
	var n := 0
	while slow.beam_share == 0 and n < LIMIT:
		slow.run_ticks(1)
		n += 1
	eq(slow.beam_share, 1000, "dizi kurulunca pay acilmadi")
	for _i in 300:
		slow.run_ticks(1)
	var fast: Sim = runs[1]
	fast.run_ticks(n + 300)
	eq(fast.beam_share, 1000, "uzun adimda pay acilmadi")
	eq(fast.fingerprint(), slow.fingerprint(), "alicili kosu adim boyuyla ayristi")
	# Kayit: pay ve istek geri gelir, oyun ayni surer.
	var d: Dictionary = JSON.parse_string(JSON.stringify(fast.to_dict()))
	var copy := Sim.from_dict(db, d)
	check(copy != null, "alicili oyun yuklenemedi")
	if copy != null:
		eq(copy.beam_share, 1000, "pay kayittan donmedi")
		eq(copy.beam_power(), per, "alicinin gucu kayittan donmedi")
		fast.run_ticks(700)
		copy.run_ticks(700)
		eq(copy.fingerprint(), fast.fingerprint(), "kayittan devam eden alicili oyun ayristi")
	stage_done("alici")


func _test_save() -> void:
	var db := _db()
	var sim := _world(db)
	_belt(sim, 12, 1)
	sim.research["enj_beam"] = 1
	sim._effects_valid = false
	sim.run_ticks(700)
	var d: Dictionary = JSON.parse_string(JSON.stringify(sim.to_dict()))
	check(not d.has("geo_mw"), "eski GEO sayaci hala kayitta")
	var copy := Sim.from_dict(db, d)
	check(copy != null, "guc ussu olan oyun yuklenemedi")
	if copy == null:
		return
	var o: Sim = copy.outposts[0]
	check(o.is_power(), "yuklenen us guc ussu degil")
	eq(o.array_mw, 12000, "dizilerin gucu yuklemede kayboldu")
	eq(copy.earth_mw(), sim.earth_mw(), "yere inen guc kayittan donmedi")
	eq(copy.earth_mw(), 4000, "yuklenen oyunda guc 4 GW degil")
	sim.run_ticks(1500)
	copy.run_ticks(1500)
	eq(copy.fingerprint(), sim.fingerprint(), "kayittan devam eden oyun ayristi")
	stage_done("kayit")
