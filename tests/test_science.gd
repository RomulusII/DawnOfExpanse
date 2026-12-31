extends TestCase
## Bilim (docs/14, docs/05 "Tek bilim"): Dunya enstitusu (kredi -> puan) ve
## yorunge ARGE cekirdegi ayni siraya puan verir; laboratuvar sarti, seviyeler,
## etkiler, arastirma kilitleri. Arastirma gemisinin agaci yok: adaylardaki
## anomalileri cozer, cozulen anomali bagli dugumlerin kilidini acar.

const LIMIT := 20000


## Paket iki parcada kosar (paralel kosuda ayri surecler): "ana" bu dosya,
## "donus" test_science_donus.gd (geri cagirma ve acil yakit).
func part() -> String:
	return "ana"


func expected_stages() -> Array[String]:
	if part() == "donus":
		return ["donus"]
	return ["icerik", "enstitu", "kuyruk", "seviyeler", "yorunge", "tek_havuz", "etkiler",
		"kilitler", "anomali", "kayit"]


func run() -> void:
	var db := ContentLoader.new().load_all()
	# Bu paket gunlerce kosar; yorungeden dusme (test_economy) konusu degil.
	db.scenario.drag_factor_milli = 0
	if part() == "donus":
		var s2 := _fly(db)
		_test_recall(db, s2, s2.ships[0], s2.visible_targets()[0])
		return
	_test_content(db)
	_test_institute(db)
	_test_queue(db)
	_test_levels(db)
	_test_orbit(db)
	_test_pool(db)
	_test_effects(db)
	_test_locks(db)
	var sim := _test_ship(db)
	_test_save(db, sim)


# --------------------------------------------------------------- yardimcilar ---

func _hours(sim: Sim, n: int) -> void:
	for _i in n * Fixed.TICKS_PER_HOUR:
		sim.step()


## Saat basina kadar ilerler (puanlar saat basinda dagitilir).
func _to_hour(sim: Sim) -> void:
	sim.step()
	while sim.tick % Fixed.TICKS_PER_HOUR != 0:
		sim.step()


func _run_until(sim: Sim, cond: Callable) -> void:
	var guard := 0
	while not cond.call() and guard < LIMIT:
		sim.step()
		guard += 1


## Modulu ilk uygun hucreye (near verilirse onun yanina) koyar ve kurulmus
## sayar: testin konusu insaat degil.
func _place_built(sim: Sim, def_id: String, near: Sim.StationModule = null, at: Array = []) -> Sim.StationModule:
	var cells: Array = []
	if not at.is_empty():
		cells.append(at)
	elif near != null:
		for dir in Fixed.DIRS:
			cells.append([near.x + Fixed.dir_delta_x(dir), near.y + Fixed.dir_delta_y(dir)])
	else:
		for r in range(1, 6):
			for y in range(-r, r + 1):
				for x in range(-r, r + 1):
					cells.append([x, y])
	for c in cells:
		if sim.place_error(c[0], c[1], def_id) == Sim.PlaceError.OK:
			sim.apply_action({ "type": "place", "x": c[0], "y": c[1], "module": def_id })
			sim.apply_action({ "type": "commit" })
			var m := sim.module_at(c[0], c[1])
			build_now(sim, m)
			return m
	return null


## Cekirdege bitisik OLMAYAN, ama basincli bir modulun yanindaki hucreye kurar.
func _place_away(sim: Sim, def_id: String, core: Sim.StationModule) -> Sim.StationModule:
	for p in sim.modules:
		if not sim.content.get_module(p.def_id).pressurized or p.id == core.id:
			continue
		for dir in Fixed.DIRS:
			var x: int = p.x + Fixed.dir_delta_x(dir)
			var y: int = p.y + Fixed.dir_delta_y(dir)
			if absi(x - core.x) + absi(y - core.y) <= 1:
				continue
			if sim.place_error(x, y, def_id) == Sim.PlaceError.OK:
				return _place_built(sim, def_id, null, [x, y])
	return null


func _rich(db: ContentDb) -> Sim:
	var sim := Sim.new(db)
	sim.credits = 10000000
	give_port(sim)
	return sim


# ------------------------------------------------------------------- asamalar ---

func _test_content(db: ContentDb) -> void:
	gte(db.science_order.size(), 26, "bilim dugumleri eksik")
	var tools: Array = []
	for pid in db.ship_part_order:
		if db.get_ship_part(pid).instrument:
			tools.append(pid)
	eq(tools, ["science_deck", "lander"], "arastirma aletleri (Bilim Guvertesi + inis araci)")
	eq(db.anomaly_order.size(), 4, "anomali sayisi")
	var labs := 0
	for nid in db.science_order:
		var addon := db.get_science(nid).addon
		labs += 1 if addon != "" else 0
		check(addon == "" or not db.get_module(addon).rd_addon.is_empty(), "%s: '%s' laboratuvar degil" % [nid, addon])
	gte(labs, 20, "laboratuvar isteyen dugum az: ussun bilimle bagi koptu")
	var a := db.get_anomaly("an_water")
	eq(db.anomaly_at(db.anomaly_target(a).id), a, "adaydaki anomali bulunamadi")
	eq(db.anomaly_unlocks("an_surface"), ["mad_dig", "mad_surface"] as Array[String], "anomalinin actiklari")
	var n := db.get_science("kim_electro")
	eq(db.level_cost(db.get_science("mal_simulant"), 1), 200, "K kademe I bedeli")
	eq(db.level_cost(n, 2), 400, "A seviye 2 bedeli taban x 2 degil")
	var t := db.get_science("enj_pv")
	eq(db.level_cost(t, 1), 600, "T kademe II bedeli")
	eq(db.level_cost(t, 2), 900, "T ikinci seviye %50 artmadi")
	eq(db.get_science("mal_composite").addon, "lab_materials", "kompozitin laboratuvari")
	eq(db.get_science("mal_simulant").addon, "", "laboratuvarsiz dugum laboratuvar istiyor")
	for mid in ["rd_core", "lab_materials", "lab_process", "lab_fluids", "lab_bio", "lab_power",
			"lab_propulsion", "observatory", "exposure_platform"]:
		check(db.get_module(mid) != null, "%s tanimli degil" % mid)
	check(db.get_module("rd_core").rd_core, "ARGE cekirdegi isaretli degil")
	eq(db.get_module("observatory").rd_addon, ["kes", "mad"] as Array[String], "gozlemevi alanlari")
	var sim := Sim.new(db)
	check(sim.module_unlocked("rd_core"), "ARGE cekirdegi baslangicta kilitli")
	eq(sim.institute_level, 0, "baslangicta enstitu var")
	eq(sim.research_blocker("mal_simulant"), "no_lab", "laboratuvarsiz dugum arastirilabilir")
	stage_done("icerik")


func _test_institute(db: ContentDb) -> void:
	var sim := Sim.new(db)
	sim.apply_action({ "type": "auto_fluid", "resource": "propellant", "mode": "buy", "on": false })
	sim.credits = db.science.institute_found - 1 - db.scenario.credit_limit
	check(not sim.apply_action({ "type": "found_institute" }), "kredisiz enstitu kuruldu")
	sim.credits = 1000000
	check(sim.apply_action({ "type": "found_institute" }), "enstitu kurulamadi")
	eq(sim.credits, 1000000 - db.science.institute_found, "kurulus bedeli")
	check(not sim.apply_action({ "type": "found_institute" }), "ikinci enstitu kuruldu")
	eq(sim.institute_level, 1, "enstitu seviyesi")
	eq(sim.institute_budget, 500, "kurulusta butce tavanda degil")
	check(sim.apply_action({ "type": "institute_budget", "budget": 99999 }), "butce ayarlanamadi")
	eq(sim.institute_budget, 500, "butce tavani asildi")
	# Kuyruk bosken harcama yok.
	var before := sim.credits
	_hours(sim, 2)
	eq(sim.credits, before, "arastirma yokken butce harcandi")
	check(sim.apply_action({ "type": "queue_research", "node": "mal_simulant" }), "kuyruga eklenemedi")
	before = sim.credits
	_to_hour(sim)
	eq(sim.credits, before - 500, "saatlik butce odenmedi")
	eq(sim.research_points("mal_simulant"), 50, "butce/10 puan verilmedi")
	eq(sim.research_rate, 50, "arastirma hizi")
	# Kredi (hat dahil) yetmezse puan yok.
	sim.credits = 100 - db.scenario.credit_limit
	_to_hour(sim)
	eq(sim.research_points("mal_simulant"), 50, "odenmeyen butce puan verdi")
	check(sim.institute_unpaid, "odenmeyen butce isaretlenmedi")
	sim.credits = 1000000
	_hours(sim, 4)
	eq(sim.research_level("mal_simulant"), 1, "kesif bitmedi")
	check(not sim.is_queued("mal_simulant"), "biten dugum kuyrukta kaldi")
	# Yukseltme: bedel ve sure; bitince tavan artar.
	var nxt := sim.institute_next()
	check(sim.apply_action({ "type": "upgrade_institute" }), "enstitu yukseltilemedi")
	check(not sim.apply_action({ "type": "upgrade_institute" }), "yukseltme sirasinda ikinci yukseltme")
	_hours(sim, int(nxt["upgrade_ticks"]) / Fixed.TICKS_PER_HOUR - 1)
	eq(sim.institute_level, 1, "yukseltme erken bitti")
	_hours(sim, 2)
	eq(sim.institute_level, 2, "yukseltme bitmedi")
	eq(sim.institute_max_budget(), 1200, "yeni tavan")
	stage_done("enstitu")


func _test_queue(db: ContentDb) -> void:
	var sim := _rich(db)
	sim.apply_action({ "type": "found_institute" })
	check(not sim.apply_action({ "type": "queue_research", "node": "yok" }), "tanimsiz dugum kuyruga girdi")
	# On kosulu kuyrukta olmayan dugum siraya alinmaz (karar 2026-12-10).
	check(not sim.apply_action({ "type": "queue_research", "node": "kim_catalyst" }),
		"on kosulu sirada olmayan dugum kuyruga girdi")
	eq(sim.queue_blocker("kim_catalyst"), "prereq", "siraya alma engeli on kosul degil")
	# On kosulu siradaysa alinir; one cekilirse atlanir, puan siradakine gider.
	sim.apply_action({ "type": "queue_research", "node": "kim_electro" })
	check(sim.apply_action({ "type": "queue_research", "node": "kim_catalyst", "index": 0 }),
		"on kosulu sirada olan dugum kuyruga girmedi")
	eq(sim.research_queue, ["kim_catalyst", "kim_electro"], "kuyruk sirasi")
	eq(sim.research_blocker("kim_catalyst"), "prereq", "on kosul engeli")
	_to_hour(sim)
	eq(sim.research_points("kim_catalyst"), 0, "on kosulu eksik dugum puan aldi")
	eq(sim.research_points("kim_electro"), 50, "puan siradakine gitmedi")
	check(sim.apply_action({ "type": "queue_research", "node": "kim_electro", "index": 0 }), "yer degistirilemedi")
	eq(sim.research_queue, ["kim_electro", "kim_catalyst"], "yer degistirme")
	check(sim.apply_action({ "type": "unqueue_research", "node": "kim_catalyst" }), "kuyruktan cikarilamadi")
	eq(sim.research_queue, ["kim_electro"], "cikarma")
	# Laboratuvar isteyen dugum laboratuvarsiz siraya alinmaz; istemeyen, yalniz
	# enstituyle de ayni siraya girer (yer ayrimi yok).
	check(not sim.apply_action({ "type": "queue_research", "node": "kes_spec_water" }),
		"gozlemevsiz dugum kuyruga girdi")
	eq(sim.queue_blocker("kes_spec_water"), "addon", "laboratuvarsiz siraya alma engeli")
	check(sim.apply_action({ "type": "queue_research", "node": "mal_vacweld" }),
		"laboratuvar istemeyen dugum enstituyle siraya girmedi")
	eq(sim.research_queue, ["kim_electro", "mal_vacweld"], "tek sira")
	# Artan puan siradaki dugume gecer.
	var s2 := _rich(db)
	s2.apply_action({ "type": "found_institute" })
	s2.research_progress["mal_simulant"] = 190
	s2.apply_action({ "type": "queue_research", "node": "mal_simulant" })
	s2.apply_action({ "type": "queue_research", "node": "kes_survey" })
	_to_hour(s2)
	eq(s2.research_level("mal_simulant"), 1, "dugum bitmedi")
	eq(s2.research_points("kes_survey"), 40, "artan puan siradakine gecmedi")
	stage_done("kuyruk")


func _test_levels(db: ContentDb) -> void:
	var sim := _rich(db)
	sim.apply_action({ "type": "found_institute" })
	sim.apply_action({ "type": "queue_research", "node": "kim_electro" })
	_hours(sim, 4)
	eq(sim.research_level("kim_electro"), 1, "A seviye 1 bitmedi")
	check(sim.is_queued("kim_electro"), "A dugumu son seviyeden once kuyruktan cikti")
	eq(sim.research_cost("kim_electro"), 400, "ikinci seviye bedeli")
	_hours(sim, 8 + 12)
	eq(sim.research_level("kim_electro"), 3, "A son seviyeye varmadi")
	check(sim.research_done("kim_electro"), "A bitmis sayilmadi")
	check(not sim.apply_action({ "type": "queue_research", "node": "kim_electro" }), "bitmis dugum kuyruga girdi")
	# T her seviyeden sonra kuyruktan cikar ve sonsuzdur.
	sim.apply_action({ "type": "queue_research", "node": "kim_catalyst" })
	_hours(sim, 4)
	eq(sim.research_level("kim_catalyst"), 1, "T seviye 1 bitmedi")
	check(not sim.is_queued("kim_catalyst"), "T seviyeden sonra kuyrukta kaldi")
	check(not sim.research_done("kim_catalyst"), "T bitmis sayildi")
	check(sim.apply_action({ "type": "queue_research", "node": "kim_catalyst" }), "T yeniden kuyruga girmedi")
	stage_done("seviyeler")


func _test_orbit(db: ContentDb) -> void:
	db = no_maint()
	var sim := _rich(db)
	check(not sim.apply_action({ "type": "queue_research", "node": "mal_vacweld" }), "cekirdeksiz siraya alindi")
	eq(sim.research_blocker("mal_vacweld"), "no_lab", "cekirdeksiz engel")
	var core := _place_built(sim, "rd_core")
	check(core != null, "ARGE cekirdegi konamadi")
	if core == null:
		return
	check(sim.has_rd_core(), "kurulu cekirdek sayilmadi")
	check(sim.apply_action({ "type": "queue_research", "node": "mal_vacweld" }), "cekirdekle siraya alinmadi")
	_to_hour(sim)
	eq(sim.research_points("mal_vacweld"), db.science.autonomy_per_hour, "otonomi puani")
	# Bilim payi: gozlemevi yokken herkes laboratuvarda; is cikinca %60'i insaatta.
	var auto := db.science.autonomy_per_hour
	var per := db.science.crew_per_hour
	var bots := sim.robot_count()
	check(bots > 0, "androidi denemek icin robot yok")
	eq(sim.orbit_points(), auto, "ekipsiz laboratuvar")
	sim.crew = 3
	sim.crew_supplied = true
	check(not sim.has_work(), "is yokken is var")
	eq(sim.orbit_points(), auto + 3 * per, "ekip puani")
	eq(int(sim.staff_split()["sci"][1]), 0, "androidsiz robot arastirdi")
	var site := _work_site(sim)
	eq(sim.staff_split()["build"], [1800, bots * 1000], "is varken insaat payi")
	eq(sim.orbit_points(), auto + 1200 * per / 1000, "is varken ekip puani")
	sim._assign_work()
	eq(sim.work_crew, 2, "insaattaki kisi sayisi")
	sim.modules.erase(site)
	# Yer yetmeyince fazlasi bosta kalir ve eksik yer bildirilir.
	sim.crew = 6
	sim.apply_action({ "type": "set_science_share", "value": 1000 })
	eq(int(sim.staff_split()["sci_short"]), 2000, "laboratuvar yetersiz sayisi")
	eq(int(sim.staff_split()["build"][0]), 2000, "sigmayan kisi kayip")
	# Arastirilacak bir sey yoksa bilim payi bosa beklemez.
	var queued: Array = sim.research_queue.duplicate()
	sim.research_queue = []
	eq(int(sim.staff_split()["build"][0]), 6000, "sira bosken ekip laboratuvarda bekledi")
	sim.research_queue = queued
	# Android robotlar: robot da arastirmaci olur; 1. seviyede insanin yarisi.
	sim.crew = 0
	sim.research["rob_android"] = 1
	var seated := mini(bots, 4)
	eq(sim.orbit_points(), auto + seated * per / 2, "android puani")
	sim.research["rob_android"] = 3
	eq(sim.orbit_points(), auto + seated * per, "3. seviye android insan kadar degil")
	sim.research.erase("rob_android")
	eq(sim.orbit_points(), auto, "androidsiz robot arastirdi")
	# Puan surekli birikir: iki saat, bir saatin iki kati.
	_to_hour(sim)
	var node := sim._first_researchable()
	var had := sim.research_points(node)
	sim.run_ticks(2 * Fixed.TICKS_PER_HOUR)
	eq(sim.research_points(node) - had, 2 * sim.research_rate, "puan surekli birikmedi")
	sim.crew = 0
	sim.apply_action({ "type": "set_science_share", "value": 500 })
	# Eklenti: cekirdege bitisikse alanina bonus; uzaksa yok.
	sim.research["kim_electro"] = 1
	check(not sim.apply_action({ "type": "queue_research", "node": "kim_bubble" }), "eklentisiz siraya alindi")
	eq(sim.research_blocker("kim_bubble"), "addon", "eklentisiz engel")
	var lab := _place_built(sim, "lab_process", core)
	check(lab != null, "proses unitesi cekirdege bitisik konamadi")
	check(sim.rd_addon_ready("lab_process"), "bitisik eklenti sayilmadi")
	check(sim.apply_action({ "type": "queue_research", "node": "kim_bubble", "index": 0 }), "eklentiyle siraya alinmadi")
	# Bitisiklik sart degil: basincli govde uzerinden cekirdege ulasan eklenti
	# (basincli) ya da govdeye degen platform eklenti de baglidir.
	var far := _place_away(sim, "lab_materials", core)
	check(far != null, "cekirdekten uzak malzeme lab. konamadi")
	check(sim.rd_addon_ready("lab_materials"), "basincli govdeyle bagli uzak eklenti sayilmadi")
	var obs := _place_away(sim, "observatory", core)
	check(obs != null, "cekirdekten uzak gozlemevi konamadi")
	check(sim.rd_addon_ready("observatory"), "govdeye degen platform eklenti sayilmadi")
	# Cok hucreli (Buyuk) cekirdek: cikis hucresi disindaki hucresine bitisen
	# laboratuvar da baglidir (govde butun hucrelerin komsulariyla gezilir).
	var big := Sim.new(sim.content)
	big._spawn_built("rd_core_2", -1, 0)
	var core2: Sim.StationModule = big.modules[big.modules.size() - 1]
	eq(big.module_cells(core2).size(), 4, "deneme: Buyuk cekirdek dort hucre degil")
	var side := Vector2i(1 << 20, 0)
	for c: Vector2i in big.module_cells(core2):
		for dir in Fixed.DIRS:
			var q := Vector2i(c.x + Fixed.dir_delta_x(dir), c.y + Fixed.dir_delta_y(dir))
			if big.module_at(q.x, q.y) == null and absi(q.x - core2.x) + absi(q.y - core2.y) > 1 \
					and big.neighbors_of(q.x, q.y).size() == 1:
				side = q
	check(side.x != 1 << 20, "deneme: cekirdegin ote hucresine bitisik bos yer yok")
	# Zincir: cekirdegin ote hucresi - yasam birimi - laboratuvar. Laboratuvar
	# cekirdege degmez; govdeye yalniz o hucre uzerinden ulasir.
	var beyond := Vector2i(1 << 20, 0)
	for dir in Fixed.DIRS:
		var q := Vector2i(side.x + Fixed.dir_delta_x(dir), side.y + Fixed.dir_delta_y(dir))
		if big.module_at(q.x, q.y) == null and big.neighbors_of(q.x, q.y).is_empty():
			beyond = q
	check(beyond.x != 1 << 20, "deneme: zincirin ucuna bos yer yok")
	big._spawn_built("habitat", side.x, side.y)
	big._spawn_built("lab_bio", beyond.x, beyond.y)
	var lab2: Sim.StationModule = big.modules[big.modules.size() - 1]
	eq(big.neighbors_of(lab2.x, lab2.y).size(), 1, "deneme: laboratuvar yalniz yasam birimine degmeli")
	check(big._science_linked().has(lab2.id), "Buyuk cekirdegin ote hucresinden uzanan govdedeki laboratuvar bagli sayilmadi")
	check(big.rd_addon_ready("lab_bio"), "Buyuk cekirdegin ote hucresinden uzanan govdedeki eklenti sayilmadi")
	# Cok hucreli platform (Buyuk gozlemevi): govdeye cikis hucresi DISINDAKI
	# hucresiyle degiyorsa da baglidir.
	var wide := Sim.new(sim.content)
	wide._spawn_built("rd_core", -1, 0)
	wide._spawn_built("truss", 1, 0)
	wide._spawn_built("observatory_2", 2, 0)
	var obs2: Sim.StationModule = wide.modules[wide.modules.size() - 1]
	check(wide.module_cells(obs2).has(Vector2i(2, -1)) and wide.module_at(1, -1) == null,
		"deneme: Buyuk gozlemevi beklenen hucrelerde degil")
	check(not wide._science_linked().has(obs2.id), "deneme: govdeye degmeyen gozlemevi bagli sayildi")
	wide._spawn_built("habitat", 1, -1)
	for nid in wide.neighbors_of(obs2.x, obs2.y):
		check(not wide.content.get_module(wide.get_module(nid).def_id).pressurized,
			"deneme: gozlemevinin cikis hucresi govdeye degiyor")
	check(wide._science_linked().has(obs2.id), "ote hucresiyle govdeye degen Buyuk gozlemevi bagli sayilmadi")
	# Basincsiz bilim modulu yalniz basincli govdeye bitisik konur.
	var lone := Vector2i(999, 999)
	for c in sim._frontier():
		var hull := false
		for nid in sim.neighbors_of(c.x, c.y):
			if sim.content.get_module(sim.get_module(nid).def_id).pressurized:
				hull = true
		if not hull and not sim.linked_neighbors(c.x, c.y, "lab_power").is_empty() \
				and sim.zone_owner_at(c.x, c.y) == 0 and sim.foot_owner_at(c.x, c.y) == 0:
			lone = c
			break
	check(lone != Vector2i(999, 999), "basincsiz komsulu hucre bulunamadi")
	eq(sim.place_error(lone.x, lone.y, "lab_power"), Sim.PlaceError.SCIENCE_DETACHED,
		"govdeye degmeyen platform bilim modulu konabildi")
	check(sim.rd_bonus_fields().has("kim"), "kimya bonusu yok")
	eq(sim.research_blocker("kim_bubble"), "", "eklentili dugum hala engelli")
	_to_hour(sim)
	eq(sim.research_points("kim_bubble"), db.science.autonomy_per_hour * (1000 + db.science.addon_bonus) / 1000,
		"eklenti bonusu")
	# Kapali cekirdek puan vermez.
	core.enabled = false
	check(not sim.has_rd_core(), "kapali cekirdek calisiyor")
	stage_done("yorunge")


## Tek havuz (docs/05 "Tek bilim"): enstitunun ve cekirdegin puani ayni dugume
## gider; laboratuvar isteyen dugum laboratuvarini bekler; bagli laboratuvar
## kendi alaninda butun puani hizlandirir; dugum tek bedelle biter.
func _test_pool(db: ContentDb) -> void:
	db = no_maint()
	var sim := _rich(db)
	sim.apply_action({ "type": "found_institute" })
	sim.research["mal_simulant"] = 1
	var inst := sim.institute_budget / db.science.credits_per_point
	var auto := db.science.autonomy_per_hour
	# Laboratuvar isteyen dugume enstitu de cekirdek de tek basina yetmez.
	eq(sim.research_blocker("mal_composite"), "addon", "laboratuvarsiz dugum engellenmedi")
	check(not sim.apply_action({ "type": "queue_research", "node": "mal_composite" }), "laboratuvarsiz siraya alindi")
	var core := _place_built(sim, "rd_core")
	eq(sim.research_blocker("mal_composite"), "addon", "cekirdek laboratuvarin yerini tuttu")
	# Laboratuvar istemeyen dugum: iki kaynagin toplami.
	check(sim.apply_action({ "type": "queue_research", "node": "mal_vacweld" }), "dugum siraya alinmadi")
	_to_hour(sim)
	eq(sim.research_rate, inst + auto, "enstitu ve cekirdek puani toplanmadi")
	eq(sim.research_points("mal_vacweld"), inst + auto, "toplam puan dugume gitmedi")
	# Butce sifir: yalniz cekirdek calisir.
	sim.apply_action({ "type": "institute_budget", "budget": 0 })
	var had := sim.research_points("mal_vacweld")
	_to_hour(sim)
	eq(sim.research_points("mal_vacweld") - had, auto, "butcesiz enstitu puan verdi")
	sim.apply_action({ "type": "institute_budget", "budget": sim.institute_max_budget() })
	# Bagli laboratuvar: dugum acilir, bonus toplam puana uygulanir.
	_place_built(sim, "lab_materials", core)
	eq(sim.research_blocker("mal_composite"), "", "laboratuvarli dugum hala engelli")
	check(sim.apply_action({ "type": "queue_research", "node": "mal_composite", "index": 0 }), "laboratuvarla siraya alinmadi")
	eq(sim.research_queue, ["mal_composite", "mal_vacweld"], "sira")
	eq(sim.research_cost("mal_composite"), 600, "dugum tek bedel degil")
	_to_hour(sim)
	var boosted := (inst + auto) * (1000 + db.science.addon_bonus) / 1000
	eq(sim.research_rate, boosted, "laboratuvar bonusu toplam puana uygulanmadi")
	_hours(sim, 600 / boosted + 1)
	eq(sim.research_level("mal_composite"), 1, "dugum tek bedelle bitmedi")
	check(not sim.is_queued("mal_composite"), "biten dugum sirada kaldi")
	check(sim.module_unlocked("composite_shop") or not sim.has_built_anywhere("refinery"),
		"arastirma atolyeyi acmadi")
	# Eski kayit: yer basina iki sira tek siraya eklenir, asama sayaci okunmaz.
	var data: Dictionary = JSON.parse_string(JSON.stringify(sim.to_dict()))
	data["research_queue"] = { "D": ["kim_electro"], "Y": ["mal_vacweld", "kim_electro", "yok"] }
	data["research_stage"] = { "mal_cpv": 1 }
	data["research_rate"] = { "D": 50, "Y": 15 }
	var old := Sim.from_dict(db, data)
	check(old != null, "eski bilim kaydi yuklenemedi")
	if old != null:
		eq(old.research_queue, ["kim_electro", "mal_vacweld"], "eski iki sira birlesmedi")
		eq(old.research_rate, 65, "eski hizlar toplanmadi")
		eq(old.research_level("mal_composite"), 1, "eski kayitta arastirma kayboldu")
	stage_done("tek_havuz")


func _test_effects(db: ContentDb) -> void:
	var sim := _rich(db)
	eq(sim.effect_pm("solar", "*"), 1000, "arastirmasiz gunes carpani")
	eq(sim.energy_pm("electrolyzer"), 1000, "arastirmasiz enerji carpani")
	sim.research["kim_electro"] = 2
	sim.research["kim_bubble"] = 1
	sim.research["enj_bus"] = 1
	sim.research["enj_pv"] = 2
	sim.research["enj_battery"] = 1
	sim.research["mal_exposure"] = 1
	sim.research["yas_eclss"] = 2
	sim.research["itk_engine"] = 1
	sim.research["rob_dexterity"] = 1
	sim.research["kes_survey"] = 2
	sim._effects_valid = false
	eq(sim.energy_pm("electrolyzer"), 1000 - 100 - 150 - 50, "elektroliz enerjisi")
	eq(sim.energy_pm("refinery"), 950, "genel enerji indirimi")
	eq(sim.effect_pm("solar", "*"), 1080, "gunes carpani")
	eq(sim.maint_of("solar"), db.get_module("solar").maint_work * 900 / db.get_module("solar").maint_interval, "bakim yuku")
	eq(sim.effect("robot_rate", "*"), 2, "robot hizi")
	sim.asteroids_found = true    # arama test_nea'nin konusu
	eq(sim.visible_targets().size(), db.nea.count + 2, "kesif adaylari gostermedi")
	var bat_before := 0
	var plain := _rich(db)
	plain.step()
	bat_before = plain.battery_capacity
	sim.step()
	eq(sim.battery_capacity, bat_before * 1100 / 1000, "batarya kapasitesi")
	var sd := db.get_ship("tanker")
	var sh := Sim.Ship.new()
	sh.def_id = "tanker"
	eq(sim.ship_fuel_for(sh, 5000), Fixed.div_ceil(sd.fuel_for(5000) * 950, 1000), "motor verimi")
	# Sinifa ozel etki yalnizca o sinifta.
	sim.research["kes_volatiles"] = 1
	sim._effects_valid = false
	eq(sim.effect("refine_water", "refinery", "C"), 100, "C sinifi etkisi")
	eq(sim.effect("refine_water", "refinery", ""), 0, "sinif etkisi Safak'a da gecti")
	stage_done("etkiler")


func _test_locks(db: ContentDb) -> void:
	var sim := _rich(db)
	sim.ever_built["refinery"] = true
	check(not sim.module_unlocked("methane_plant"), "arastirmasiz metan unitesi acik")
	check(not sim.unlock_near("methane_plant"), "on kosulu eksik arastirma yakin sayildi")
	sim.research["mal_simulant"] = 1
	check(sim.unlock_near("methane_plant"), "arastirilabilir kilit yakin sayilmadi")
	sim.research["itk_methane"] = 1
	check(sim.module_unlocked("methane_plant"), "arastirma metan unitesini acmadi")
	eq(db.get_module("methane_plant").process.outputs.keys(), ["propellant"], "metan unitesi ortak yakit yapmiyor")
	stage_done("kilitler")


func _test_ship(db: ContentDb) -> Sim:
	var sim := _fly(db)
	var sh: Sim.Ship = sim.ships[0]
	var t: ContentDb.NeaTarget = sim.visible_targets()[0]
	_test_anomaly(db, sim, sh, t)
	return sim


## Arastirma gemisini kurar ve ilk adaya hizli yollar; hedefte bekler.
func _fly(db: ContentDb) -> Sim:
	var sim := _rich(db)
	sim.apply_action({ "type": "buy_license", "license": "shipbuilding" })
	sim.apply_action({ "type": "place", "x": 1, "y": 0, "module": "truss" })
	sim.apply_action({ "type": "place", "x": 2, "y": 0, "module": "slipway" })
	sim.apply_action({ "type": "commit" })
	build_now(sim, sim.module_at(1, 0))
	var slip := sim.module_at(2, 0)
	build_now(sim, slip)
	check(sim.apply_action({ "type": "build_ship", "at": 0, "slipway": slip.id, "ship": "research_ship",
		"variant": "mk1" }), "arastirma gemisi baslatilamadi")
	var sh: Sim.Ship = sim.ships[0]
	eq(sim.ship_def(sh).instruments, ["lander", "science_deck"], "aletler")
	# Fatura Bilim Guvertesi'nin bedelini de sayar; bir elektronik eksikse
	# gemi baslamaz ve siparis eksigi gosterir.
	var full := sim.ship_def(sh).cost
	eq(sim.pending_bill(), full, "kizak faturasi gemi bedeli degil")
	gte(int(full["elec"]), int(db.get_ship_part("science_deck").cost["elec"]), "guverte bedeli faturada yok")
	for rid in ["struct", "mech", "elec"]:
		sim.store[rid] = int(full.get(rid, 0))
	sim.store["elec"] = int(full["elec"]) - 1
	sim.step()
	eq(sh.state, Sim.ShipState.AWAITING, "bedel eksikken insaat basladi")
	eq(int(sim.shortfall().get("elec", 0)), 1, "eksik bedeli gostermiyor")
	# Eldeki taslar beklerken kizaga tasinir (depoda yer acilir).
	eq(int(sh.staged.get("elec", 0)), int(full["elec"]) - 1, "taslar kizaga tasinmadi")
	for rid in ["struct", "mech", "elec"]:
		sim.store[rid] = sim.capacity_of(rid)
	var elec := sim.amount_of("elec")
	sim.step()
	sim.step()
	eq(sh.state, Sim.ShipState.BUILDING, "insaat baslamadi")
	eq(elec - sim.amount_of("elec"), 1, "bedelin kalani odenmedi")
	check(sh.staged.is_empty(), "baslayan gemide kizak bos degil")
	sh.progress = sim.ship_def(sh).build_work
	sim.step()
	eq(sh.state, Sim.ShipState.READY, "gemi bitmedi")
	sim.asteroids_found = true
	var t: ContentDb.NeaTarget = sim.visible_targets()[0]
	check(not sim.apply_action({ "type": "launch", "ship": sh.id, "target": "nea7" }), "gorunmeyen adaya gidildi")
	check(sim.apply_action({ "type": "launch", "ship": sh.id, "target": t.id, "fast": true }), "gemi yollanamadi")
	sh.fuel = db.get_ship("research_ship").fuel_capacity
	_run_until(sim, func() -> bool: return sh.state == Sim.ShipState.TRANSIT)
	eq(sh.state, Sim.ShipState.TRANSIT, "gemi kalkmadi")
	_run_until(sim, func() -> bool: return sh.state != Sim.ShipState.TRANSIT)
	eq(sh.at, -1, "gemi hedefte degil")
	eq(sh.state, Sim.ShipState.WAITING, "gemi hedefte beklemiyor")
	eq(sim.research_ships().size(), 1, "hedefteki gemi sayilmadi")
	return sim


func _test_anomaly(db: ContentDb, sim: Sim, sh: Sim.Ship, t: ContentDb.NeaTarget) -> void:
	var an := db.anomaly_at(t.id)
	check(an != null and an.instrument == "science_deck", "ilk adayda Bilim Guvertesi anomalisi yok")
	if an == null:
		return
	eq(sim.research_blocker("kes_volatiles"), "anomaly", "anomalisiz dugum engellenmedi")
	check(not sim.apply_action({ "type": "queue_research", "node": "yok" }), "tanimsiz dugum")
	# Yanlis alet: ilerleme yok (anomali gecici olarak gemide olmayan bir alet ister).
	an.instrument = "robotic_arm"
	_to_hour(sim)
	eq(sim.anomaly_hours(an.id), 0, "aleti olmayan gemi anomaliyi ilerletti")
	an.instrument = "science_deck"
	_to_hour(sim)
	eq(sim.anomaly_hours(an.id), 1, "anomali saatte bir ilerlemedi")
	_hours(sim, an.hours - 1)
	check(sim.anomaly_solved(an.id), "anomali cozulmedi")
	eq(sim.anomaly_hours(an.id), 0, "cozulen anomalinin ilerlemesi kaldi")
	# Anomali cozuldu ama dugum yorungede Spektroskopi I'i de ister.
	eq(sim.research_blocker("kes_volatiles"), "prereq", "spektroskopisiz dugum acildi")
	sim.research["kes_spec_water"] = 1
	eq(sim.research_blocker("kes_volatiles"), "no_lab", "anomali kilidi acilmadi")
	check(sim.ship_anomaly(sh) == null, "cozulmus anomali hala cozuluyor")
	# Anomali agactaki dugumu acar: laboratuvar istemedigi icin enstituyle arastirilir.
	sim.apply_action({ "type": "found_institute" })
	sim.apply_action({ "type": "queue_research", "node": "kes_volatiles" })
	_hours(sim, 600 / 50)
	eq(sim.research_level("kes_volatiles"), 1, "anomaliyle acilan dugum arastirilamadi")
	stage_done("anomali")


## Geri cagirma, yolda donus, acil yakit, "hemen kalk" (hedefte bekleyen gemiyle).
func _test_recall(db: ContentDb, sim: Sim, sh: Sim.Ship, t: ContentDb.NeaTarget) -> void:
	# Anomali cozuldu: gemi cagrilmadan donuse gecer, donus penceresinde kalkar,
	# Safak'a varinca bos kalir.
	var an := db.anomaly_at(t.id)
	sim.anomalies_solved[an.id] = true
	_run_until(sim, func() -> bool: return sh.recall)
	check(sh.recall, "isi biten gemi kendiliginden donuse gecmedi")
	check(not sim.apply_action({ "type": "recall_ship", "ship": sh.id }), "ikinci geri cagirma")
	_run_until(sim, func() -> bool: return sh.at == 0 and sh.state != Sim.ShipState.TRANSIT)
	eq(sh.at, 0, "gemi donmedi")
	eq(sh.target, "", "donen geminin hedefi kalkmadi")
	_run_until(sim, func() -> bool: return sh.state == Sim.ShipState.WAITING)
	check(sh.fuel > 0, "donen gemi yakit almadi")
	eq(sh.berth, 0, "isi biten arastirma gemisi limani tutuyor")
	# Asagidaki sinamalar gemiyi hedefte tutar: anomali cozulmemis, aleti gemide yok.
	sim.anomalies_solved.erase(an.id)
	an.instrument = "robotic_arm"
	check(sim.apply_action({ "type": "launch", "ship": sh.id, "target": t.id }), "donen gemi yeniden yollanamadi")
	# Yolda geri cagirma (hizlanmanin ilk yarisinda): gemi durur, geri gelir.
	# Donus gecen surenin 3 kati; kullanilmayan sefer yakiti depoya doner.
	sh.fuel = db.get_ship("research_ship").fuel_capacity
	_run_until(sim, func() -> bool: return sh.state == Sim.ShipState.TRANSIT)
	for _i in 30:
		sim.step()
	var span := sh.arrive_tick - sh.depart_tick
	var gone := sim.tick - sh.depart_tick
	var burn := span * Sim.BURN_PERMILLE / 1000
	check(gone * 2 <= burn, "test: gemi hizlanmanin yarisini gecti")
	var leg := sh.leg_fuel
	check(leg > 0, "sefer yakiti kaydedilmedi")
	var fuel_before := sh.fuel
	check(sim.apply_action({ "type": "recall_ship", "ship": sh.id }), "yoldaki gemi geri cagrilamadi")
	eq(sh.at, 0, "yoldaki gemi Safak'a donmedi")
	eq(sh.arrive_tick, sim.tick + 3 * gone, "donus gecen surenin 3 kati degil")
	eq(sh.arrive_tick - sh.depart_tick, span * 3, "hat orani korunmadi")
	eq(sh.fuel - fuel_before, leg - 2 * leg * gone / burn, "artan sefer yakiti donmedi")
	eq(sh.turn_tick, sim.tick, "donus ani kaydedilmedi")
	_run_until(sim, func() -> bool: return sh.state != Sim.ShipState.TRANSIT)
	eq(sh.at, 0, "geri donen gemi Safak'a varmadi")
	eq(sh.target, "", "geri donen geminin hedefi kalmadi")
	check(not sh.recall, "geri donen gemide cagri bayragi kaldi")
	# Hizlanmanin yarisini gecen gemi geri cagrilamaz.
	check(sim.apply_action({ "type": "launch", "ship": sh.id, "target": t.id }), "gemi yine yollanamadi")
	sh.fuel = db.get_ship("research_ship").fuel_capacity
	_run_until(sim, func() -> bool: return sh.state == Sim.ShipState.TRANSIT)
	_run_until(sim, func() -> bool:
		return (sim.tick - sh.depart_tick) * 2 > (sh.arrive_tick - sh.depart_tick) * Sim.BURN_PERMILLE / 1000)
	check(not sim.can_turn_back(sh), "hizlanmanin yarisini gecen gemi donebilir gorunuyor")
	check(not sim.apply_action({ "type": "recall_ship", "ship": sh.id }), "hizlanmanin yarisini gecen gemi geri cagrildi")
	check(not sh.recall and sh.at < 0, "reddedilen cagri gemiyi degistirdi")
	# Acil yakit: hedefte yakitsiz kalan gemiye, oraya, tek seferde.
	_run_until(sim, func() -> bool: return sh.state != Sim.ShipState.TRANSIT)
	check(sim.apply_action({ "type": "recall_ship", "ship": sh.id }), "hedefteki gemi geri cagrilamadi")
	sh.fuel = 0
	check(not sim.can_order_ship_fuel(sh), "takilmamis gemiye yakit dugmesi")
	_run_until(sim, func() -> bool: return sh.stall == Sim.ShipStall.NO_FUEL)
	check(sim.can_order_ship_fuel(sh), "yakitsiz gemiye yakit ismarlanamiyor")
	var amount := sim.ship_fuel_order_amount(sh)
	var green_need := sim.ship_fuel_for(sh, t.dv_min + t.dv_span * t.green_half() * 2 / t.period)
	check(amount >= green_need, "ismarlanan yakit donuse yetmiyor: %d < %d" % [amount, green_need])
	var cost := sim.ship_fuel_order_cost(sh)
	check(cost > sim.order_cost("earth", { "propellant": amount }), "uzaga yakit Safak fiyatinda")
	var ticks := sim.ship_fuel_order_ticks(sh)
	var tt := db.scenario.earth_transit_ticks
	check(ticks >= tt * 5 and ticks <= tt * 10, "acil yakit suresi 5-10 kat degil: %d" % ticks)
	sim.credits = cost + 1000000
	var before := sim.credits
	check(sim.apply_action({ "type": "order_ship_fuel", "ship": sh.id }), "yakit ismarlanamadi")
	eq(before - sim.credits, cost, "yakit bedeli dusulmedi")
	check(not sim.apply_action({ "type": "order_ship_fuel", "ship": sh.id }), "ikinci yakit siparisi")
	eq(sh.fuel_order_tick - sim.tick, ticks, "yakit teslim zamani yanlis")
	var due := sh.fuel_order_tick
	_run_until(sim, func() -> bool: return sim.tick >= due + 1)
	eq(sh.fuel_order, 0, "yakit teslim edilmedi")
	check(sh.fuel > 0 or sh.state == Sim.ShipState.TRANSIT, "gemi yakiti almadi")
	_run_until(sim, func() -> bool: return sh.at == 0 and sh.state != Sim.ShipState.TRANSIT)
	eq(sh.at, 0, "acil yakitla gemi donmedi")
	# "Hemen kalk" ile bekleyen gemi hizli rotayi ister: acil yakit ona yetmeli,
	# gelince gemi kalkmali.
	check(sim.apply_action({ "type": "launch", "ship": sh.id, "target": t.id }), "gemi ucuncu kez yollanamadi")
	sh.fuel = db.get_ship("research_ship").fuel_capacity
	_run_until(sim, func() -> bool: return sh.state == Sim.ShipState.WAITING and sh.at < 0)
	check(sim.apply_action({ "type": "recall_ship", "ship": sh.id }), "hizli donus icin geri cagrilamadi")
	check(sim.apply_action({ "type": "hurry", "ship": sh.id }), "hemen kalk verilemedi")
	# Yarisindan az yakit: takilir, acil yakit dugmesi cikar.
	sh.fuel = sim.ship_leg_fuel(sh, true) * 4 / 10
	sim.step()
	eq(sh.stall, Sim.ShipStall.NO_FUEL, "yakiti yarisindan az gemi takilmadi")
	check(sim.can_order_ship_fuel(sh), "hemen kalkta yakit dugmesi yok")
	check(sh.fuel + sim.ship_fuel_order_amount(sh) >= sim.ship_leg_fuel(sh, true),
		"hemen kalk icin ismarlanan yakit hizli rotaya yetmiyor")
	sim.credits = sim.ship_fuel_order_cost(sh) + 1000000
	check(sim.apply_action({ "type": "order_ship_fuel", "ship": sh.id }), "hizli icin yakit ismarlanamadi")
	var due2 := sh.fuel_order_tick
	_run_until(sim, func() -> bool: return sim.tick > due2 + 1)
	eq(sh.state, Sim.ShipState.TRANSIT, "yakiti gelen gemi kalkmadi")
	# Biraz eksik yakit: beklemez, eldekiyle daha yavas gider.
	_run_until(sim, func() -> bool: return sh.state != Sim.ShipState.TRANSIT)
	check(sim.apply_action({ "type": "launch", "ship": sh.id, "target": t.id }), "gemi dorduncu kez yollanamadi")
	sh.fuel = db.get_ship("research_ship").fuel_capacity
	_run_until(sim, func() -> bool: return sh.state == Sim.ShipState.WAITING and sh.at < 0)
	check(sim.apply_action({ "type": "recall_ship", "ship": sh.id }), "yavas donus icin geri cagrilamadi")
	check(sim.apply_action({ "type": "hurry", "ship": sh.id }), "yavas donus icin hemen kalk verilemedi")
	var fast_need := sim.ship_leg_fuel(sh, true)
	sh.fuel = fast_need * 7 / 10
	var trip_full := t.transit_fast()
	sim.step()
	eq(sh.state, Sim.ShipState.TRANSIT, "biraz eksik yakitli gemi kalkmadi")
	eq(sh.fuel, 0, "eksik yakitli gemi tum yakitini kullanmadi")
	check(sh.arrive_tick - sh.depart_tick > trip_full, "eksik yakitla yolculuk uzamadi")
	an.instrument = "science_deck"
	sim.anomalies_solved[an.id] = true
	stage_done("donus")


func _test_save(db: ContentDb, sim: Sim) -> void:
	sim.apply_action({ "type": "queue_research", "node": "kim_electro" })
	_hours(sim, 2)
	var data: Variant = JSON.parse_string(JSON.stringify(sim.to_dict()))
	var loaded := Sim.from_dict(db, data)
	check(loaded != null, "kayit yuklenemedi")
	if loaded == null:
		return
	eq(loaded.fingerprint(), sim.fingerprint(), "yuklenen bilim durumu farkli")
	eq(loaded.research_level("kes_volatiles"), 1, "arastirma kayittan donmedi")
	check(loaded.anomaly_solved("an_water"), "anomali kayittan donmedi")
	eq(loaded.ship_variant(loaded.ships[0]), sim.ship_variant(sim.ships[0]), "surum kayittan donmedi")
	for _i in 300:
		sim.step()
		loaded.step()
	eq(loaded.fingerprint(), sim.fingerprint(), "yuklenen dunya 300 tick sonra ayristi")
	stage_done("kayit")


## Suren bir insaat (is var).
func _work_site(sim: Sim) -> Sim.StationModule:
	var m := Sim.StationModule.new()
	m.def_id = "truss"
	m.state = Sim.ModuleState.BUILDING
	sim.modules.append(m)
	return m
