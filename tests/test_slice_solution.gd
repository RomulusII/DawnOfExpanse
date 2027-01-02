extends TestCase
## Denge testi: dikey dilim gercekten cozulebilir mi, ve tasarlanan uc kisit
## gercekten baglayici mi?
##
## Bu test data/ icindeki sayilarin bekcisidir. Bir oran degistiginde once
## burasi kirilir — denge regresyonlarinin erken uyarisi (docs/02, §5).

## Kontrat kalkti (2026-12-10): referans us robotlarla kurulur; agir
## yapi elemani kapsul kapsul geldigi icin (2026-12-31) ~1700 tick.
const MAX_TICKS := 2400


func expected_stages() -> Array[String]:
	return ["referans_cozum", "o2_atimi", "golge_dongusu", "bitisiklik",
		"parcalanmaz", "yerlesim_kurallari", "basincli_govde", "kutle",
		"insaat_bolgesi", "gemi_limani", "baslangiclar"]


func run() -> void:
	_test_reference_solution_wins()
	_test_without_vent_it_deadlocks()
	_test_eclipse_is_real()
	_test_adjacency_placement()
	_test_station_never_splits()
	_test_placement_classes()
	_test_pressurized_body()
	_test_mass_scales_altitude()
	_test_build_zone()
	_test_ship_port()
	_test_starts()


func _test_reference_solution_wins() -> void:
	var db := ContentLoader.new().load_all()
	var goal := FuelGoal.new()
	var sim := goal.run(db, SliceSolution.build(true), MAX_TICKS)

	check(goal.reached, "referans cozum %d tick icinde yakit hedefine ulasamadi (hiz %d/%d, sustain %d, irtifa %d)" % [
		MAX_TICKS, goal.rate, FuelGoal.RATE_PER_HOUR, goal.sustain, sim.altitude])
	if goal.reached:
		gte(goal.reached_tick, FuelGoal.SUSTAIN_TICKS, "hedef suphesiz erken geldi")
		gte(sim.altitude, FuelGoal.MIN_ALTITUDE, "hedef aninda irtifa esigin altinda")
		check(not sim.brownout and not sim.shade_dark, "hedef aninda istasyon karartmada")
		check(not sim.overheat, "hedef aninda istasyon asiri isinmis")
	# Butun bir kosu boyunca kurulan her modul kilometre tasi listesinde.
	eq(unmarked(sim), [], "oynanan kosuda kurulu modul kilometre tasi listesinde yok")
	stage_done("referans_cozum")


func _test_without_vent_it_deadlocks() -> void:
	# Yakit Unitesi fazla oksijeni deposu dolunca kendisi atar: tahliye modulu
	# olmadan da zincir kilitlenmez (eskiden O2 geri basinci dilimin tuzagiydi).
	var db := ContentLoader.new().load_all()
	var goal := FuelGoal.new()
	var sim := goal.run(db, SliceSolution.build(false), MAX_TICKS)
	check(goal.reached, "ek radyatorsuz cozum hedefe ulasamadi (hiz %d, irtifa %d)" % [goal.rate, sim.altitude])
	gte(sim.amount_of("o2") + int(db.get_module("electrolyzer").process.outputs["o2"]), sim.capacity_of("o2"),
		"oksijen deposu dolmadi: atim sinanmadi")
	for m in sim.modules:
		if m.def_id == "electrolyzer":
			check(m.stall_reason != Sim.StallReason.OUTPUT_FULL, "dolu O2 yakit unitesini durdurdu")
	stage_done("o2_atimi")


func _test_eclipse_is_real() -> void:
	# Yorungenin 35 dakikasi golgede gecer; bu sure boyunca panel uretimi sifir
	# olmali ve istasyon bataryadan beslenmeli.
	var db := ContentLoader.new().load_all()
	var sim := Replay.execute(db, SliceSolution.build(true), 100)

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
	# docs/08: yalnizca izinli ciftler baglanir, yeni modul en az bir komsusuna
	# baglanmali; kanat yalnizca ayni tur kanada ya da omurgaya baglanir; dok,
	# itici ve tahliyenin bir yani bos kalir.
	var db := ContentLoader.new().load_all()
	var sim := Sim.new(db)
	for entry in SliceSolution.build().actions:
		sim.apply_action(entry["action"])

	# Referans yerlesimin kendisi kurallara uymali (her takma kabul edildi).
	eq(sim.modules.size(), 25, "referans yerlesimin bir modulu kurallara takildi")
	for m in sim.modules:
		var d := db.get_module(m.def_id)
		for nid in sim.neighbors_of(m.x, m.y):
			check(db.can_link(d, db.get_module(sim.get_module(nid).def_id)),
				"referans yerlesimde izinsiz komsuluk: %s" % m.def_id)

	# Hicbir komsusuna baglanamayan modul konamaz: ambar ve bataryalarin
	# arasindaki (2,2) hucresine panel.
	eq(sim.place_error(2, 2, "solar"), Sim.PlaceError.INCOMPATIBLE, "panel baglanamayacagi hucreye kondu")
	# Panel radyatore baglanmaz, radyator radyatore baglanir.
	eq(sim.place_error(1, -2, "solar"), Sim.PlaceError.INCOMPATIBLE, "panel yalnizca radyatore bitisik kondu")
	eq(sim.place_error(2, -3, "radiator"), Sim.PlaceError.OK, "radyator kanadi uzatilamadi")
	# Izinsiz komsu yan yana durabilir (kompakt us): tank kontrolun guneyine,
	# tezgaha baglanarak konur; kontrolle arasinda baglanti olmaz.
	eq(sim.place_error(0, 1, "tank_water"), Sim.PlaceError.OK, "izinsiz komsulukla birlikte baglanabilen tank konamadi")
	eq(sim.place_error(-1, -1, "docking"), Sim.PlaceError.OK, "basincli govdeye ikinci dok konamadi")
	# Batarya bankasi: kucuk-kucuk izinsiz, ama batarya bataryaya baglanir.
	# (-1,2) hucresinin tek dolu komsusu (-1,1)'deki batarya.
	check(db.can_link(db.get_module("battery"), db.get_module("battery")), "batarya bataryaya baglanmiyor")
	check(not db.can_link(db.get_module("battery"), db.get_module("o2_transfer")), "batarya baska kucuk module baglandi")
	check(not db.can_link(db.get_module("o2_transfer"), db.get_module("o2_transfer")), "ayni tur kucuk istisnasi bataryadan tasti")
	eq(sim.place_error(-1, 2, "o2_transfer"), Sim.PlaceError.INCOMPATIBLE, "O2 transferi yalnizca bataryaya bitisik kondu")
	eq(sim.place_error(-1, 2, "battery"), Sim.PlaceError.OK, "bataryanin yanina batarya konamadi")
	# Elektroliz ve yakit isleme artik basincsiz (agir sinif).
	check(not db.get_module("electrolyzer").pressurized, "elektroliz hala basincli")

	# Iticinin (-4,0) son bos yani kapatilamaz.
	check(sim.apply_action({ "type": "place", "x": -4, "y": -1, "module": "truss" }), "itici yanina omurga konamadi")
	check(sim.apply_action({ "type": "place", "x": -4, "y": 1, "module": "truss" }), "itici yanina ikinci omurga konamadi")
	eq(sim.place_error(-5, 0, "truss"), Sim.PlaceError.BLOCKS_FREE_SIDE, "iticinin son bos yani kapatildi")

	# Baglantisiz komsuluk ussu bir arada tutmaz: tank (0,1) yalnizca guney
	# omurgasina bagli; omurga sokulurse tank kontrolun yaninda kalsa da kopar.
	check(sim.apply_action({ "type": "place", "x": 0, "y": 1, "module": "tank_water" }), "tank kontrolun guneyine konamadi")
	eq(sim.remove_error(SliceSolution.TRUSS_S), Sim.RemoveError.SPLITS_STATION,
		"tek baglantisi giden tank yalnizca bitisiklikle usse bagli sayildi")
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
	# Us omurga uzerinden bagli kalir ama basincli govde ikiye bolunur: ortadaki
	# sokulurse yerinde basincli koridor kalir (tests/test_filler.gd), uctaki
	# iz birakmadan sokulur.
	eq(sim.remove_error(middle), Sim.RemoveError.OK, "ortadaki basincli modul sokulemiyor")
	eq(sim.remove_filler(middle), "corridor", "ortadaki basincli modulun yerinde koridor kalmali")
	eq(sim.remove_filler(tip), "", "uctaki basincli modulun yerinde bir sey kalmamali")
	check(sim.apply_action({ "type": "remove", "module": tip }), "uctaki basincli modul sokulemedi")
	check(sim.apply_action({ "type": "remove", "module": middle }), "uc sokulunce ortadaki sokulemedi")
	stage_done("basincli_govde")


func _test_mass_scales_altitude() -> void:
	# Surukleme ve itici referans kutle (91 t) icin yazildi: referans usun yakit
	# zinciri tam o kutlededir (robot istasyonu ayrica eklenir). Agir us ayni
	# alanla daha yavas, yarim kurulu (hafif) us daha hizli duser.
	var db := ContentLoader.new().load_all()
	var sim := Replay.execute(db, SliceSolution.build(true), 1800)
	eq(sim.station_mass, db.scenario.reference_mass + db.get_module("robot_station").mass,
		"referans usun kutlesi (robot istasyonu haric) referans kutle degil")
	var area := db.scenario.base_drag
	for m in sim.modules:
		if m.is_built():
			area += db.get_module(m.def_id).drag_area
	var scaled := Fixed.div_floor(db.scenario.drag_factor_milli * area * db.scenario.reference_mass
		+ sim.station_mass / 2, sim.station_mass)
	eq(sim.drag_per_tick, scaled * sim.air_density / 1000000, "surukleme kutleyle olceklenmedi")
	lte(sim.drag_per_tick, db.scenario.drag_factor_milli * area * sim.air_density / 1000000,
		"referanstan agir us daha hizli dusuyor")

	var light := Sim.new(db)
	light.step()
	var light_area := db.scenario.base_drag
	for m in light.modules:
		light_area += db.get_module(m.def_id).drag_area
	gte(light.drag_per_tick, db.scenario.drag_factor_milli * light_area * light.air_density / 1000000 + 1,
		"hafif istasyon referans kutledekinden hizli dusmuyor")
	stage_done("kutle")


func _test_build_zone() -> void:
	# Insaat kizagi (docs/08 §7): tek komsuyla ussun ucuna konur, komsunun tersi
	# yonunde 9x9 hucrelik bolge ayrilir (docs/11 G2); bolgeye modul konamaz, bolgeler
	# cakisamaz. Kontrol (0,0), dok (0,-1).
	var db := ContentLoader.new().load_all()
	var d := db.get_module("slipway")
	check(d != null and d.has_zone(), "kizak tanimi ya da bolgesi yok")
	var sim := Sim.new(db)
	check(sim.apply_action({ "type": "buy_license", "license": "shipbuilding" }), "gemi insa lisansi alinamadi")
	check(sim.apply_action({ "type": "place", "x": 1, "y": 0, "module": "truss" }), "omurga 1 konamadi")
	check(sim.apply_action({ "type": "place", "x": 2, "y": 0, "module": "truss" }), "omurga 2 konamadi")
	check(sim.apply_action({ "type": "place", "x": 3, "y": 0, "module": "slipway" }), "uctaki kizak konamadi")
	var east := sim.module_at(3, 0)
	eq(east.zone_dir, "e", "bolge komsunun tersine bakmiyor")
	# Bolge: x 4..12, y -4..4
	eq(sim.zone_owner_at(4, 0), east.id, "kizagin onu bolgede degil")
	eq(sim.zone_owner_at(12, 0), east.id, "bolge 9 hucre uzanmiyor")
	eq(sim.zone_owner_at(13, 0), 0, "bolge 9 hucreden uzun")
	eq(sim.zone_owner_at(4, 4), east.id, "bolge 9 hucre genis degil")
	eq(sim.zone_owner_at(4, 5), 0, "bolge 9 hucreden genis")
	eq(sim.zone_owner_at(3, 1), 0, "kizagin yani bolgeye girdi")
	eq(sim.place_error(4, 0, "truss"), Sim.PlaceError.IN_BUILD_ZONE, "bolgeye omurga kondu")
	eq(sim.place_error(3, 1, "truss"), Sim.PlaceError.OK, "kizagin yanina omurga konamadi")

	# Iki komsulu hucre: kizak ucta degil.
	check(sim.apply_action({ "type": "place", "x": 0, "y": -2, "module": "truss" }), "dok ustu omurga konamadi")
	eq(sim.place_error(1, -1, "slipway"), Sim.PlaceError.SLIPWAY_EDGE, "iki komsulu hucreye kizak kondu")
	# (2,-1) kuzeye bakar: bolgesi (0,-2)'deki omurgayi icine alir.
	eq(sim.place_error(2, -1, "slipway"), Sim.PlaceError.ZONE_BLOCKED, "bolgesi modulun ustune dusen kizak kondu")
	# (1,1) guneye bakar: bolgesi (x -3..5, y 2..10) dogu bolgesiyle cakisir.
	eq(sim.place_error(1, 1, "slipway"), Sim.PlaceError.ZONE_OVERLAP, "cakisan bolgeli kizak kondu")

	# Bati ucunda ikinci kizak: bolgeler ayrik, kurulabilir.
	check(sim.apply_action({ "type": "place", "x": -1, "y": 0, "module": "truss" }), "bati omurgasi konamadi")
	check(sim.apply_action({ "type": "place", "x": -2, "y": 0, "module": "slipway" }), "ikinci kizak konamadi")
	eq(sim.build_zones().size(), 2, "iki kizagin iki bolgesi yok")
	eq(sim.clone().zone_owner_at(4, 0), east.id, "kopya bolgeyi kaybetti")

	# Kizak sokulunce bolge bosalir.
	check(sim.apply_action({ "type": "remove", "module": east.id }), "kizak sokulemedi")
	eq(sim.zone_owner_at(4, 0), 0, "sokulen kizagin bolgesi kaldi")
	eq(sim.place_error(3, 0, "truss"), Sim.PlaceError.OK, "bosalan hucreye omurga konamadi")
	stage_done("insaat_bolgesi")


func _test_ship_port() -> void:
	# Gemi Limani (docs/11 G9): kafes sinifi, her module bitisik; 9x9 gemi alani
	# yalniz limanlar arasinda cakisamaz. Kontrol (0,0), dok (0,-1).
	var db := ContentLoader.new().load_all()
	var d := db.get_module("ship_port")
	check(d != null and d.port_area == 9 and d.berths == 1, "liman tanimi eksik")
	var sim := Sim.new(db)
	eq(sim.place_error(1, 0, "ship_port"), Sim.PlaceError.LOCKED, "lisanssiz liman konabildi")
	check(sim.apply_action({ "type": "buy_license", "license": "shipbuilding" }), "gemi insa lisansi alinamadi")
	check(sim.apply_action({ "type": "place", "x": 1, "y": 0, "module": "ship_port" }), "liman konamadi")
	eq(sim.place_error(0, 1, "ship_port"), Sim.PlaceError.PORT_OVERLAP, "alani cakisan ikinci liman kondu")
	eq(sim.place_error(2, 0, "truss"), Sim.PlaceError.OK, "liman alani us modulunu engelliyor")
	eq(sim.port_areas().size(), 1, "liman alani yok")
	eq(sim.port_areas()[0]["x0"], -3, "liman alani limana ortali degil")
	check(sim.apply_action({ "type": "commit" }), "tasari onaylanamadi")
	var port := sim.module_at(1, 0)
	build_now(sim, port)
	var dock := sim.module_at(0, -1)
	# Gemi once limana, siparis yalniz doka; iskele sayisi limani saymaz.
	eq(sim._find_free_berth({}, true), port.id, "gemi limana yanasmiyor")
	eq(sim._find_free_berth({}), dock.id, "siparis limani aldi")
	eq(sim._find_free_berth({ port.id: 1 }, true), 0, "dolu limanda gemi doka gecti (yalniz limana yanasir)")
	eq(sim.berth_total(), db.get_module("docking").berths, "iskele sayisi limani sayiyor")
	# Gelen gemi limana yanasir ve isini bitirince de limanda kalir (dok agzini
	# birakirdi); liman sokulunce ayrilir.
	var sh := sim.spawn_ship_from_earth("work_ship")
	var guard := 0
	while sh.state == Sim.ShipState.TRANSIT and guard < 20000:
		sim.step()
		guard += 1
	for _i in 5:
		sim.step()
	eq(sh.berth, port.id, "gelen gemi limana yanasmadi")
	check(sim.ship_at_port(port.id) == sh, "limandaki gemi bulunmuyor")
	check(sim.apply_action({ "type": "remove", "module": port.id }), "liman sokulemedi")
	eq(sh.berth, 0, "sokulen limandaki gemi ayrilmadi")
	check(sim.ship_at_port(port.id) == null, "sokulen limanda gemi kaldi")
	stage_done("gemi_limani")


## Baslangic duzenleri (scenario.json "starts"): her modul kurallara uyarak
## kurulu gelir; kolay ve normal istasyon kendi basina yorungede kalir, isinmaz,
## karartmaya girmez. Zor yalnizca kontrol ve dokla baslar.
func _test_starts() -> void:
	var db := ContentLoader.new().load_all()
	var base := Sim.new(db)
	eq(base.start_id, db.scenario.base_start, "oyun disi simulasyon base_start ile baslamadi")
	for stid in db.scenario.start_order:
		var sd: ContentDb.StartDef = db.scenario.starts[stid]
		var sim := Sim.new(db, "", null, stid)
		eq(sim.start_id, stid, "%s: baslangic kaydedilmedi" % stid)
		eq(sim.modules.size(), base.modules.size() + sd.layout.size(),
			"%s: duzenin bir modulu kurallara takildi" % stid)
		for m in sim.modules:
			check(m.is_built(), "%s: %s kurulu gelmedi" % [stid, m.def_id])
		for rid in sd.fill:
			eq(sim.amount_of(rid), sim.capacity_of(rid), "%s: %s dolu gelmedi" % [stid, rid])
		if sd.layout.is_empty():
			continue
		check(sim.robot_count() > base.robot_count(), "%s: robot istasyonunda robot yok" % stid)
		var bad := 0
		for _i in Fixed.TICKS_PER_DAY * 2:
			sim.step()
			if sim.brownout or sim.shade_dark or sim.overheat:
				bad += 1
		eq(bad, 0, "%s: bos istasyon karartmaya ya da asiri isinmaya girdi" % stid)
		gte(sim.altitude, db.scenario.thrust_setpoint, "%s: itici irtifayi tutmadi" % stid)
		# Kaydin yuklenmesi baslangici korur.
		var loaded := Sim.from_dict(db, JSON.parse_string(JSON.stringify(sim.to_dict())))
		check(loaded != null and loaded.start_id == stid, "%s: kayit baslangici kaybetti" % stid)
	stage_done("baslangiclar")
