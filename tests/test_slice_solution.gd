extends TestCase
## Denge testi: dikey dilim gercekten cozulebilir mi, ve tasarlanan uc kisit
## gercekten baglayici mi?
##
## Bu test data/ icindeki sayilarin bekcisidir. Bir oran degistiginde once
## burasi kirilir — denge regresyonlarinin erken uyarisi (docs/02, §5).

const MAX_TICKS := 600


func expected_stages() -> Array[String]:
	return ["referans_cozum", "o2_kilitlenmesi", "golge_dongusu", "port_butcesi",
		"zincir_siniri"]


func run() -> void:
	_test_reference_solution_wins()
	_test_without_vent_it_deadlocks()
	_test_eclipse_is_real()
	_test_port_budget_is_binding()
	_test_chain_limit_is_binding()


func _test_reference_solution_wins() -> void:
	var db := ContentLoader.new().load_all()
	var sim := Replay.execute(db, SliceSolution.build(true), MAX_TICKS)

	check(sim.won, "referans cozum %d tick icinde kazanamadi (hiz %d/%d, sustain %d, irtifa %d)" % [
		MAX_TICKS, sim.current_rate_per_hour(), db.scenario.victory.rate_per_hour,
		sim.sustain_progress(), sim.altitude])
	if sim.won:
		gte(sim.win_tick, db.scenario.victory.sustain_ticks, "zafer suphesiz erken geldi")
		gte(sim.altitude, db.scenario.victory.min_altitude, "zafer aninda irtifa esigin altinda")
		check(not sim.brownout, "zafer aninda istasyon karartmada")
		check(not sim.overheat, "zafer aninda istasyon asiri isinmis")
	stage_done("referans_cozum")


func _test_without_vent_it_deadlocks() -> void:
	# Elektroliz 8:1 O2/H2 verir, motor 6:1 ister. Fazla oksijenin gidecek yeri
	# yoksa gaz tanki dolar, geri basinc elektrolizoru durdurur, zincir kitlenir.
	# Bu KAZANMAMALI — kazanirsa dilimin merkez tasarim gerilimi yok demektir.
	var db := ContentLoader.new().load_all()
	var sim := Replay.execute(db, SliceSolution.build(false), MAX_TICKS)

	check(not sim.won, "tahliye olmadan da kazanildi — O2 fazlasi gerilimi baglayici degil")

	# Geri basincin olcusu stogun TAM dolu olmasi degildir: elektrolizor, bir
	# sonraki cevrimin 8 kg'lik ciktisi sigmadigi anda durur. Yani tikanma
	# noktasi kapasitenin bir cevrim altindadir.
	var cycle_output: int = int(db.get_module("electrolyzer").process.outputs["o2"])
	gte(sim.amount_of("o2") + cycle_output, sim.capacity_of("o2") + 1,
		"beklenen geri basinc olusmadi: oksijen icin hala yer var")

	var stalled := 0
	for m in sim.modules:
		if m.def_id == "electrolyzer" and m.state == Sim.ModuleState.STALLED:
			stalled += 1
	gte(stalled, 1, "oksijen tikanmasina ragmen elektrolizor durmus degil")
	stage_done("o2_kilitlenmesi")


func _test_eclipse_is_real() -> void:
	# Yorungenin 35 dakikasi golgede gecer; bu sure boyunca panel uretimi sifir
	# olmali ve istasyon bataryadan beslenmeli.
	var db := ContentLoader.new().load_all()
	# Zafer kazanilmis bir simulasyonda step() no-op'tur; olcum penceresi
	# dolmadan zafer mumkun olmadigi icin 100 tick guvenli bir baslangictir.
	var sim := Replay.execute(db, SliceSolution.build(true), 100)
	check(not sim.won, "olcum penceresinden once zafer geldi — test anlamsiz olur")

	var sunlit_seen := false
	var eclipse_seen := false
	var eclipse_gen := -1
	for _i in Fixed.ORBIT_TICKS:
		sim.step()
		if sim.sunlit:
			sunlit_seen = true
		else:
			eclipse_seen = true
			eclipse_gen = sim.power_generated
	check(sunlit_seen, "bir yorunge boyunca hic gunes gorulmedi")
	check(eclipse_seen, "bir yorunge boyunca hic golgeye girilmedi")
	eq(eclipse_gen, 0, "golgedeyken panel hala uretiyor")
	stage_done("golge_dongusu")


func _test_port_budget_is_binding() -> void:
	# Uc modulleri (panel, tank, radyator) DOGRUSALDIR: yalnizca geldikleri
	# yonun karsisina uzarlar. Yana dallanma omurganin ayricaligidir; boylece
	# kollar duz kalir ve buyume omurga odemeyi gerektirir.
	var db := ContentLoader.new().load_all()
	var sim := Sim.new(db)
	for entry in SliceSolution.build().actions:
		sim.apply_action(entry["action"])

	var solar_id := 0
	for m in sim.modules:
		if m.def_id == "solar":
			solar_id = m.id
			break
	gte(solar_id, 1, "referans cozumde panel bulunamadi")

	# Bu panel omurganin kuzeyine takilidir; tek acik yonu kuzey olmalidir.
	eq(sim.free_ports(solar_id).size(), 1, "dogrusal modulun birden fazla acik yonu var")
	check(sim.free_ports(solar_id).has("n"), "dogrusal modul geldigi yonun karsisina uzamiyor")
	check(not sim.apply_action({ "type": "attach", "parent": solar_id, "dir": "e", "module": "truss" }),
		"dogrusal modul yana dallandi")
	check(sim.apply_action({ "type": "attach", "parent": solar_id, "dir": "n", "module": "solar" }),
		"dogrusal modulun karsi portu baglanti kabul etmedi")

	# Kok modul sokulemez, uzerine modul takilmis modul de sokulemez.
	check(not sim.apply_action({ "type": "remove", "module": SliceSolution.CONTROL }),
		"kok modul sokulebildi")
	check(not sim.apply_action({ "type": "remove", "module": SliceSolution.TRUSS_W1 }),
		"uzerinde modul olan omurga sokulebildi — istasyon parcalanabilir")
	stage_done("port_butcesi")


func _test_chain_limit_is_binding() -> void:
	# Dogrusal modul sinirsiz uzayamaz: tek bir omurga portundan bitimsiz panel
	# dizisi cikabilseydi port butcesi anlamini yitirirdi.
	var db := ContentLoader.new().load_all()
	var sim := Sim.new(db)
	for entry in SliceSolution.build().actions:
		sim.apply_action(entry["action"])

	var limit := db.get_module("solar").max_chain
	gte(limit, 1, "panel icin zincir siniri tanimlanmamis")

	var tip := 0
	for m in sim.modules:
		if m.def_id == "solar":
			tip = m.id
			break
	gte(tip, 1, "referans cozumde panel bulunamadi")

	# Referans cozumdeki panel zincirin ilk halkasi; siniri dolduracak kadar uzat.
	for link in range(2, limit + 1):
		check(sim.apply_action({ "type": "attach", "parent": tip, "dir": "n", "module": "solar" }),
			"zincir sinirindan once panel eklenemedi (halka %d/%d)" % [link, limit])
		tip = sim.modules[sim.modules.size() - 1].id
	check(not sim.apply_action({ "type": "attach", "parent": tip, "dir": "n", "module": "solar" }),
		"zincir siniri asildi: %d halkadan fazlasi kabul edildi" % limit)
	stage_done("zincir_siniri")
