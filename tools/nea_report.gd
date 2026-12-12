extends SceneTree
## Asteroit hatti denge olcumu (docs/10 §5).
##
##   godot --headless --path . --script res://tools/nea_report.gd
##
## Iki bolum:
## 1) Adaylar (seed'den): bilesim, Δv takvimi, yolculuk sureleri, cekirdek
##    gemisi ve tanker yakiti. Yakit "su karsiligi" ile de verilir: Safak itki
##    yakitini sudan uretir (elektroliz 9 su -> 1 H2 + 8 O2, yakit unitesi
##    1 H2 + 6 O2 -> 7 yakit), yani 1 kg yakit = 9/7 kg su.
## 2) Kosu: her adayda hazir bir asteroit istasyonu (kazici + rafineri
##    ciftleri, iki buyuk su tanki, karbon silosu) ve tek tanker. Safak burada yalnizca bir "kuyu"dur: gelen
##    su ve karbon her tick sayilip depodan alinir, tankerin yaktigi yakit sayilip
##    yerine konur. Boylece tankerin kendisi olculur: gunde net kac kg su getirir
##    (getirdigi - yaktiginin su karsiligi)?

const DAYS := 30
const DAY := 1440


func _initialize() -> void:
	var db := ContentLoader.new().load_all()
	# Safak burada yalnizca kuyu: iticisi yok, surukleme onu yorungeden
	# dusurur ve zaman durur (tanker hic kalkmaz).
	db.scenario.drag_factor_milli = 0
	db.scenario.base_drag = 0
	report(db)
	quit(0)


static func report(db: ContentDb) -> void:
	var tk := db.get_ship("tanker")
	var core := db.get_ship("core_ship")
	var dig := db.get_module("regolith_digger").process
	print("")
	print("Dawn of Expanse — asteroit hatti raporu (%d gun)" % DAYS)
	print("tanker: kargo %d, tank %s kg, %s kg/(km/s) · cekirdek: tank %s kg, %s kg/(km/s)" % [
		tk.cargo_capacity, _kg(tk.fuel_capacity), _kg(tk.fuel_per_kms),
		_kg(core.fuel_capacity), _kg(core.fuel_per_kms)])
	print("kazici: %s kg regolit / %d tick" % [_kg(int(dig.outputs["regolith"])), dig.cycle_ticks])
	print("=".repeat(112))
	print("  %-10s %5s %5s %7s %7s %6s %8s %8s %9s %9s %9s %9s" % [
		"aday", "su‰", "C‰", "Δv min", "Δv yes", "period", "yol eko", "yol hiz",
		"cek eko", "cek hiz", "tank 2bac", "su/gun"])
	print("-".repeat(112))
	for t in db.nea_targets().slice(0, db.nea.count):
		var nt: ContentDb.NeaTarget = t
		var edge := nt.dv_min + nt.dv_span * nt.green_half() * 2 / nt.period
		var pair_water := 2 * DAY * int(dig.outputs["regolith"]) / dig.cycle_ticks * nt.water_permille / 1000
		print("  %-10s %5d %5d %7d %7d %6s %8s %8s %9s %9s %9s %9s" % [
			nt.name, nt.water_permille, nt.carbon_permille, nt.dv_min, edge, _days(nt.period),
			_days(nt.transit_eco), _days(nt.transit_fast()),
			_kg(core.fuel_for(edge)), _kg(core.fuel_for(nt.fast_dv_at(nt.period / 2))),
			_kg(tk.fuel_for(edge) * 2), _kg(pair_water / 2)])
	print("  (Δv yes: yesil pencere kenari; cek hiz: en kotu anda hizli; tank 2bac: tanker gidis-donus")
	print("   yesil kenarda; su/gun: bir kazici + bir rafinerinin gunluk suyu)")
	print("=".repeat(112))
	print("  %-22s %8s %8s %8s %10s %10s %10s %6s" % [
		"kosu", "sefer", "su/gun", "C/gun", "yakit/gun", "su karsl.", "NET su/g", "ilk"])
	print("-".repeat(112))
	for t in db.nea_targets().slice(0, db.nea.count):
		var nt: ContentDb.NeaTarget = t
		_line(nt.name + " eko", run(db, nt.id, false, 1))
		_line(nt.name + " eko, 3 kazici", run(db, nt.id, false, 3))
		_line(nt.name + " hep hizli", run(db, nt.id, true, 1))
	print("=".repeat(112))
	print("  NET su/g = su/gun - yakit/gun x 9/7. ilk: ilk suyun Safak'a indigi gun.")


static func _line(name: String, r: Dictionary) -> void:
	var water: int = r["water"] / DAYS
	var fuel: int = r["fuel"] / DAYS
	var eq := fuel * 9 / 7
	print("  %-22s %8d %8s %8s %10s %10s %10s %6s" % [name, r["trips"], _kg(water),
		_kg(r["carbon"] / DAYS), _kg(fuel), _kg(eq), _kg(water - eq),
		"-" if r["first"] < 0 else "%d,%d" % [r["first"] / DAY, (r["first"] % DAY) * 10 / DAY]])


## Bir adayda hazir istasyon + tek tanker, DAYS gun.
static func run(db: ContentDb, target_id: String, fast: bool, pairs: int) -> Dictionary:
	var sim := Sim.new(db)
	sim.credits = 100000000
	var o := Sim.new(db, target_id, sim)
	o.station_id = 1
	sim._next_station_id = 2
	o.tick = sim.tick
	sim.outposts.append(o)
	# Kolun kurdugu Kontrol ve Genel Ambar (docs/11 G12): ambar regolitin
	# deposudur, yoksa kazici hic calismaz.
	o._spawn_built("outpost_control", -1, 1)
	o._spawn_built("general_store", -1, -1)
	# Hazir istasyon: kilometre taslari (docs/13) gecilmis sayilir.
	for mid in ["regolith_digger", "refinery"]:
		sim.ever_built[mid] = true
	# Kazici/rafineri ciftleri doguya, buyuk su tanklari batiya; ikinci ciftin
	# enerjisi ve isisi icin gunes paneli ve radyator.
	var acts: Array = []
	for i in pairs:
		acts.append({ "x": 1 + i, "y": 0, "module": "regolith_digger" })
		acts.append({ "x": 1 + i, "y": 1, "module": "refinery" })
	acts.append({ "x": -1, "y": 0, "module": "tank_water_large" })
	acts.append({ "x": -2, "y": 0, "module": "tank_water_large" })
	acts.append({ "x": 0, "y": 1, "module": "carbon_silo" })
	if pairs > 1:
		acts.append({ "x": 0, "y": -1, "module": "truss" })
		acts.append({ "x": 0, "y": -2, "module": "truss" })
		acts.append({ "x": 1, "y": -2, "module": "solar" })
		acts.append({ "x": -1, "y": -2, "module": "solar" })
		acts.append({ "x": 0, "y": -3, "module": "radiator" })
	# Hazir istasyon: moduller kurulu gelir (insaat hizi olculmuyor).
	for a in acts:
		if o.module_at(int(a["x"]), int(a["y"])) != null:
			print("  ! dolu hucre: %s" % str(a))
			continue
		o._spawn_built(String(a["module"]), int(a["x"]), int(a["y"]))
	o._recalc_station()
	for rid in ["struct", "mech", "elec"]:
		o.store[rid] = 10000
	var sh := Sim.Ship.new()
	sh.id = sim._next_ship_id
	sim._next_ship_id += 1
	sh.def_id = "tanker"
	sh.state = Sim.ShipState.READY
	sim.ships.append(sh)
	sim.apply_action({ "type": "set_route", "ship": sh.id, "route": 1,
		"bring": ["carbon", "water"], "fast": fast })
	# Safak'in kuyu depolari: yakit deposu tankeri bir seferde doldurur, su ve
	# karbon depolari tankeri tek tick'te bosaltir (her tick sifirlanir).
	var x := 10
	for def_id in ["tank_cryo", "tank_cryo", "tank_cryo", "tank_cryo", "tank_cryo", "tank_cryo",
			"tank_cryo", "tank_cryo", "tank_water_large", "tank_water_large", "tank_water_large",
			"tank_water_large", "carbon_silo"]:
		sim._spawn_built(def_id, x, 10)
		x += 1
	sim._recalc_station()
	var stock := sim.capacity_of("propellant")
	var r := { "water": 0, "carbon": 0, "fuel": 0, "trips": 0, "first": -1 }
	var was_transit := false
	for i in DAYS * DAY:
		# Ilk gun asteroitteki insaat malzemesi tazelenir (cekirdegin deposu
		# kucuk; oyuncu bunu tankerle tasir).
		if i < DAY:
			for rid in ["struct", "mech", "elec"]:
				o.store[rid] = o.capacity_of(rid)
		sim.store["propellant"] = stock
		sim.store["water"] = 0
		sim.store["carbon"] = 0
		sim.step()
		r["fuel"] += stock - sim.amount_of("propellant")
		var w := sim.amount_of("water")
		r["water"] += w
		r["carbon"] += sim.amount_of("carbon")
		if w > 0 and int(r["first"]) < 0:
			r["first"] = sim.tick
		var transit := sh.state == Sim.ShipState.TRANSIT
		if transit and not was_transit:
			r["trips"] += 1
		was_transit = transit
	return r


static func _kg(milli: int) -> String:
	return "%d" % (milli / 1000)


static func _days(ticks: int) -> String:
	return "%d,%dg" % [ticks / DAY, (ticks % DAY) * 10 / DAY]
