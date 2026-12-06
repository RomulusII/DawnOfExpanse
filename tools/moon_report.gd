extends SceneTree
## Ay hatti denge olcumu (docs/09). Uzun vade: birkac oyun gunu.
##
##   godot --headless --path . --script res://tools/moon_report.gd
##
## Istasyon: referans cozum + yakit ikmal kolu (tek gelir kaynagi). Su, oyuncunun
## yapacagi gibi ISMARLANIR: son saatteki tuketime bakilir, parti varisinda
## depoya sigacaksa siparis verilir. Boylece yolculuk suresi (Ay 90 tick) gercek
## bir bedel olur: tampon yetmezse elektroliz susuz kalir.
##
## Dikkat: sigmayan parti dokta bekler ve TEK iskeleyi tutar; ikmal kolu
## yanasamaz, satis durur, yakit tanki dolar, elektroliz durur, su hic
## azalmaz — kilit kendiliginden cozulmez. Politika bu yuzden temkinlidir:
## yol boyunca beklenen tuketimin yarisini sayar; liman yine de LOCK_GIVEUP
## tick'ten uzun kilitli kalirsa partiyi iade eder (bedelin yarisi geri gelir)
## ve bunu "iade" sutununda sayar.
##
## Olculenler: gun sonlarindaki kredi, son gunun geliri ve su harcamasi,
## elektrolizin susuz bekledigi tick sayisi ve yatirimin kendini ne zaman
## odedigi (yalniz-Dunya kosusunun kredisini gectigi ilk tick).

const DAYS := 3
const DAY := 1440
const HOUR := 60
const BATCH := 120000            ## su partisi (mili-kg): bir su tanki
const LOCK_GIVEUP := 60


func _initialize() -> void:
	var db := ContentLoader.new().load_all()
	report(db)
	quit(0)


static func report(db: ContentDb) -> void:
	var moon := db.get_supplier("moon")
	var earth := db.get_supplier("earth")
	print("")
	print("Dawn of Expanse — Ay hatti raporu (%d gun, parti %d kg, ikmal kolu %d ₢/cevrim)" % [
		DAYS, BATCH / 1000, db.get_module("fuel_depot").process.credits_per_cycle])
	print("Dunya: su %d ₢/kg, kargo %d ₢, yol %d tick" % [
		int(earth.prices["water"]), earth.cargo_fee, earth.transit_ticks])
	print("Ay:    su %d ₢/kg, kargo %d ₢, yol %d tick; yatirim %d ₢ (+%d ₢/gun), pencere tick %d" % [
		int(moon.prices["water"]), moon.cargo_fee, moon.transit_ticks,
		moon.invest_credits, moon.late_step_credits, moon.opens_tick])
	print("=".repeat(108))
	var head := "  %-26s" % "yapilandirma"
	for d in DAYS:
		head += " %8s" % ("%d. gun" % (d + 1))
	print(head + " %8s %8s %8s %6s %5s %s" % ["gelir/g", "su/g", "yatirim", "susuz", "iade", "geri odeme"])
	print("-".repeat(108))

	var base := run(db, -1, false)
	_line("yalniz Dunya", base, {})
	_line("Ay, pencere acilinca", run(db, moon.opens_tick, false), base)
	_line("Ay, 1 gun gec", run(db, moon.opens_tick + DAY, false), base)
	var base2 := run(db, -1, true)
	_line("yalniz Dunya + 2. su tanki", base2, {})
	_line("Ay + 2. su tanki", run(db, moon.opens_tick, true), base2)
	print("=".repeat(108))
	print("gelir/g, su/g: son gunun ikmal kolu geliri ve su harcamasi. susuz: elektrolizin")
	print("su bekledigi tick (Ay penceresinden sonra). geri odeme: kredinin, ayni istasyonun")
	print("yalniz-Dunya kosusunu gectigi ilk tick (parantezde yatirimdan sonraki sure).")
	print("")


static func _line(label: String, r: Dictionary, base: Dictionary) -> void:
	var s := "  %-26s" % label
	for c in r["day_credits"]:
		s += " %8d" % int(c)
	var pay := "-"
	if not base.is_empty() and int(r["invest_tick"]) >= 0:
		var mine: Array = r["trace"]
		var ref: Array = base["trace"]
		for t in range(int(r["invest_tick"]), mini(mine.size(), ref.size())):
			if int(mine[t]) > int(ref[t]):
				pay = "tick %d (+%d)" % [t, t - int(r["invest_tick"])]
				break
	var inv := "-"
	if int(r["invested"]) > 0:
		inv = "%d@%d" % [int(r["invested"]) / 1000, int(r["invest_tick"])]
	print(s + " %8d %8d %8s %6d %5d %s" % [int(r["income"]), int(r["water_spend"]),
		inv, int(r["dry"]), int(r["returns"]), pay])


## Bir kosu. invest_at < 0: Ay'a hic yatirim yok.
static func run(db: ContentDb, invest_at: int, second_tank: bool) -> Dictionary:
	var rep := station(db, second_tank)
	var sim := Sim.new(db)
	var idx := 0
	var supplier := "earth"
	var r := { "day_credits": [], "trace": [], "income": 0, "water_spend": 0,
		"invested": 0, "invest_tick": -1, "dry": 0, "returns": 0 }
	var locked := 0
	# Son bir saatin su tuketimi (kayan pencere).
	var used: Array[int] = []
	used.resize(HOUR)
	used.fill(0)
	var used_sum := 0
	var prev_water := sim.amount_of("water")
	var electro := 0

	while sim.tick < DAYS * DAY:
		while idx < rep.actions.size() and int(rep.actions[idx]["tick"]) <= sim.tick:
			sim.apply_action(rep.actions[idx]["action"])
			idx += 1
		if electro == 0:
			for m in sim.modules:
				if m.def_id == "electrolyzer":
					electro = m.id
		if invest_at >= 0 and supplier == "earth" and sim.tick >= invest_at:
			var cost := sim.invest_cost("moon")
			if cost >= 0 and sim.apply_action({ "type": "invest", "supplier": "moon" }):
				r["invested"] = cost
				r["invest_tick"] = sim.tick
				supplier = "moon"

		var transit := _water_in_transit(sim)
		var cap := sim.capacity_of("water")
		# Yol boyunca tuketilecegi beklenen su; temkin icin yarisi sayilir.
		var expect := used_sum * db.get_supplier(supplier).transit_ticks / HOUR / 2
		locked = locked + 1 if sim.port_locked else 0
		if locked > LOCK_GIVEUP:
			for o in sim.orders:
				if o.state == Sim.OrderState.BERTHED:
					sim.apply_action({ "type": "return_order", "order": o.id })
					r["returns"] += 1
					break
			locked = 0
			transit = _water_in_transit(sim)
		# Tank kurulmadan ya da dokta bekleyen parti varken ismarlanmaz.
		if cap >= BATCH and not sim.port_locked \
				and sim.amount_of("water") + transit - expect + BATCH <= cap:
			var before := sim.credits
			if sim.apply_action({ "type": "order", "supplier": supplier, "items": { "water": BATCH } }):
				transit += BATCH
				if sim.tick >= (DAYS - 1) * DAY:
					r["water_spend"] += before - sim.credits

		(r["trace"] as Array).append(sim.credits)
		var pre := sim.credits
		sim.step()
		if sim.tick > (DAYS - 1) * DAY and sim.credits > pre:
			r["income"] += sim.credits - pre

		var water := sim.amount_of("water")
		var now_transit := _water_in_transit(sim)
		var consumed: int = maxi(0, prev_water + transit - water - now_transit)
		var slot := sim.tick % HOUR
		used_sum += consumed - used[slot]
		used[slot] = consumed
		prev_water = water
		if electro != 0 and sim.tick >= int(db.get_supplier("moon").opens_tick):
			var m := sim.get_module(electro)
			if m.state == Sim.ModuleState.STALLED and m.stall_reason == Sim.StallReason.INPUT:
				r["dry"] += 1
		if sim.tick % DAY == 0:
			(r["day_credits"] as Array).append(sim.credits)
	(r["trace"] as Array).append(sim.credits)
	return r


static func _water_in_transit(sim: Sim) -> int:
	var total := 0
	for o in sim.orders:
		total += int(o.items.get("water", 0))
	return total


## Referans cozum + yakit ikmal kolu (+ istenirse ikinci su tanki). Referansin
## su siparisleri cikarilir: suyu olcum politikasi ismarlar.
static func station(db: ContentDb, second_tank: bool) -> Replay:
	var full := SliceSolution.build(true)
	var out := Replay.new()
	out.scenario_id = full.scenario_id
	out.seed_value = full.seed_value
	var blocks := { "struct": 4, "mech": 3, "elec": 2 }
	for entry in full.actions:
		var a: Dictionary = (entry["action"] as Dictionary).duplicate()
		var t := String(a.get("type", ""))
		if t == "order" and (a["items"] as Dictionary).has("water"):
			continue
		if t == "commit":
			out.record(0, { "type": "attach", "parent": SliceSolution.CRYO, "dir": "s",
				"module": "fuel_depot" })
			if second_tank:
				out.record(0, _tank_attach(db, full))
				blocks = { "struct": 10, "mech": 4, "elec": 2 }
		out.record(int(entry["tick"]), a)
	out.record(5, { "type": "order", "supplier": "earth", "items": blocks })
	return out


## Ikinci su tankini bos bir yere koyan eylem (ilk uygun ebeveyn ve yon).
static func _tank_attach(db: ContentDb, full: Replay) -> Dictionary:
	var scratch := Sim.new(db)
	for entry in full.actions:
		if String(entry["action"].get("type", "")) == "commit":
			break
		scratch.apply_action(entry["action"])
	scratch.apply_action({ "type": "attach", "parent": SliceSolution.CRYO, "dir": "s", "module": "fuel_depot" })
	for parent in [SliceSolution.TANK_WATER, SliceSolution.TANK_GAS, SliceSolution.WAREHOUSE]:
		for dir in ["s", "n", "e", "w"]:
			if scratch.can_attach(parent, dir, "tank_water"):
				return { "type": "attach", "parent": parent, "dir": dir, "module": "tank_water" }
	push_error("ikinci su tanki icin yer yok")
	return {}
