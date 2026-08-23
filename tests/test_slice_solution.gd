extends TestCase
## Denge testi: dikey dilim gercekten cozulebilir mi, ve tasarlanan gerilim
## gercekten baglayici mi?
##
## Bu test data/ icindeki sayilarin bekcisidir. Bir oran degistiginde once
## burasi kirilir — denge regresyonlarinin erken uyarisi (docs/02, §5).

const MAX_TICKS := 600


func expected_stages() -> Array[String]:
	return ["referans_cozum", "kilitlenme"]


func run() -> void:
	_test_reference_solution_wins()
	_test_without_vent_it_deadlocks()


func _test_reference_solution_wins() -> void:
	var db := ContentLoader.new().load_all()
	var sim := Replay.execute(db, SliceSolution.build(true), MAX_TICKS)

	check(sim.won, "referans cozum %d tick icinde kazanamadi (hiz: %d/%d birim/saat, sustain %d)" % [
		MAX_TICKS, sim.current_rate_per_hour(), db.scenario.victory.rate_per_hour, sim.sustain_progress()])
	if sim.won:
		lte(sim.win_tick, MAX_TICKS, "zafer tick'i butcenin disinda")
		gte(sim.win_tick, db.scenario.victory.sustain_ticks, "zafer suphesiz erken geldi")
	stage_done("referans_cozum")


func _test_without_vent_it_deadlocks() -> void:
	# Elektroliz 8:1 O2/H2 verir, motor 6:1 ister. Fazla oksijenin gidecek yeri
	# yoksa tampon dolar, geri basinc elektrolizorleri durdurur ve zincir kitlenir.
	# Bu KAZANMAMALI — kazanirsa dilimin merkez tasarim gerilimi yok demektir.
	var db := ContentLoader.new().load_all()
	var sim := Replay.execute(db, SliceSolution.build(false), MAX_TICKS)

	check(not sim.won,
		"tahliye olmadan da kazanildi — O2 fazlasi gerilimi baglayici degil")

	var stalled := 0
	for n in sim.nodes:
		if n.process_id == "electrolyzer" and n.state == Sim.NodeState.STALLED:
			stalled += 1
	gte(stalled, 1, "beklenen geri basinc olusmadi: hicbir elektrolizor durmus degil")
	stage_done("kilitlenme")
