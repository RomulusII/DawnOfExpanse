extends TestCase
## Oyun kaydi (meta/save_game.gd, Sim.to_dict / from_dict).
##
## Dort sart:
## (1) KAPSAM: Sim'in her durum degiskeni kayda girer. Yeni bir alan eklenip
##     kayda eklenmezse yuklenen oyun sessizce baska yola sapar; bu asama onu
##     derleme gibi yakalar.
## (2) GIDIS-DONUS: kayit JSON'a yazilip okunduktan sonra ayni parmak izini
##     verir ve ayni yolda ilerler.
## (3) CAPRAZ: eylem listesini tick 0'dan kosturmak kayittaki durumu uretir.
##     Skor eylem listesinden dogrulanir, oyun durumdan yuklenir; ikisi
##     ayrisirsa ya determinizm ya kayit bozuktur.
## (4) DOSYA ve ICERIK: guvenli yazma uzerine yazar; baska icerikle yuklenen
##     kayit dogrulanamaz diye isaretlenir; bilinmeyen modul reddedilir.

const TEST_PATH := "user://test_saves/deneme.json"


func expected_stages() -> Array[String]:
	return ["kapsam", "gidis_donus", "capraz", "dosya", "icerik"]


func run() -> void:
	var db := ContentLoader.new().load_all()
	_test_coverage(db)
	var played := _play(db, 150)
	_test_round_trip(db, played)
	_test_cross_check(db, played)
	_test_file(db, played)
	_test_content_change(db, played)


## Ana dongudeki gibi oynar: eylem, kaydedildigi tick'te ve o tick'in
## step()'inden once uygulanir; her basarili eylem yeni replay'e yazilir.
func _play(db: ContentDb, ticks: int) -> Array:
	var sim := Sim.new(db)
	var rep := Replay.new()
	rep.scenario_id = db.scenario.id
	rep.seed_value = db.scenario.seed_value
	rep.content_hash = "test"
	var src := SliceSolution.build()
	var idx := 0
	while sim.tick < ticks:
		while idx < src.actions.size() and int(src.actions[idx]["tick"]) <= sim.tick:
			if sim.apply_action(src.actions[idx]["action"]):
				rep.record(sim.tick, src.actions[idx]["action"])
			idx += 1
		sim.step()
	# Kayit aninda (step'ten once) verilmis bir eylem de olsun: kaydin son
	# tick'indeki eylemlerin kaybolmadigini capraz asama boyle dogrular.
	var extra := _any_attach(sim)
	if sim.apply_action(extra):
		rep.record(sim.tick, extra)
	return [sim, rep]


func _any_attach(sim: Sim) -> Dictionary:
	for m in sim.modules:
		for dir in sim.free_ports(m.id):
			if sim.can_attach(m.id, dir, "truss"):
				return { "type": "attach", "parent": m.id, "dir": dir, "module": "truss" }
	return {}


func _test_coverage(db: ContentDb) -> void:
	var sim := Sim.new(db)
	var state := sim.to_dict()
	# Ozellik listesi bos donerse asama hicbir sey denetlemeden gecer.
	gte(_script_vars(sim).size(), 25, "Sim degiskenleri okunamadi")    # A1: zafer sayaclari kalkti (30 -> 28)
	gte(_script_vars(sim.modules[0]).size(), 12, "StationModule degiskenleri okunamadi")
	for name in _script_vars(sim):
		if name == "content" or name == "_world" or name.begins_with("_effects") or name.begins_with("_kinds") or name == "maint_load" \
				or name.begins_with("_line") or name == "_touched" or name == "_left_hash" or name.begins_with("_scan") or name == "_owned" \
				or name.begins_with("_base"):
			continue    # icerik, alt istasyonun dunyasi, bilim etkisi, arama onbellegi ve yerden turetilen us tipi kayda girmez; cizelge "line" adiyla girer
		check(state.has(name), "Sim.%s kayda (to_dict) girmiyor" % name)

	# Ic siniflar: bir modul ve bir siparis kayitta temsil edilmeli.
	sim.apply_action({ "type": "order", "supplier": db.supplier_order[0], "items": { "water": 1 } })
	var with_order := sim.to_dict()
	check(not with_order["orders"].is_empty(), "kapsam denemesi icin siparis verilemedi")
	if not with_order["orders"].is_empty():
		for name in _script_vars(sim.orders[0]):
			check(with_order["orders"][0].has(name), "Order.%s kayda girmiyor" % name)
	for name in _script_vars(sim.modules[0]):
		check(state["modules"][0].has(name), "StationModule.%s kayda girmiyor" % name)
	# Gemi (docs/10): kizakta bir gemi kayitta temsil edilmeli.
	var sh := Sim.Ship.new()
	sh.def_id = db.ship_order[0]
	sim.ships.append(sh)
	var with_ship := sim.to_dict()
	for name in _script_vars(sh):
		if name == "def" or name == "def_design":
			continue    # tasarimdan turetilen onbellek
		check(with_ship["ships"][0].has(name), "Ship.%s kayda girmiyor" % name)
	stage_done("kapsam")


func _script_vars(obj: Object) -> Array[String]:
	var out: Array[String] = []
	for p in obj.get_property_list():
		if int(p["usage"]) & PROPERTY_USAGE_SCRIPT_VARIABLE:
			out.append(String(p["name"]))
	return out


func _test_round_trip(db: ContentDb, played: Array) -> void:
	var sim: Sim = played[0]
	var data := _through_json(SaveGame.capture(sim, played[1]))
	var loaded := SaveGame.restore(db, "test", data)
	eq(loaded.error, "", "kayit yuklenemedi")
	if loaded.sim == null:
		return
	eq(loaded.sim.fingerprint(), sim.fingerprint(), "yuklenen durum kaydedilenden farkli")
	eq(loaded.replay.actions.size(), played[1].actions.size(), "eylem listesi eksik yuklendi")
	check(not loaded.content_changed, "ayni icerik degismis sayildi")

	# Yuklenen kosu asliyla ayni yolda ilerlemeli; kopya ile asil ayri nesneler.
	var original := sim.clone()
	for _i in 120:
		original.step()
		loaded.sim.step()
	eq(loaded.sim.fingerprint(), original.fingerprint(), "yuklenen kosu 120 tick sonra ayristi")
	stage_done("gidis_donus")


func _test_cross_check(db: ContentDb, played: Array) -> void:
	var data := _through_json(SaveGame.capture(played[0], played[1]))
	var rerun := SaveGame.replay_to_save_point(db, data)
	var restored := Sim.from_dict(db, data["state"])
	eq(rerun.tick, restored.tick, "eylem listesi farkli tick'te bitti")
	eq(rerun.fingerprint(), restored.fingerprint(),
		"eylem listesi kayittaki durumu uretmiyor (skor dogrulamasi ile yukleme ayristi)")
	stage_done("capraz")


func _test_file(db: ContentDb, played: Array) -> void:
	var first := SaveGame.capture(Sim.new(db), Replay.new())
	eq(SaveGame.write(TEST_PATH, first), "", "ilk yazma basarisiz")
	# Ikinci yazma ayni dosyanin ustune gecmeli (guvenli yazma eskiyi siler).
	var second := SaveGame.capture(played[0], played[1])
	eq(SaveGame.write(TEST_PATH, second), "", "uzerine yazma basarisiz")
	check(not FileAccess.file_exists(TEST_PATH + ".tmp"), "gecici dosya geride kaldi")
	var back := SaveGame.read(TEST_PATH)
	eq(int(back.get("tick", -1)), played[0].tick, "okunan kayit son yazilan degil")
	var loaded := SaveGame.restore(db, "test", back)
	eq(loaded.error, "", "dosyadan yukleme basarisiz")
	if loaded.sim != null:
		eq(loaded.sim.fingerprint(), played[0].fingerprint(), "dosyadan yuklenen durum farkli")

	# Bozuk dosya: cokmeden reddedilmeli.
	var f := FileAccess.open(TEST_PATH, FileAccess.WRITE)
	f.store_string("{ yarim")
	f.close()
	check(SaveGame.read(TEST_PATH).is_empty(), "bozuk dosya gecerli okundu")
	check(SaveGame.restore(db, "test", {}).error != "", "bos kayit hatasiz yuklendi")

	DirAccess.remove_absolute(TEST_PATH)
	DirAccess.remove_absolute(TEST_PATH.get_base_dir())
	stage_done("dosya")


func _test_content_change(db: ContentDb, played: Array) -> void:
	var data := _through_json(SaveGame.capture(played[0], played[1]))
	var loaded := SaveGame.restore(db, "baska-icerik", data)
	eq(loaded.error, "", "icerik degisince kayit yuklenemedi")
	check(loaded.content_changed, "icerik degisikligi fark edilmedi")
	if loaded.replay != null:
		check(not loaded.replay.verifiable, "baska icerikle yuklenen kosu dogrulanabilir sayildi")

	var broken := _through_json(data)
	broken["state"]["modules"][0]["def_id"] = "yok_boyle_modul"
	check(SaveGame.restore(db, "test", broken).error != "", "bilinmeyen modullu kayit yuklendi")

	var other := _through_json(data)
	other["state"]["version"] = Sim.STATE_VERSION + 1
	check(SaveGame.restore(db, "test", other).error != "", "farkli surumlu durum yuklendi")
	stage_done("icerik")


## Diske yazilip okunmus gibi: sayilar JSON'dan ondalikli doner.
func _through_json(d: Dictionary) -> Dictionary:
	return JSON.parse_string(JSON.stringify(d))
