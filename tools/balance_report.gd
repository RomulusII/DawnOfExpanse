extends SceneTree
## Headless denge taramasi.
##
##   godot --headless --path . --script res://tools/balance_report.gd
##
## Amaci konsept dokumu §2'deki "tek buyuk risk"i sayisal olarak olcmek:
## tek bir optimal cozum mu var, yoksa birden fazla gecerli yol mu?
## Farkli yapilandirmalarin bitis tick'lerini ve darbogazlarini yan yana koyar.

## Kontrat kalkti (2026-12-10): us robotlarla kurulur, referans ~820 tick
## (tests/test_slice_solution.gd ile ayni tavan).
const MAX_TICKS := 2400


func _initialize() -> void:
	var db := ContentLoader.new().load_all()
	var problems := db.validate()
	if not problems.is_empty():
		print("icerik hatali: ", problems)
		quit(1)
		return

	print("")
	print("Dawn of Expanse — denge raporu   (%s)" % db.scenario.display_name)
	# Yakit hedefi oyun kurali degil, olcum araci (tests/fuel_goal.gd, docs/05 A1).
	print("olcut (yakit hedefi): %d birim/saat, %d tick surdurulmus, irtifa >= %d m" % [
		FuelGoal.RATE_PER_HOUR, FuelGoal.SUSTAIN_TICKS, FuelGoal.MIN_ALTITUDE])
	print("=".repeat(88))
	print("  %-30s %6s %11s %11s %8s %8s %s" % [
		"yapilandirma", "skor", "guc", "isi", "irtifa", "kredi", "durum"])
	print("-".repeat(88))

	_report(db, "referans cozum", SliceSolution.build(true))
	_report(db, "tahliyesiz (O2 tikanmasi)", SliceSolution.build(false))
	_report(db, "bataryasiz (golge cokusu)", _without(db, "battery", 2))
	_report(db, "tek radyator (isi tavani)", _without(db, "radiator", 1))
	_report(db, "iticisiz (yorungeden dusus)", _without(db, "thruster", 1))
	_report(db, "uc panel (enerji acigi)", _without(db, "solar", 1))
	_report(db, "O2 satisi (bahsis geliri)", _selling())
	_report(db, "yakit ikmal kolu", _extra([["fuel_depot", SliceSolution.CRYO, "s"]],
		{ "struct": 4, "mech": 3, "elec": 2 }))
	# Romorkor tezgah ister; ikisi de gemi insa lisansiyla acilir (docs/13).
	# Tezgah referans yerlesimden sonra 25 numarayi alir.
	_report(db, "romorkor (lisans + tezgah)", _extra([["assembler", SliceSolution.PLANT, "e"],
		["tug", 25, "e"]], { "struct": 18, "mech": 14, "elec": 8 }, "shipbuilding"))
	_report(db, "kapasite asan siparis", _single_batch())

	print("=".repeat(88))
	print("")
	quit(0)


## Kosuyu tick tick isletir ve darbogazi SURE BOYUNCA olcer.
##
## Yalnizca bitis durumuna bakmak yaniltir: surecler durunca isi de duser, o
## yuzden asiri isinmadan olen bir kosu sonunda serin gorunur. Asil sebep,
## kosu boyunca en cok hangi kisitin engelledigidir.
func _report(db: ContentDb, label: String, rep: Replay) -> void:
	var sim := Sim.new(db)
	var goal := FuelGoal.new()
	var idx := 0
	var min_alt := FuelGoal.MIN_ALTITUDE
	var o2_cycle: int = int(db.get_module("electrolyzer").process.outputs["o2"])
	# ILK ortaya cikan kisit raporlanir. Sayimlarin en buyugunu almak yaniltir:
	# enerji yetmeyince uretim durur, duran uretim oksijeni tiкar, tikanan zincir
	# yakit uretmez, yakitsiz itici irtifayi koruyamaz. Hepsi ayni kokten gelir.
	var first_cause := ""
	var cause_tick := 0

	while sim.tick < MAX_TICKS and not goal.reached:
		while idx < rep.actions.size() and int(rep.actions[idx]["tick"]) <= sim.tick:
			if sim.apply_action(rep.actions[idx]["action"]):
				goal.on_action()
			idx += 1
		sim.step()
		goal.observe(sim)
		if first_cause != "":
			continue
		# Insaat suresince taban yuk henuz karsilanamaz: paneller kurulmadan
		# karartma kacinilmaz. Ilk yorungeyi ve bekleyen insaati sayma.
		if sim.tick < Fixed.ORBIT_TICKS or idx < rep.actions.size() or _building(sim):
			continue
		if sim.brownout or sim.shade_dark:
			first_cause = "KARARTMA"
		elif sim.power_limited:
			first_cause = "ENERJI YETMEDI"
		elif sim.overheat:
			first_cause = "ASIRI ISINMA"
		elif sim.heat_limited:
			first_cause = "ISI ATILAMADI"
		elif sim.amount_of("o2") + o2_cycle > sim.capacity_of("o2"):
			first_cause = "O2 TIKANDI"
		elif sim.altitude < min_alt:
			first_cause = "IRTIFA DUSUK"
		if first_cause != "":
			cause_tick = sim.tick

	var score := str(goal.reached_tick) if goal.reached else "-"
	var status := "hedefe ulasti"
	if not goal.reached:
		if first_cause == "":
			status = "hiz yetmedi (%d)" % goal.rate
		else:
			status = "%s (tick %d)" % [first_cause, cause_tick]
	print("  %-30s %6s %11s %11s %8d %8d %s" % [
		label, score,
		"%d/%d" % [sim.power_used, sim.power_generated],
		"%d/%d" % [sim.heat_generated, sim.heat_capacity],
		sim.altitude, sim.credits, status])


## Onayli ama henuz kurulmamis modul var mi?
func _building(sim: Sim) -> bool:
	for m in sim.modules:
		if not m.is_built():
			return true
	return false


## Butun malzemeyi tek seferde ismarlar. Roketin tasima kapasitesi asildigi icin
## siparis REDDEDILIR: kredi hic harcanmaz, hicbir modul kurulamaz ve istasyon
## taban isisiyla bogulur. "Parayi verdim, hepsi gelsin" diyen oyuncunun
## carpacagi duvar budur — parti bolmek bir kayip degil, zorunluluktur.
func _single_batch() -> Replay:
	var full := SliceSolution.build(true)
	var out := Replay.new()
	out.scenario_id = full.scenario_id
	out.seed_value = full.seed_value
	for entry in full.actions:
		if String(entry["action"].get("type", "")) != "order":
			out.actions.append(entry)
	out.record(0, { "type": "order", "supplier": "earth",
		"items": { "struct": 108, "mech": 25, "elec": 24, "water": 240000 } })
	return out


## Tahliye yerine satis modulu: yapisal O2 fazlasi cope degil tankere gider.
## Ayni yerlesim, ayni siparisler — fark yalnizca tek modulun tipi olsun ki
## gelirin net etkisi okunabilsin.
func _selling() -> Replay:
	var full := SliceSolution.build(true)
	var out := Replay.new()
	out.scenario_id = full.scenario_id
	out.seed_value = full.seed_value
	for entry in full.actions:
		var a: Dictionary = (entry["action"] as Dictionary).duplicate()
		# "module" kurmada tur adi (String), sokmede modul kimligi (int).
		if a.get("type", "") == "attach" and int(a.get("parent", 0)) == SliceSolution.PLANT and str(a.get("module", "")) == "radiator":
			a["module"] = "o2_transfer"
		out.record(int(entry["tick"]), a)
	return out


## Referans cozume TEK modul ekler ve malzemesini ayri bir sevkiyatla ismarlar.
## Ilk parti payload tavanina dayali oldugu icin ek yuk oraya sigmaz.
## extras: [def_id, ebeveyn_id, yon] listesi. license: once alinacak lisans.
func _extra(extras: Array, blocks: Dictionary, license := "") -> Replay:
	var full := SliceSolution.build(true)
	var out := Replay.new()
	out.scenario_id = full.scenario_id
	out.seed_value = full.seed_value
	if license != "":
		out.record(0, { "type": "buy_license", "license": license })
	for entry in full.actions:
		var a: Dictionary = (entry["action"] as Dictionary).duplicate()
		if String(a.get("type", "")) == "commit":
			for e in extras:
				out.record(0, { "type": "attach", "parent": int(e[1]),
					"dir": String(e[2]), "module": String(e[0]) })
		out.record(int(entry["tick"]), a)
	out.record(5, { "type": "order", "supplier": "earth", "items": blocks })
	return out


## Referans cozumu kurar, sonra belirli turden N modulu SOKER.
##
## Eylem listesinden dogrudan silmek yanlis olurdu: modul id'leri atama
## sirasina gore olustugu icin bir modulu atlamak sonraki tum id'leri kaydirir
## ve referans yerlesimdeki ebeveyn id'leri bozulur. Kurup sokmek id'leri
## sabit tutar; hedeflenen moduller zaten uc modulu oldugu icin sokulebilirler.
func _without(db: ContentDb, def_id: String, count: int) -> Replay:
	var full := SliceSolution.build(true)

	var scratch := Sim.new(db)
	for entry in full.actions:
		scratch.apply_action(entry["action"])
	var ids: Array[int] = []
	for m in scratch.modules:
		if m.def_id == def_id:
			ids.append(m.id)

	var out := Replay.new()
	out.scenario_id = full.scenario_id
	out.seed_value = full.seed_value
	out.actions = full.actions.duplicate()
	for i in mini(count, ids.size()):
		out.record(0, { "type": "remove", "module": ids[ids.size() - 1 - i] })
	return out
