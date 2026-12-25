extends SceneTree
## Akis cekirdegi olcusu (docs/16): ayni ussu bugunku dakika hesabiyla ve
## formulle kosturur; 30 gunluk stok, irtifa farkini ve hesap suresini yazar.
##
##   godot --headless --path . --script res://tools/flow_report.gd
##
## Dakika tarafi yalniz Flow'un kapsadigi adimlari kosar (siparis, insaat,
## bakim isi, gemi yok). Fark hata degildir: guc orbit ortalamasidir ve
## cevrimler surekli akistir; tablo gecisin oyuna ne getirecegini gosterir.

const DAYS := 30

var db: ContentDb
var _worlds: Array = []


func _initialize() -> void:
	db = ContentLoader.new().load_all()
	for start in db.scenario.starts.keys():
		_compare("baslangic " + String(start), Sim.new(db, "", null, start))
	var mods := { "control": 1, "solar": 16, "radiator": 4, "battery": 4, "electrolyzer": 2, "tank_water": 6,
		"tank_gas": 2, "tank_cryo": 2, "thruster": 2, "habitat": 2 }
	_compare("yakit, bol guc", _base(mods, { "water": 720000 }, 2))
	mods["battery"] = 1
	mods["solar"] = 6
	_compare("yakit, az guc", _base(mods, { "water": 720000 }, 2))
	mods["tank_cryo"] = 0
	mods["solar"] = 16
	mods["battery"] = 4
	_compare("yakit deposu dolu", _base(mods, { "water": 720000 }, 2))
	var mine := { "outpost_control": 1, "solar": 20, "radiator": 5, "regolith_digger": 2, "refinery": 2,
		"methane_plant": 1, "electrolyzer": 1, "tank_water": 2, "tank_gas": 1, "tank_cryo": 2,
		"carbon_silo": 1, "regolith_silo": 1, "habitat": 2 }
	_compare("asteroit madeni", _base(mine, {}, 2, String(db.nea_targets()[0].id)))
	var big := mods.duplicate()
	big["tank_cryo"] = 4
	big["solar"] = 24
	big["electrolyzer"] = 6
	big["radiator"] = 10
	_compare("60+ modul", _base(big, { "water": 720000 }, 4))
	quit()


func _base(mods: Dictionary, stock: Dictionary, crew: int, site: String = "") -> Sim:
	var world := Sim.new(db)
	_worlds.append(world)
	var sim := world if site == "" else Sim.new(db, site, world)
	sim.modules.clear()
	var x := 0
	for id in mods.keys():
		for _i in int(mods[id]):
			sim._spawn_built(id, 1000 + x, 0)
			x += 20
	sim.store.clear()
	sim._recalc_station()
	sim.battery_charge = sim.battery_capacity
	sim.crew = crew
	for rid in stock.keys():
		sim.store[rid] = mini(int(stock[rid]), sim.capacity_of(rid))
	var t := db.get_target(site)
	if t != null:
		sim.grade_water = t.water_permille
		sim.grade_carbon = t.carbon_permille
		sim.grade_metal = t.metal_permille
	sim.altitude = sim.target_altitude
	return sim


func _minute(sim: Sim) -> void:
	sim.tick += 1
	sim.sunlit = true if sim.site != "" else Fixed.is_sunlit(sim.tick)
	sim._recalc_station()
	sim._step_crew()
	for m in sim.modules:
		m.wear = mini(m.wear + 1, maxi(sim.maint_interval_of(m.def_id), 0) * 3)
	sim._step_systems()
	if sim.site == "":
		sim._step_altitude()


func _compare(label: String, sim: Sim) -> void:
	var f := Flow.new(sim)
	var minutes := DAYS * Fixed.TICKS_PER_DAY
	var t0 := Time.get_ticks_usec()
	f.advance(minutes)
	var t1 := Time.get_ticks_usec()
	for _i in minutes:
		_minute(sim)
	var t2 := Time.get_ticks_usec()
	print("\n%s — %d modul, %d gun" % [label, sim.modules.size(), DAYS])
	print("  sure: formul %.2f ms (%d hesap, hesap basina %d us), dakika dakika %.0f ms" % [
		(t1 - t0) / 1000.0, f.events, (t1 - t0) / maxi(f.events, 1), (t2 - t1) / 1000.0])
	for rid in sim.store_capacity.keys():
		var a := f.amount(rid)
		var b := sim.amount_of(rid)
		if a != b:
			print("  %-10s formul %8d   dakika %8d   fark %% %.1f (kapasitenin)" % [rid, a, b,
				100.0 * (a - b) / maxi(sim.capacity_of(rid), 1)])
	if sim.site == "":
		print("  irtifa     formul %8d   dakika %8d" % [f.altitude / Flow.SCALE, sim.altitude])
