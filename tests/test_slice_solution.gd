extends TestCase
## Denge testi: dikey dilim gercekten cozulebilir mi, ve tasarlanan uc kisit
## gercekten baglayici mi?
##
## Bu test data/ icindeki sayilarin bekcisidir. Bir oran degistiginde once
## burasi kirilir — denge regresyonlarinin erken uyarisi (docs/02, §5).

const MAX_TICKS := 600


func expected_stages() -> Array[String]:
	return ["referans_cozum", "o2_kilitlenmesi", "golge_dongusu", "bitisiklik",
		"parcalanmaz", "yerlesim_kurallari", "basincli_govde"]


func run() -> void:
	_test_reference_solution_wins()
	_test_without_vent_it_deadlocks()
	_test_eclipse_is_real()
	_test_adjacency_placement()
	_test_station_never_splits()
	_test_placement_classes()
	_test_pressurized_body()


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


func _test_adjacency_placement() -> void:
	# Proje karari (docs/05): port butcesi yok. Usse bitisik her bos hucreye
	# modul konabilir; bitisik olmayan ya da dolu hucreye konamaz.
	var db := ContentLoader.new().load_all()
	var sim := Sim.new(db)
	for entry in SliceSolution.build().actions:
		sim.apply_action(entry["action"])

	var solar: Sim.StationModule = null
	for m in sim.modules:
		if m.def_id == "solar":
			solar = m
			break
	check(solar != null, "referans cozumde panel bulunamadi")
	if solar == null:
		return

	# Eskiden "dogrusal" olan panel artik yana da dallanabilir.
	# Panelin uc acik yonunden hangisi bossa oraya omurga konabilmeli.
	var free := sim.free_ports(solar.id)
	check(not free.is_empty(), "panelin cevresinde bos hucre yok")
	if not free.is_empty():
		var dir: String = free[0]
		check(sim.apply_action({ "type": "place", "x": solar.x + Fixed.dir_delta_x(dir),
			"y": solar.y + Fixed.dir_delta_y(dir), "module": "truss" }), "panelin yanina modul konamadi")
	# Ayni hucreye ikinci modul, uzak hucreye modul ve kok tipi reddedilir.
	check(not sim.apply_action({ "type": "place", "x": 0, "y": 0, "module": "truss" }),
		"dolu hucreye modul kondu")
	check(not sim.apply_action({ "type": "place", "x": 40, "y": 40, "module": "truss" }),
		"usse bitisik olmayan hucreye modul kondu")
	check(not sim.apply_action({ "type": "place", "x": 0, "y": 2, "module": "control" }),
		"ikinci kok modul kondu")
	# Eski "attach" bicimi ayni kurala cevrilir (eski replay'ler gecerli kalir).
	check(sim.apply_action({ "type": "attach", "parent": solar.id, "dir": "n", "module": "solar" })
		or sim.module_at(solar.x, solar.y - 1) != null, "eski attach bicimi calismadi")
	stage_done("bitisiklik")


func _test_station_never_splits() -> void:
	# Kok modul sokulemez; ussu ikiye bolecek modul de sokulemez. Uctaki
	# modul ise ustunde baska modul olsa bile sokulur — agac kurali yok.
	var db := ContentLoader.new().load_all()
	var sim := Sim.new(db)
	for entry in SliceSolution.build().actions:
		sim.apply_action(entry["action"])

	check(not sim.apply_action({ "type": "remove", "module": SliceSolution.CONTROL }),
		"kok modul sokulebildi")
	# Bati ucundaki omurga iticiyi tasiyan tek baglanti: sokulurse itici kopar.
	check(not sim.apply_action({ "type": "remove", "module": SliceSolution.TRUSS_W3 }),
		"iticiyi koparan omurga sokulebildi — istasyon parcalanabilir")
	var thruster := 0
	for m in sim.modules:
		if m.def_id == "thruster":
			thruster = m.id
	check(sim.apply_action({ "type": "remove", "module": thruster }), "uctaki itici sokulemedi")
	stage_done("parcalanmaz")


func _test_placement_classes() -> void:
	# docs/08: yan yana gelen her cift izinli olmali; kanat yalnizca ayni tur
	# kanada ya da omurgaya eklenir; dok, itici ve tahliyenin bir yani bos kalir.
	var db := ContentLoader.new().load_all()
	var sim := Sim.new(db)
	for entry in SliceSolution.build().actions:
		sim.apply_action(entry["action"])

	# Referans yerlesimin kendisi kurallara uymali (her takma kabul edildi).
	eq(sim.modules.size(), 24, "referans yerlesimin bir modulu kurallara takildi")
	for m in sim.modules:
		var d := db.get_module(m.def_id)
		for nid in sim.neighbors_of(m.x, m.y):
			check(db.can_link(d, db.get_module(sim.get_module(nid).def_id)),
				"referans yerlesimde izinsiz komsuluk: %s" % m.def_id)

	# Agir ekipmanin yanina panel konamaz (ambar 2,1 -> 2,2).
	eq(sim.place_error(2, 2, "solar"), Sim.PlaceError.INCOMPATIBLE, "panel ambarin yanina kondu")
	# Panel radyatore eklenemez, radyator radyatore eklenir (radyator kanadi 2,-1 / 2,-2).
	eq(sim.place_error(1, -2, "solar"), Sim.PlaceError.INCOMPATIBLE, "panel radyatorun yanina kondu")
	eq(sim.place_error(2, -3, "radiator"), Sim.PlaceError.OK, "radyator kanadi uzatilamadi")
	# Basincli govdeye yalnizca basincli, omurga ya da dis platform bitisir.
	eq(sim.place_error(0, 1, "tank_water"), Sim.PlaceError.INCOMPATIBLE, "tank kontrole bitisik kondu")
	eq(sim.place_error(0, 1, "docking"), Sim.PlaceError.INCOMPATIBLE, "dok tezgahin yanina kondu")
	eq(sim.place_error(-1, -1, "docking"), Sim.PlaceError.OK, "basincli govdeye ikinci dok konamadi")
	# Elektroliz ve yakit isleme artik basincsiz (agir sinif).
	check(not db.get_module("electrolyzer").pressurized, "elektroliz hala basincli")
	check(not db.get_module("propellant_plant").pressurized, "yakit isleme hala basincli")

	# Iticinin (-4,0) son bos yani kapatilamaz.
	check(sim.apply_action({ "type": "place", "x": -4, "y": -1, "module": "truss" }), "itici yanina omurga konamadi")
	check(sim.apply_action({ "type": "place", "x": -4, "y": 1, "module": "truss" }), "itici yanina ikinci omurga konamadi")
	eq(sim.place_error(-5, 0, "truss"), Sim.PlaceError.BLOCKS_FREE_SIDE, "iticinin son bos yani kapatildi")
	stage_done("yerlesim_kurallari")


func _test_pressurized_body() -> void:
	# Basincli moduller tek govde olusturur: yeni basincli modul basincli govdeye
	# bitisik olmali, ortadaki basincli modul sokulemez.
	var db := ContentLoader.new().load_all()
	var sim := Sim.new(db)
	check(sim.apply_action({ "type": "place", "x": 1, "y": 0, "module": "truss" }), "omurga konamadi")
	eq(sim.place_error(2, 0, "docking"), Sim.PlaceError.PRESSURE_DETACHED,
		"yalnizca omurgaya bitisik basincli modul kondu")

	# Govde: dok (0,-1) - dok2 (1,-1) - dok3 (2,-1); altinda omurga yolu.
	check(sim.apply_action({ "type": "place", "x": 1, "y": -1, "module": "docking" }), "ikinci dok konamadi")
	var middle := sim.module_at(1, -1).id
	check(sim.apply_action({ "type": "place", "x": 2, "y": 0, "module": "truss" }), "ikinci omurga konamadi")
	check(sim.apply_action({ "type": "place", "x": 2, "y": -1, "module": "docking" }), "ucuncu dok konamadi")
	var tip := sim.module_at(2, -1).id
	# Us omurga uzerinden bagli kalir ama basincli govde ikiye bolunur.
	eq(sim.remove_error(middle), Sim.RemoveError.SPLITS_PRESSURE, "ortadaki basincli modul sokulebildi")
	check(sim.apply_action({ "type": "remove", "module": tip }), "uctaki basincli modul sokulemedi")
	check(sim.apply_action({ "type": "remove", "module": middle }), "uc sokulunce ortadaki sokulemedi")
	stage_done("basincli_govde")
