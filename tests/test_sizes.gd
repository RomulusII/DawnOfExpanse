extends TestCase
## Boy basamaklari (docs/15): Buyuk/Dev/Devasa surumler tabandan turetilir
## (kapasite x10, bedel ve bakim x7 her basamakta), kendi bilim dugumuyle acilir
## (bir alt basamagin kurulmus olmasi aranmaz; tabaninin kilitleri gecerlidir),
## n x n alan kaplar, tabaninin bilim etkilerini alir ve kurulunca ayni ailenin
## kucuklerini sokebilir.


func expected_stages() -> Array[String]:
	return ["turetme", "kilit", "yerlesim", "kapasite", "etki", "sokum", "kayit", "alan", "cok_hucre"]


func run() -> void:
	var db := ContentLoader.new().load_all()
	_test_derive(db)
	_test_unlock(db)
	_test_place()
	_test_capacity()
	_test_effects(db)
	_test_replace()
	_test_save()
	_test_staging()
	_test_multicell()


func _test_derive(db: ContentDb) -> void:
	var w := db.get_module("warehouse")
	var sizes := [0, 1, 2, 3, 5]
	for k in [2, 3, 4]:
		var v := db.get_module("warehouse_%d" % k)
		check(v != null, "warehouse_%d yok" % k)
		if v == null:
			continue
		var f := int(pow(10, k - 1))
		var c := int(pow(7, k - 1))
		eq(v.tier, k, "basamak")
		eq(v.size_base, "warehouse", "taban")
		eq(v.footprint, sizes[k], "alan")
		eq(int(v.storage["struct"]), int(w.storage["struct"]) * f, "kapasite x10^%d" % (k - 1))
		eq(int(v.cost["struct"]), int(w.cost["struct"]) * c, "bedel x7^%d" % (k - 1))
		eq(v.maint_work, w.maint_work * c, "bakim x7^%d" % (k - 1))
		eq(v.requires_anywhere, "", "bir alt basamak sart kosuluyor")
		check(v.requires_research != "" and db.get_science(v.requires_research) != null, "bilim dugumu")
	eq(db.get_module("warehouse_2").display_name, "Büyük Yük Ambarı", "ad")
	eq(db.get_module("warehouse_4").display_name, "Devasa Yük Ambarı", "ad")
	# Gunes paneli iki basamak (ucuncusu Dyson surusu olacak), uretici uc, depo dort.
	check(db.get_module("solar_2") != null and db.get_module("solar_3") == null, "gunes 2 basamak")
	check(db.get_module("electrolyzer_3") != null and db.get_module("electrolyzer_4") == null, "uretici 3 basamak")
	check(db.get_module("tank_cryo_4") != null, "tank 4 basamak")
	eq(db.get_module("regolith_digger_3").footprint, 8, "kazici alani")
	var e2 := db.get_module("electrolyzer_2")
	eq(int(e2.process.inputs["water"]), int(db.get_module("electrolyzer").process.inputs["water"]) * 10, "surec x10")
	eq(e2.process.cycle_ticks, db.get_module("electrolyzer").process.cycle_ticks, "cevrim suresi ayni")
	eq(db.get_module("solar_2").power_solar, db.get_module("solar").power_solar * 10, "panel x10")
	eq(db.base_of("tank_gas_3"), "tank_gas", "base_of")
	eq(db.base_of("tank_gas"), "tank_gas", "base_of taban")
	eq((db.size_variants["warehouse"] as Array).size(), 4, "aile")
	# Hicbir boy kendi ailesinden bir modulun kurulmasini beklemez; tabaninin
	# kilometre tasini (varsa) aynen tasir.
	for mid in db.module_order:
		var d := db.get_module(mid)
		if d.tier < 2:
			continue
		var b := db.get_module(d.size_base)
		eq(d.requires_anywhere, b.requires_anywhere, "%s tabaninin kilometre tasini tasimiyor" % mid)
		check(d.requires_anywhere == "" or db.base_of(d.requires_anywhere) != d.size_base,
			"%s kendi ailesinden bir modul bekliyor" % mid)
		eq(d.requires_license, b.requires_license, "%s tabaninin lisansini tasimiyor" % mid)
	eq(db.get_module("regolith_digger_2").requires_anywhere, db.get_module("regolith_digger").requires_anywhere, "kazici kilometre tasi")
	# Sirada tabanin hemen ardindan gelirler (palette yan yana).
	var i := db.module_order.find("warehouse")
	eq(db.module_order[i + 1], "warehouse_2", "sira")
	stage_done("turetme")


func _test_unlock(db: ContentDb) -> void:
	var sim := Sim.new(db)
	check(not sim.module_unlocked("warehouse_2"), "bilimsiz acik")
	check(not sim.ever_built.has("warehouse"), "deneme: ambar kurulmus sayiliyor")
	sim.research["rob_truss"] = 1
	sim._effects_valid = false
	# Kucuk ambar hic kurulmadi: Buyuk yine de acilir (yalniz bilimi yeter).
	check(sim.module_unlocked("warehouse_2"), "Buyuk, bilimiyle acilmadi (kucugu kurulu degil)")
	check(not sim.module_unlocked("warehouse_3"), "Dev bilimsiz acik")
	sim.research["rob_swarm"] = 1
	check(sim.module_unlocked("warehouse_3"), "Dev, bilimiyle acilmadi (Buyuk kurulu degil)")
	check(not sim.module_unlocked("warehouse_4"), "Devasa bilimsiz acik")
	# Tabaninin kilometre tasi buyuk boyda da aranir.
	var dg := db.get_module("regolith_digger_2")
	if dg.requires_anywhere != "":
		sim.research[dg.requires_research] = 1
		sim.research[db.get_module("regolith_digger").requires_research] = 1
		check(not sim.module_unlocked("regolith_digger_2") or sim.has_built_anywhere(dg.requires_anywhere),
			"Buyuk kazici, tabaninin kilometre tasi olmadan acik")
	stage_done("kilit")


func _open_db() -> ContentDb:
	var db := ContentLoader.new().load_all()
	for mid in db.module_order:
		var d := db.get_module(mid)
		d.requires_license = ""
		d.requires_research = ""
		d.requires_anywhere = ""
	return db


func _built(sim: Sim, mid: String) -> Sim.StationModule:
	check(sim.apply_action({ "type": "quick_build", "module": mid }), "%s kurulamadi" % mid)
	var m: Sim.StationModule = sim.modules[sim.modules.size() - 1]
	for x in sim.modules:
		if not x.is_built():
			build_now(sim, x)
	sim._recalc_station()
	return m


## Yalniz bu modul kurulu (digerleri oldugu gibi kalir).
func _placed(sim: Sim, mid: String) -> Sim.StationModule:
	check(sim.apply_action({ "type": "quick_build", "module": mid }), "%s kurulamadi" % mid)
	var m: Sim.StationModule = sim.modules[sim.modules.size() - 1]
	build_now(sim, m)
	sim._recalc_station()
	return m


func _test_place() -> void:
	var sim := Sim.new(_open_db())
	var m := _built(sim, "warehouse_3")
	eq(m.def_id, "warehouse_3", "Dev ambar")
	check(m.foot_dir != "", "alan yonu yok")
	var r := sim.foot_rect(m.x, m.y, m.foot_dir, 3)
	eq(int(r["x1"]) - int(r["x0"]) + 1, 3, "alan eni")
	eq(int(r["y1"]) - int(r["y0"]) + 1, 3, "alan boyu")
	var blocked := 0
	for x in range(int(r["x0"]), int(r["x1"]) + 1):
		for y in range(int(r["y0"]), int(r["y1"]) + 1):
			if x == m.x and y == m.y:
				continue
			check(sim.foot_owner_at(x, y) == m.id, "alan sahibi")
			if not sim.can_place(x, y, "truss"):
				blocked += 1
	eq(blocked, 8, "alanin hucrelerine modul kondu")
	stage_done("yerlesim")


## Buyuk boy cok hucrelidir: alanin her hucresi modulun, cevresindeki her
## hucreye baglanilabilir; bu baglar sokum ve bolunme denetiminde sayilir.
func _test_multicell() -> void:
	var sim := Sim.new(_open_db())
	var big := _built(sim, "habitat_2")
	var cells := sim.module_cells(big)
	eq(cells.size(), 4, "2x2 hucre sayisi")
	for c in cells:
		check(sim.module_at(c.x, c.y) == big, "hucre modulun degil: %s" % str(c))
	var r := sim.module_rect(big)
	var open := 0
	var far := Vector2i(1 << 30, 0)
	for y in range(int(r["y0"]) - 1, int(r["y1"]) + 2):
		for x in range(int(r["x0"]) - 1, int(r["x1"]) + 2):
			var inside: bool = Sim._rect_has(r, x, y)
			var corner: bool = (x < int(r["x0"]) or x > int(r["x1"])) and (y < int(r["y0"]) or y > int(r["y1"]))
			if inside or corner or sim.module_at(x, y) != null:
				continue
			if sim.can_place(x, y, "habitat"):
				open += 1
				# Kurulu hucreye bitismeyen bir kenar hucresi sec.
				# ve yalniz buyuk module bitisen (baska komsusu yok).
				if absi(x - big.x) + absi(y - big.y) > 1 and far.x == 1 << 30 \
						and sim.neighbors_of(x, y).size() == 1:
					far = Vector2i(x, y)
	check(open >= 5, "buyuk modulun cevresine yasam modulu konamiyor: %d" % open)
	check(far.x != 1 << 30, "kurulu hucreden uzak kenar yok")
	if far.x == 1 << 30:
		return
	check(sim.apply_action({ "type": "place", "x": far.x, "y": far.y, "module": "habitat" }), "uzak kenara konamadi")
	var small := sim.module_at(far.x, far.y)
	check(small != null and sim.module_neighbors(small).has(big.id), "uzak kenar baga sayilmadi")
	check(sim.linked_neighbors(far.x, far.y, "habitat").has(big.id), "baglanti listesi")
	# Buyuk sokulurse kucuk kopardi: yerinde koridor kalir (tests/test_filler.gd).
	eq(sim.remove_filler(big.id), "corridor", "buyuk sokulunce kucuk kopmali: yerinde koridor kalir")
	var back := Sim.from_dict(sim.content, sim.to_dict())
	for c in cells:
		check(back.module_at(c.x, c.y) != null and back.module_at(c.x, c.y).id == big.id, "kayitta hucre kayboldu")
	check(back.can_remove(small.id), "kayittan sonra kucuk sokulemiyor")
	check(sim.can_remove(small.id) and sim.apply_action({ "type": "remove", "module": small.id }), "kucuk sokulemedi")
	check(sim.apply_action({ "type": "remove", "module": big.id }), "buyuk sokulemedi")
	for c in cells:
		check(sim.module_at(c.x, c.y) == null, "sokulen modulun hucresi kaldi")
	stage_done("cok_hucre")


func _test_capacity() -> void:
	var sim := Sim.new(_open_db())
	var before := sim.capacity_of("struct")
	_built(sim, "warehouse")
	var one := sim.capacity_of("struct") - before
	_built(sim, "warehouse_2")
	eq(sim.capacity_of("struct") - before - one, one * 10, "Buyuk ambar 10 kat")
	stage_done("kapasite")


func _test_effects(db: ContentDb) -> void:
	var sim := Sim.new(db)
	sim.research["kim_electro"] = 2
	sim._effects_valid = false
	check(sim.energy_pm("electrolyzer") < 1000, "taban etkilenmedi")
	eq(sim.energy_pm("electrolyzer_3"), sim.energy_pm("electrolyzer"), "Dev elektrolizor tabanin etkisini almadi")
	stage_done("etki")


func _test_replace() -> void:
	# Buyuk once konur (kucuklere asili olmasin: asili olsa sokum ussu boler).
	var sim := Sim.new(_open_db())
	check(sim.apply_action({ "type": "quick_build", "module": "warehouse_2" }), "Buyuk ambar konamadi")
	var big: Sim.StationModule = sim.modules[sim.modules.size() - 1]
	var a := _placed(sim, "warehouse")
	var b := _placed(sim, "warehouse")
	eq(sim.smaller_of(big.id).size(), 2, "kucukler")
	check(sim.apply_action({ "type": "replace_small", "module": big.id, "on": true }), "isaret")
	check(sim.get_module(a.id) != null, "kurulmadan sokuldu")
	var s0 := int(sim.store.get("struct", 0))
	build_now(sim, big)
	sim._recalc_station()
	sim._run_replacements()
	check(sim.get_module(a.id) == null and sim.get_module(b.id) == null, "kucukler sokulmedi")
	check(not big.replaces, "isaret kalkmadi")
	check(int(sim.store.get("struct", 0)) > s0, "bedel iade edilmedi")
	# Kurulu buyukte hemen soker; kucuk yoksa bir sey yapmaz.
	var c := _placed(sim, "warehouse")
	check(sim.apply_action({ "type": "replace_small", "module": big.id, "on": true }), "isaret 2")
	check(sim.get_module(c.id) == null, "kurulu buyuk hemen sokmedi")
	check(not sim.apply_action({ "type": "replace_small", "module": c.id, "on": true }), "taban modulde kabul edildi")
	stage_done("sokum")


func _test_save() -> void:
	var sim := Sim.new(_open_db())
	check(sim.apply_action({ "type": "quick_build", "module": "tank_water_2" }), "Buyuk tank konamadi")
	var big: Sim.StationModule = sim.modules[sim.modules.size() - 1]
	sim.apply_action({ "type": "replace_small", "module": big.id, "on": true })
	var back := Sim.from_dict(sim.content, sim.to_dict())
	var m := back.get_module(big.id)
	check(m != null and m.replaces, "isaret kaydedilmedi")
	eq(m.foot_dir, big.foot_dir, "alan yonu")
	stage_done("kayit")


## Yapi taslari elde oldukca insaat alanina tasinir: depoda yer acilir,
## faturasi depo kapasitesinden buyuk modul de tamamlanir; sokulurse taslar
## depoya doner.
func _test_staging() -> void:
	var sim := Sim.new(_open_db())
	check(sim.apply_action({ "type": "quick_build", "module": "warehouse_4" }), "devasa ambar kuyruga girmedi")
	var m: Sim.StationModule = sim.modules[sim.modules.size() - 1]
	_only_awaiting(sim, m)
	var cost: Dictionary = sim.content.get_module("warehouse_4").cost
	check(int(cost["struct"]) > sim.capacity_of("struct"), "fatura depodan buyuk degil (test anlamsiz)")
	var guard := 0
	while m.state == Sim.ModuleState.AWAITING and guard < 500:
		guard += 1
		for rid in cost.keys():
			sim.store[rid] = maxi(sim.capacity_of(rid), 1)
		var before := sim.amount_of("struct")
		sim._step_builds()
		if guard == 1:
			check(sim.amount_of("struct") < before, "yapi tasi depodan cikmadi")
			eq(int(m.staged.get("struct", 0)), before, "yapi tasi alana tasinmadi")
			eq(int(sim.pending_bill().get("struct", 0)), int(cost["struct"]) - before, "fatura alandakini dusmuyor")
	check(m.state != Sim.ModuleState.AWAITING, "depodan buyuk faturali modul hic baslamadi")
	check(m.staged.is_empty(), "baslayan modulde alan bos degil")
	# Sokum: alandaki taslar depoya doner.
	var sim2 := Sim.new(_open_db())
	check(sim2.apply_action({ "type": "quick_build", "module": "warehouse" }), "ambar kuyruga girmedi")
	var w: Sim.StationModule = sim2.modules[sim2.modules.size() - 1]
	_only_awaiting(sim2, w)
	for rid in sim2.store.keys():
		if sim2.content.get_module("warehouse").cost.has(rid):
			sim2.store[rid] = 0
	sim2.store["struct"] = 3
	sim2._step_builds()
	eq(int(w.staged.get("struct", 0)), 3, "kismi tas alana gitmedi")
	eq(sim2.amount_of("struct"), 0, "kismi tas depoda kaldi")
	var back := Sim.from_dict(sim2.content, sim2.to_dict())
	eq(int(back.get_module(w.id).staged.get("struct", 0)), 3, "alandaki taslar kayitta yok")
	check(sim2.apply_action({ "type": "remove", "module": w.id }), "bekleyen ambar sokulemedi")
	eq(sim2.amount_of("struct"), 3, "alandaki taslar depoya donmedi")
	stage_done("alan")


## Kuyrukta yalniz bu modul beklesin (hizli kurulumun omurgalari kurulu sayilir).
func _only_awaiting(sim: Sim, keep: Sim.StationModule) -> void:
	for x in sim.modules:
		if x != keep and not x.is_built():
			build_now(sim, x)
	sim._recalc_station()
