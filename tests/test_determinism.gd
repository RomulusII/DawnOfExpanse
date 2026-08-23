extends TestCase
## ZORUNLU TEST 2 (docs/02, §5): ayni seed + ayni eylem listesi -> bit-birebir
## ayni son durum. Skor dogrulamasinin tamami buna dayanir.

const MAX_TICKS := 400


func expected_stages() -> Array[String]:
	return ["rng", "replay", "ayrisma"]


func run() -> void:
	_test_rng()
	_test_replay_reproducibility()
	_test_divergence_is_detected()


func _test_rng() -> void:
	var a := DetRng.new(12345)
	var b := DetRng.new(12345)
	var c := DetRng.new(12346)
	var seq_a: Array[int] = []
	var seq_b: Array[int] = []
	var seq_c: Array[int] = []
	for _i in 64:
		seq_a.append(a.next())
		seq_b.append(b.next())
		seq_c.append(c.next())
	eq(seq_a, seq_b, "ayni seed farkli dizi uretti")
	check(seq_a != seq_c, "farkli seed ayni diziyi uretti")
	for v in seq_a:
		check(v >= 0, "RNG negatif deger uretti: %d" % v)
	stage_done("rng")


func _test_replay_reproducibility() -> void:
	# Icerik iki kez BAGIMSIZ yuklenir: paylasilan durum uzerinden sizinti olmasin.
	var db1 := ContentLoader.new().load_all()
	var db2 := ContentLoader.new().load_all()
	var rep := SliceSolution.build()

	var sim1 := Replay.execute(db1, rep, MAX_TICKS)
	var sim2 := Replay.execute(db2, rep, MAX_TICKS)

	eq(sim1.tick, sim2.tick, "iki kosu farkli tick'te bitti")
	eq(sim1.won, sim2.won, "iki kosunun zafer durumu farkli")
	eq(sim1.win_tick, sim2.win_tick, "iki kosunun skoru farkli")
	eq(sim1.fingerprint(), sim2.fingerprint(), "son durum parmak izleri farkli")

	# Ara noktalarda da ayrisma olmamali (sonda tesadufen ortusme ihtimaline karsi).
	var a := Sim.new(ContentLoader.new().load_all())
	var b := Sim.new(ContentLoader.new().load_all())
	for entry in rep.actions:
		a.apply_action(entry["action"])
		b.apply_action(entry["action"])
	for i in 200:
		a.step()
		b.step()
		if i % 25 == 0:
			eq(a.fingerprint(), b.fingerprint(), "tick %d icinde ayrisma" % a.tick)
	stage_done("replay")


func _test_divergence_is_detected() -> void:
	# Parmak izi gercekten ayirt ediyor mu? Etmiyorsa yukaridaki testler bos yere gecer.
	var db := ContentLoader.new().load_all()
	var sim_a := Replay.execute(db, SliceSolution.build(true), 120)
	var sim_b := Replay.execute(db, SliceSolution.build(false), 120)
	check(sim_a.fingerprint() != sim_b.fingerprint(),
		"parmak izi farkli kosulari ayirt edemiyor — determinizm testleri anlamsiz olur")
	stage_done("ayrisma")
