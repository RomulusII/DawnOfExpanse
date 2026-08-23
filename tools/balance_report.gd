extends SceneTree
## Headless denge taramasi.
##
##   godot --headless --path . --script res://tools/balance_report.gd
##
## Amaci konsept dokumu §2'deki "tek buyuk risk"i sayisal olarak olcmek:
## tek bir optimal cozum mu var, yoksa birden fazla gecerli yol mu?
## Farkli yapilandirmalarin bitis tick'lerini yan yana koyar.

const MAX_TICKS := 800


func _initialize() -> void:
	var db := ContentLoader.new().load_all()
	if not db.validate().is_empty():
		print("icerik hatali: ", db.validate())
		quit(1)
		return

	print("")
	print("Dawn of Expanse — denge raporu   (senaryo: %s)" % db.scenario.display_name)
	print("hedef: %d birim/saat, %d tick surdurulmus" % [
		db.scenario.victory.rate_per_hour, db.scenario.victory.sustain_ticks])
	print("=".repeat(72))
	print("  %-34s %8s %10s %10s" % ["yapilandirma", "skor", "enerji", "O2 fazla"])
	print("-".repeat(72))

	_report(db, "referans cozum", SliceSolution.build(true))
	_report(db, "tahliyesiz (O2 kilitlenmesi)", SliceSolution.build(false))
	_report(db, "referans + 2 fazla panel", _with_extra_solar(2))
	_report(db, "referans - 1 panel (enerji acigi)", _with_fewer_solar(1))

	print("=".repeat(72))
	print("")
	quit(0)


func _report(db: ContentDb, label: String, rep: Replay) -> void:
	var sim := Replay.execute(db, rep, MAX_TICKS)
	var score := str(sim.win_tick) if sim.won else "-"
	var surplus := 0
	for n in sim.nodes:
		surplus += int(n.buf_out.get("o2", 0)) + int(n.buf_in.get("o2", 0))
	print("  %-34s %8s %10s %10d" % [
		label, score, "%d/%d" % [sim.energy_used, sim.energy_generated], surplus])


func _with_extra_solar(count: int) -> Replay:
	var rep := SliceSolution.build(true)
	for _i in count:
		rep.actions.append({ "tick": 0, "action": { "type": "build", "process": "solar_array" } })
	return rep


## Panel sayisini azaltmak dugum id'lerini kaydirir; kenarlar da ona gore kurulur.
func _with_fewer_solar(count: int) -> Replay:
	var rep := Replay.new()
	rep.scenario_id = "vs_bootstrap"
	rep.seed_value = 20260823
	var solar := 5 - count
	rep.record(0, { "type": "build", "process": "water_launch" })
	rep.record(0, { "type": "build", "process": "water_launch" })
	for _i in solar:
		rep.record(0, { "type": "build", "process": "solar_array" })
	rep.record(0, { "type": "build", "process": "electrolyzer" })
	rep.record(0, { "type": "build", "process": "electrolyzer" })
	rep.record(0, { "type": "build", "process": "propellant_depot" })
	rep.record(0, { "type": "build", "process": "o2_vent" })
	var elec_a := 3 + solar
	var elec_b := elec_a + 1
	var depot := elec_b + 1
	var vent := depot + 1
	rep.record(0, { "type": "connect", "from": 1, "to": elec_a, "resource": "water" })
	rep.record(0, { "type": "connect", "from": 2, "to": elec_b, "resource": "water" })
	rep.record(0, { "type": "connect", "from": elec_a, "to": depot, "resource": "h2" })
	rep.record(0, { "type": "connect", "from": elec_b, "to": depot, "resource": "h2" })
	rep.record(0, { "type": "connect", "from": elec_a, "to": depot, "resource": "o2" })
	rep.record(0, { "type": "connect", "from": elec_b, "to": depot, "resource": "o2" })
	rep.record(0, { "type": "connect", "from": elec_a, "to": vent, "resource": "o2" })
	rep.record(0, { "type": "connect", "from": elec_b, "to": vent, "resource": "o2" })
	return rep
