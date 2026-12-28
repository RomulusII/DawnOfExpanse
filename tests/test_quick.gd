extends TestCase
## Yer aramasi (otomatik yerlestirme ve tasarimdaki konabilir hucreler) hizli
## yoldan yapilir: alan listeleri arama oturumunda bir kez kurulur
## (Sim.ScanCache), buyume payi yalniz hala kazanabilecek adaylar icin olculur
## (Sim._best_cell). Hizli yol, her seyi her hucrede yeniden hesaplayan referans
## yolla (Sim._scan_off) AYNI sonucu vermelidir: ayni yer, ayni omurgalar, ayni
## kural kodlari. Sure olculmez (makineye baglidir); budamanin calistigi
## olcum sayisindan denetlenir.


func expected_stages() -> Array[String]:
	return ["onbellek", "yon_bilgisi", "ayni_yer", "asteroit", "budama", "secim", "govde_alani", "toplu_eylem", "sizinti"]


func run() -> void:
	var db := _open_db()
	var sim := Sim.new(db)
	_test_same(db, sim)
	_test_cache(db, sim)
	_test_outpost(db)
	_test_probe(sim)
	_test_prune(db, sim)
	_test_pick()
	_test_reserve(db, sim)
	_test_batch(db)
	_test_leak(db)


## Kilitsiz icerik: her modul her yerde denenebilsin.
func _open_db() -> ContentDb:
	var db := ContentLoader.new().load_all()
	for mid in db.module_order:
		var d := db.get_module(mid)
		d.requires_license = ""
		d.requires_research = ""
		d.requires_anywhere = ""
		d.nea_research = ""
	return db


## Ussun bitisigindeki bos hucreler, tasarim ekraninin gezdigi sirada.
func _edge(sim: Sim) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	var seen := {}
	for m in sim.modules:
		for mc in sim.module_cells(m):
			for dir in Fixed.DIRS:
				var c := Vector2i(mc.x + Fixed.dir_delta_x(dir), mc.y + Fixed.dir_delta_y(dir))
				if seen.has(c) or sim.module_at(c.x, c.y) != null:
					continue
				seen[c] = true
				out.append(c)
	return out


## Hizli yol ile referans yol ayni mi: secilen yer, konabilir hucreler, kural kodlari.
## Yer, oyundaki gibi yalniz hucreden bagimsiz engel yokken aranir (quick_block).
func _same(sim: Sim, mid: String, where: String) -> void:
	var cells := _edge(sim)
	var search := sim.quick_block(mid) == Sim.PlaceError.OK
	var fast := str(sim.quick_spot(mid)) if search else ""
	var fast_cells := str(sim.placeable_cells(mid))
	sim.scan_begin()
	var fast_codes: Array[int] = []
	for c in cells:
		fast_codes.append(sim.place_error(c.x, c.y, mid))
	sim.scan_end()
	sim._scan_off = true
	var slow := str(sim.quick_spot(mid)) if search else ""
	var slow_cells: Array[Vector2i] = []
	var slow_codes: Array[int] = []
	for c in cells:
		var e := sim.place_error(c.x, c.y, mid)
		slow_codes.append(e)
		if e == Sim.PlaceError.OK:
			slow_cells.append(c)
	sim._scan_off = false
	eq(fast, slow, "%s: %s icin hizli arama baska yer secti" % [where, mid])
	eq(fast_cells, str(slow_cells), "%s: %s icin konabilir hucreler farkli" % [where, mid])
	eq(str(fast_codes), str(slow_codes), "%s: %s icin kural kodlari farkli" % [where, mid])


func _same_all(db: ContentDb, sim: Sim, where: String, max_tier := 99) -> void:
	for mid in db.module_order:
		if db.get_module(mid).tier <= max_tier:
			_same(sim, mid, where)


## Karisik bir dizi hizli kurulumla ussu buyutur; her adimdan once o modul
## icin iki yol karsilastirilir.
func _grow(sim: Sim, seq: Array, where: String) -> void:
	for mid: String in seq:
		if sim.quick_block(mid) != Sim.PlaceError.OK:
			continue
		_same(sim, mid, "%s (%d modul)" % [where, sim.modules.size()])
		_build(sim, mid)


## Hizli kurulum eylemi: istasyona ozgu eylem dunyadan, istasyon id'siyle gider.
func _build(st: Sim, mid: String) -> bool:
	return st.world().apply_action({ "type": "quick_build", "module": mid, "station": st.station_id })


const SEQ_A := ["truss", "warehouse", "solar", "radiator", "habitat", "battery", "tank_water", "rd_core",
	"lab_bio", "lab_fluids", "electrolyzer", "tank_gas", "thruster", "docking", "robot_station", "ship_port"]
const SEQ_B := ["warehouse_2", "habitat_2", "radiator_2", "solar_2", "slipway", "tank_cryo", "o2_transfer",
	"lab_materials", "observatory", "exposure_platform", "truss", "warehouse", "radiator", "battery_2",
	"tank_water_2", "refinery", "fuel_depot"]
const SEQ_C := ["warehouse_3", "radiator_3", "observatory_2", "rd_core_2", "tank_gas_3", "warehouse_4",
	"robot_station_2", "electrolyzer_2", "habitat", "solar", "radiator", "ship_port", "truss", "carbon_silo",
	"composite_shop", "mag_separator", "thruster_2", "lab_power", "lab_propulsion", "tank_cryo_4"]


func _test_same(db: ContentDb, sim: Sim) -> void:
	# Referans yol pahali (ozellikle ust boylar ve omurgali arama): duraklarda
	# butun moduller ilk bir-iki boyla, ust boylar buyume adimlarinda tek tek.
	_same_all(db, sim, "bos us", 2)
	_grow(sim, SEQ_A, "buyume 1")
	_same_all(db, sim, "kucuk us", 1)
	_grow(sim, SEQ_B, "buyume 2")
	_same_all(db, sim, "orta us", 1)
	_grow(sim, SEQ_C, "buyume 3")
	_same_all(db, sim, "buyuk us", 1)
	gte(sim.modules.size(), 45, "deneme ussu buyumedi")
	var multi := 0
	for m in sim.modules:
		if db.get_module(m.def_id).multicell:
			multi += 1
	gte(multi, 4, "deneme ussunde cok hucreli modul az")
	gte(sim.port_areas().size(), 1, "deneme ussunde liman yok")
	gte(sim.build_zones().size(), 1, "deneme ussunde kizak yok")
	stage_done("ayni_yer")


## Listedeki dikdortgenlerin hucre tablosu (anahtar -> kapsayan sayisi).
func _table(sim: Sim, rects: Array) -> String:
	var t := {}
	for r in rects:
		for cy in range(int(r["y0"]), int(r["y1"]) + 1):
			for cx in range(int(r["x0"]), int(r["x1"]) + 1):
				var k := sim._key(cx, cy)
				t[k] = int(t.get(k, 0)) + 1
	return _sorted(t)


func _sorted(t: Dictionary) -> String:
	var keys := t.keys()
	keys.sort()
	var parts: Array[String] = []
	for k in keys:
		parts.append("%s=%s" % [k, str(t[k])])
	return ",".join(parts)


## Acik oturumun onbellegi, taze kurulan listelerle ayni mi?
func _cache_matches(db: ContentDb, sim: Sim, where: String) -> void:
	var sc := sim._scan
	check(sc != null, "%s: oturum acik degil" % where)
	if sc == null:
		return
	eq(str(sc.zones), str(sim.build_zones()), "%s: kizak bolgeleri onbellegi bayat" % where)
	eq(str(sc.foots), str(sim.footprints()), "%s: buyuk alan onbellegi bayat" % where)
	eq(str(sc.ports), str(sim.port_areas()), "%s: liman alani onbellegi bayat" % where)
	eq(_sorted(sc.zone_cells), _table(sim, sim.build_zones()), "%s: bolge hucre tablosu bayat" % where)
	eq(_sorted(sc.foot_cells), _table(sim, sim.footprints()), "%s: alan hucre tablosu bayat" % where)
	eq(_sorted(sc.port_cells), _table(sim, sim.port_areas()), "%s: liman hucre tablosu bayat" % where)
	eq(sc.by_id.size(), sim.modules.size(), "%s: id dizini eksik ya da fazla" % where)
	var press: Array = []
	for m in sim.modules:
		check(sc.by_id.get(m.id) == m, "%s: id dizini yanlis modulu gosteriyor (%d)" % [where, m.id])
		check(sim.get_module(m.id) == m, "%s: get_module yanlis modulu verdi (%d)" % [where, m.id])
		if db.get_module(m.def_id).pressurized:
			press.append(m)
	check(sim.get_module(987654) == null, "%s: olmayan modul bulundu" % where)
	check(sc.press == press, "%s: basincli modul listesi bayat" % where)
	eq(str(sim._reserve()), str(sim.hull_reserve()), "%s: govde alani onbellegi bayat" % where)
	eq(sim._has_pressurized(), not press.is_empty(), "%s: basincli govde sorusu yanlis" % where)


func _test_cache(db: ContentDb, sim: Sim) -> void:
	check(sim._scan == null, "arama disinda oturum acik")
	sim.scan_begin()
	_cache_matches(db, sim, "oturum basi")
	var growth0 := sim.pressure_growth()
	# Gecici modul ekle / geri al: onbellek her adimda taze listeyle ayni kalmali.
	var tried := 0
	for mid: String in ["truss", "habitat", "warehouse_2", "habitat_2", "ship_port", "slipway", "radiator_3", "warehouse_4"]:
		var spot := Vector2i(1 << 20, 0)
		for c in _edge(sim):
			if sim.can_place(c.x, c.y, mid):
				spot = c
				break
		if spot.x == 1 << 20:
			continue
		tried += 1
		sim._temp_add(spot.x, spot.y, mid)
		_cache_matches(db, sim, "gecici %s eklendi" % mid)
		# Ic ice: gecici modulun yanina bir omurga daha.
		var more := Vector2i(1 << 20, 0)
		for c in _edge(sim):
			if sim.can_place(c.x, c.y, "truss"):
				more = c
				break
		if more.x != 1 << 20:
			sim._temp_add(more.x, more.y, "truss")
			_cache_matches(db, sim, "gecici %s + omurga" % mid)
			sim._temp_pop()
		sim._temp_pop()
		_cache_matches(db, sim, "gecici %s geri alindi" % mid)
	gte(tried, 6, "gecici ekleme denemelerinin cogu yer bulamadi")
	eq(sim.pressure_growth(), growth0, "gecici eklemeler buyume payini degistirdi")
	sim.scan_end()
	check(sim._scan == null, "oturum kapanmadi")
	# Oturumdaki buyume payi, oturumsuz olcumle ayni (ek alanlarla da).
	var extra: Array = [{ "x0": 2, "x1": 4, "y0": -3, "y1": -1 }]
	for c in _edge(sim).slice(0, 40):
		var slow := sim.pressure_growth(c, extra)
		sim.scan_begin()
		eq(sim.pressure_growth(c, extra), slow, "oturumda buyume payi farkli olculdu (%s)" % str(c))
		sim.scan_end()
	stage_done("onbellek")


## Asteroit istasyonu: kok basincsiz, modul az, kazi sahasi gibi tek hucreli
## buyuk alanlar var.
func _test_outpost(db: ContentDb) -> void:
	var sim := Sim.new(db)
	var sh := Sim.Ship.new()
	sh.id = sim._next_ship_id
	sim._next_ship_id += 1
	sh.design = db.get_variant("core_ship", "mk1").design.duplicate(true)
	sh.def_id = sim.ship_def(sh).id
	sh.target = db.nea_targets()[0].id
	sim.ships.append(sh)
	sim._found_outpost(sh)
	eq(sim.outposts.size(), 1, "asteroit istasyonu kurulamadi")
	if sim.outposts.is_empty():
		return
	var o: Sim = sim.outposts[0]
	eq(o.site_kind(), "nea", "kurulan istasyon asteroitte degil")
	_same_all(db, o, "asteroit, ilk hal", 1)
	var built := 0
	for mid: String in ["regolith_digger", "regolith_silo", "shelter", "solar", "radiator", "warehouse", "refinery",
			"truss", "regolith_digger", "battery", "tank_water", "habitat", "electrolyzer", "warehouse_2"]:
		if o.quick_block(mid) != Sim.PlaceError.OK:
			continue
		_same(o, mid, "asteroit (%d modul)" % o.modules.size())
		if _build(o, mid):
			built += 1
	gte(built, 6, "asteroitte deneme modulleri kurulamadi")
	_same_all(db, o, "asteroit, buyumus", 1)
	# Cok hucreli boylar: alanlari kazi sahasina (hucreleri bos, tek hucreli
	# modulun buyuk alani) tasamaz.
	check(_far_digger(o), "liman alaninin disina kazici kurulamadi")
	for mid: String in ["warehouse_2", "solar_2", "radiator_2", "warehouse_3", "tank_water_4"]:
		_same(o, mid, "asteroit, buyuk boy")
	_area_blocks(db, o)
	o.scan_begin()
	_cache_matches(db, o, "asteroit oturumu")
	o.scan_end()
	stage_done("asteroit")


## Saklanan yon bilgisi (Sim._multicell_probe) gecici eklemede ve geri almada
## silinmeli. Once oturumsuz beklenenler (omurgadan once / sonra), sonra ayni
## adimlar oturumda: her asamada ayni yanitlar.
func _test_probe(sim: Sim) -> void:
	var cells := _edge(sim)
	var changed := 0
	var tried := 0
	for mid: String in ["warehouse_2", "radiator_2", "warehouse_3", "tank_water_4"]:
		var n := 0
		for ti in range(tried % 5, cells.size(), 7):
			var t := cells[ti]
			if not sim.can_place(t.x, t.y, "truss"):
				continue
			n += 1
			if n > 6:
				break
			tried += 1
			var near: Array[Vector2i] = []
			for c in cells:
				if c != t and absi(c.x - t.x) <= 4 and absi(c.y - t.y) <= 4:
					near.append(c)
			for c in sim._cells_around(t):
				if not near.has(c):
					near.append(c)
			var before := _probe_all(sim, mid, near)
			sim._temp_add(t.x, t.y, "truss")
			var after := _probe_all(sim, mid, near)
			sim._temp_pop()
			if before != after:
				changed += 1
			var where := "%s, omurga (%d,%d)" % [mid, t.x, t.y]
			sim.scan_begin()
			eq(_probe_all(sim, mid, near), before, "%s: oturumda yon bilgisi farkli" % where)
			sim._temp_add(t.x, t.y, "truss")
			eq(_probe_all(sim, mid, near), after, "%s: gecici eklemeden sonra yon bilgisi bayat" % where)
			sim._temp_pop()
			eq(_probe_all(sim, mid, near), before, "%s: geri almadan sonra yon bilgisi bayat" % where)
			sim.scan_end()
	gte(tried, 12, "yon bilgisi denemesi az")
	# Omurga yanitlari degistirmiyorsa bayat bilgi de yakalanmazdi.
	gte(changed, 6, "gecici omurga yon bilgisini degistirmedi: deneme bir sey olcmuyor")
	stage_done("yon_bilgisi")


func _probe_all(sim: Sim, mid: String, cells: Array[Vector2i]) -> String:
	var out: PackedStringArray = []
	for c in cells:
		out.append("%d%s" % [sim.place_error(c.x, c.y, mid), sim.multicell_dir(c.x, c.y, mid)])
	return ",".join(out)


## Budamali secim (Sim._pick_best) rastgele puanlarla: hepsini olcen duz
## secimle ayni aday (esitlikte ilk gelen), esik verilince de esigi gecen en
## iyi aday kaybolmaz. Puan araligi dar tutulur ki esitlik bol olsun.
func _test_pick() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 20261228
	var bad := ""
	var total := 0
	var measured := 0
	for round in 4000:
		var n := rng.randi_range(0, 14)
		var stat: Array[int] = []
		var grow: Array[int] = []
		for i in n:
			stat.append(rng.randi_range(0, 5))
			grow.append(-rng.randi_range(1, 3) if rng.randi_range(0, 2) == 0 else 0)
		var bi := -1
		var bs := 0
		for i in n:
			if bi < 0 or stat[i] + grow[i] > bs:
				bi = i
				bs = stat[i] + grow[i]
		var calls := [0]
		var g := func(i: int) -> int:
			calls[0] += 1
			return grow[i]
		var got: Array = Sim._pick_best(stat, g, Sim.NO_FLOOR)
		total += n
		measured += int(calls[0])
		if bad == "" and (int(got[0]) != bi or (bi >= 0 and int(got[1]) != bs)):
			bad = "ust sinir %s, buyume %s: beklenen %d (%d), gelen %s" % [stat, grow, bi, bs, got]
		if bi < 0 or bad != "":
			continue
		var edge: Array = Sim._pick_best(stat, g, bs - 1)
		if int(edge[0]) != bi or int(edge[1]) != bs:
			bad = "esik %d: ust sinir %s, buyume %s: beklenen %d, gelen %s" % [bs - 1, stat, grow, bi, edge]
		for b: int in [bs, bs + 2]:
			var cut: Array = Sim._pick_best(stat, g, b)
			if int(cut[0]) >= 0 and int(cut[1]) > b:
				bad = "esik %d gecilemezken gecildi: %s / %s -> %s" % [b, stat, grow, cut]
	eq(bad, "", "budamali secim duz secimden farkli")
	lte(measured + 1, total, "budamali secim hicbir olcumu atlamadi")
	stage_done("secim")


## Liman alaninin disinda bir kazi sahasi: en guneydeki modulden guneye omurga
## zinciri, ucuna kazici. (Liman alaninin icindeki sahaya tasan alan zaten liman
## kuralindan da engellenir; saha kurali ancak disarida tek basina olculur.)
func _far_digger(o: Sim) -> bool:
	var y1 := -(1 << 20)
	for p in o.port_areas():
		y1 = maxi(y1, int(p["y1"]))
	var tip := Vector2i(0, -(1 << 20))
	for m in o.modules:
		for mc in o.module_cells(m):
			if mc.y > tip.y:
				tip = mc
	for _i in 14:
		var c := Vector2i(tip.x, tip.y + 1)
		if tip.y >= y1 + 2 and o.can_place(c.x, c.y, "regolith_digger"):
			return _place(o, c, "regolith_digger")
		if not _place(o, c, "truss"):
			return false
		tip = c
	return false


func _place(st: Sim, c: Vector2i, mid: String) -> bool:
	return st.world().apply_action({ "type": "place", "x": c.x, "y": c.y, "module": mid, "station": st.station_id })


## Cok hucreli modulun alani, hucreleri BOS olan bir alana (kazi sahasi) tasarsa
## engellenir: oturumda bu, alan hucre tablosundan okunur. Yalniz saha yuzunden
## (liman alani da degmeden) engellenen yonler sayilir; hic yoksa deneme bu
## kurali olcmuyor demektir.
func _area_blocks(db: ContentDb, o: Sim) -> void:
	var only_area := 0
	for mid: String in ["warehouse_2", "warehouse_3", "warehouse_4"]:
		var d := db.get_module(mid)
		for c in _edge(o):
			if o.foot_owner_at(c.x, c.y) != 0 or o.zone_owner_at(c.x, c.y) != 0:
				continue
			for dir: String in o._multicell_dirs(c.x, c.y):
				var slow := o._multicell_error(c.x, c.y, d, dir)
				o.scan_begin()
				var fast := o._multicell_error(c.x, c.y, d, dir)
				o.scan_end()
				eq(fast, slow, "%s (%d,%d) %s: cok hucreli alan kurali oturumda farkli" % [mid, c.x, c.y, dir])
				var r := o.foot_rect(c.x, c.y, dir, d.footprint)
				var full := false
				var area := false
				for cy in range(int(r["y0"]), int(r["y1"]) + 1):
					for cx in range(int(r["x0"]), int(r["x1"]) + 1):
						if o.module_at(cx, cy) != null or o.zone_owner_at(cx, cy) != 0:
							full = true
						elif o.foot_owner_at(cx, cy) != 0:
							area = true
				for a in o.port_areas():
					if o._rects_overlap(r, a):
						full = true
				if area and not full:
					only_area += 1
					eq(slow, Sim.PlaceError.FOOT_BLOCKED, "%s (%d,%d) %s: kazi sahasina tasan alan engellenmedi" % [mid, c.x, c.y, dir])
	gte(only_area, 1, "yalniz kazi sahasi yuzunden engellenen yon yok: deneme kurali olcmuyor")


## Budama: basincsiz modulde buyume payi adaylarin kucuk bir kismi icin
## olculur, sonuc hepsini olcmekle aynidir. Aday sirasi degisince de (esitlikte
## ilk gelen kazanir) ayni kalir.
func _test_prune(db: ContentDb, sim: Sim) -> void:
	var cells: Array[Vector2i] = sim._frontier()
	var back: Array[Vector2i] = cells.duplicate()
	back.reverse()
	var odd: Array[Vector2i] = []
	for i in cells.size():
		if i % 2 == 1:
			odd.append(cells[i])
	var total_cand := 0
	var total_calls := 0
	var nth := 0
	for mid in db.module_order:
		var d := db.get_module(mid)
		if d.tier > 2 or sim.quick_block(mid) != Sim.PlaceError.OK:
			continue
		nth += 1
		# Ters ve seyrek sira her ucuncu modulde (hepsinde denemek uzun surer).
		var lists: Array = [cells, back, odd] if nth % 3 == 1 else [cells]
		sim.scan_begin()
		var base := sim.pressure_growth()
		for list: Array[Vector2i] in lists:
			var n0: int = sim._scan.growth_calls
			var fast := str(sim._best_cell(mid, list, base))
			var calls: int = sim._scan.growth_calls - n0
			var full := sim._best_cell_full(mid, list, base)
			eq(fast, str(full), "%s: budanmis arama baska hucre secti" % mid)
			# Esikli arama: en iyi puan esigi geciyorsa ayni hucre; gecmiyorsa
			# cagiranin yok sayacagi bir sonuc (bos ya da esik alti).
			if not full.is_empty():
				var top := int(full["score"])
				eq(str(sim._best_cell(mid, list, base, top - 1)), str(full), "%s: esigi gecen en iyi hucre kayboldu" % mid)
				for fl: int in [top, top + 50]:
					var cut := sim._best_cell(mid, list, base, fl)
					check(cut.is_empty() or int(cut["score"]) <= fl, "%s: esik alti olmasi gereken sonuc esigi gecti" % mid)
			if not d.pressurized and list == cells:
				var cand := 0
				for c in list:
					if sim.can_place(c.x, c.y, mid):
						cand += 1
				total_cand += cand
				total_calls += calls
				lte(calls, cand, "%s: adaydan cok buyume olcumu" % mid)
		sim.scan_end()
	gte(total_cand, 200, "budama denemesinde aday az")
	# Olcumlerin cogu atlanmali: uc adaydan en cok biri olculur.
	lte(total_calls * 3, total_cand, "budama calismiyor: %d adaya %d buyume olcumu" % [total_cand, total_calls])
	stage_done("budama")


## "Modul govde alanina tasar mi" sorusu cok hucreli modulde eskiden modulu
## gecici ekleyip kapladigi hucrelere bakardi; simdi eklemeden, konacagi yonun
## alanindan hesaplar. Ikisi her hucrede ayni yaniti vermeli (oturumda ve disinda).
func _test_reserve(db: ContentDb, sim: Sim) -> void:
	var res := sim.hull_reserve()
	check(not res.is_empty(), "deneme ussunde govde alani yok")
	var cells := _edge(sim)
	var yes := 0
	var no := 0
	var nth := 0
	for mid in db.module_order:
		var d := db.get_module(mid)
		if not d.multicell:
			continue
		nth += 1
		# Oturumda her hucre; oturum disinda (pahali) her modulde besinci hucre.
		var old: Array[bool] = []
		var in_scan: Array[bool] = []
		sim.scan_begin()
		for c in cells:
			old.append(_reserve_by_adding(sim, c, d, res))
			in_scan.append(sim._in_hull_reserve(c, d, res))
		sim.scan_end()
		for i in cells.size():
			var c := cells[i]
			if old[i] != in_scan[i]:
				check(false, "%s (%d,%d): govde alani yaniti degisti (eski %s, yeni %s)" % [mid, c.x, c.y, old[i], in_scan[i]])
			if i % 5 == nth % 5 and sim._in_hull_reserve(c, d, res) != old[i]:
				check(false, "%s (%d,%d): govde alani yaniti oturum disinda farkli" % [mid, c.x, c.y])
			if old[i]:
				yes += 1
			else:
				no += 1
	gte(yes, 20, "govde alanina tasan cok hucreli aday az")
	gte(no, 20, "govde alanina tasmayan cok hucreli aday az")
	stage_done("govde_alani")


func _reserve_by_adding(sim: Sim, c: Vector2i, d: ContentDb.ModuleDef, res: Dictionary) -> bool:
	sim._temp_add(c.x, c.y, d.id)
	var cells := sim.module_cells(sim.modules[sim.modules.size() - 1])
	sim._temp_pop()
	for cc in cells:
		if sim._rect_has(res, cc.x, cc.y):
			return true
	if d.has_zone() and sim._rects_overlap(res, sim.zone_rect(c.x, c.y, sim.slipway_dir(c.x, c.y), d)):
		return true
	if d.footprint > 0 and sim._rects_overlap(res, sim.foot_rect(c.x, c.y, sim._foot_dir_for(c.x, c.y, d), d.footprint)):
		return true
	if d.port_area > 0 and sim._rects_overlap(res, sim.port_rect(c.x, c.y, d)):
		return true
	return false


## Eylemler art arda uygulanirken oturum acik tutulabilir (tasarim taslagi
## boyle kurulur): yerlestirme onbellegi gunceller, baska eylem taze kurar.
## Oturumsuz uygulanan ayni eylemlerle AYNI sonuc: her adimda ayni yanit, ayni
## onbellek, sonda ayni durum.
func _test_batch(db: ContentDb) -> void:
	var a := Sim.new(db)     # oturumsuz
	var b := Sim.new(db)     # tek oturumda
	b.scan_begin()
	var placed := 0
	var refused := 0
	var removed := 0
	var step := 0
	for mid: String in SEQ_A + SEQ_B + SEQ_C:
		step += 1
		if a.quick_block(mid) != Sim.PlaceError.OK:
			continue
		var spot: Dictionary = a.quick_spot(mid)
		if spot.is_empty():
			continue
		var acts: Array = []
		for t: Vector2i in spot["truss"]:
			acts.append({ "type": "place", "x": t.x, "y": t.y, "module": "truss" })
		var at: Vector2i = spot["at"]
		acts.append({ "type": "place", "x": at.x, "y": at.y, "module": mid })
		# Reddedilecekler de: dolu hucre ve usse degmeyen hucre.
		acts.append({ "type": "place", "x": at.x, "y": at.y, "module": mid })
		acts.append({ "type": "place", "x": at.x + 60, "y": at.y + 60, "module": mid })
		# Arada bir sokum (yerlestirme disi eylem: oturum taze kurulur).
		if step % 9 == 0:
			var last: Sim.StationModule = a.modules[a.modules.size() - 1]
			if a.can_remove(last.id):
				acts.append({ "type": "remove", "module": last.id })
		for act: Dictionary in acts:
			var ra := a.apply_action(act)
			var rb := b.apply_action(act)
			eq(rb, ra, "adim %d: %s oturumda farkli sonuclandi" % [step, str(act)])
			if String(act["type"]) == "remove":
				removed += 1 if ra else 0
			elif ra:
				placed += 1
			else:
				refused += 1
			check(b._scan != null and b._scan.depth == 1, "adim %d: eylem oturumu kapatti ya da derinligi bozdu" % step)
		_cache_matches(db, b, "toplu eylem, adim %d" % step)
	b.scan_end()
	check(b._scan == null, "toplu eylemden sonra oturum kapanmadi")
	eq(str(b.to_dict()), str(a.to_dict()), "oturumda uygulanan eylemler baska bir us kurdu")
	gte(placed, 45, "toplu eylemde yerlestirme az")
	gte(refused, 60, "toplu eylemde reddedilen az")
	gte(removed, 3, "toplu eylemde sokum az")
	stage_done("toplu_eylem")


## Oturum arama bitince kapanir; acik kalmis oturum zaman ilerleyince atilir,
## gercek degisiklikte guncel kalir.
func _test_leak(db: ContentDb) -> void:
	var sim := Sim.new(db)
	sim.quick_spot("warehouse")
	check(sim._scan == null, "quick_spot oturumu acik birakti")
	sim.placeable_cells("warehouse")
	check(sim._scan == null, "placeable_cells oturumu acik birakti")
	sim.scan_begin()
	sim.scan_begin()
	sim.scan_end()
	check(sim._scan != null, "ic ice oturumun ici kapaninca disi da kapandi")
	sim.scan_end()
	check(sim._scan == null, "ic ice oturum kapanmadi")
	# Sizinti: oturum acikken gercek yerlestirme ve sokum.
	sim.scan_begin()
	var spot: Dictionary = sim.quick_spot("truss")
	var at: Vector2i = spot["at"]
	check(sim._scan != null, "ic arama distaki oturumu kapatti")
	check(sim.apply_action({ "type": "place", "x": at.x, "y": at.y, "module": "truss" }), "omurga konamadi")
	check(sim._scan != null, "gercek yerlestirme acik oturumu kapatti")
	_cache_matches(db, sim, "acik oturumda gercek yerlestirme")
	var placed := sim.module_at(at.x, at.y)
	check(placed != null and placed.def_id == "truss", "yeni modul bulunamiyor")
	eq(sim.place_error(at.x, at.y, "truss"), Sim.PlaceError.OCCUPIED, "dolu hucre bos gorunuyor")
	check(sim.apply_action({ "type": "remove", "module": placed.id }), "omurga sokulemedi")
	check(sim._scan != null, "sokum eylemi acik oturumu kapatti")
	_cache_matches(db, sim, "acik oturumda sokum")
	# Ic ice oturumda yerlestirme disi eylem derinligi korur.
	sim.scan_begin()
	check(sim.apply_action({ "type": "set_vent", "vent": false }), "zararsiz eylem uygulanamadi")
	check(sim._scan != null and sim._scan.depth == 2, "eylem ic ice oturumun derinligini bozdu")
	sim.scan_end()
	check(sim._scan != null, "ic oturum kapaninca dis oturum da kapandi (eylemden sonra)")
	check(sim.module_at(at.x, at.y) == null, "sokulen modul hala bulunuyor")
	eq(sim.place_error(at.x, at.y, "truss"), Sim.PlaceError.OK, "bosalan hucreye konamiyor")
	# Zaman ilerleyince acik kalmis oturum atilir.
	sim.advance(1)
	check(sim._scan == null, "zaman ilerledi, acik oturum atilmadi")
	# Eylemsiz, dogrudan sokum da oturumu atar (bayat kalmasin).
	check(sim.apply_action({ "type": "place", "x": at.x, "y": at.y, "module": "truss" }), "omurga yeniden konamadi")
	sim.scan_begin()
	check(sim._do_remove(sim.module_at(at.x, at.y).id), "omurga dogrudan sokulemedi")
	check(sim._scan == null, "dogrudan sokum acik oturumu atmadi")
	# Referans dugmesi aciksa oturum hic acilmaz.
	sim._scan_off = true
	sim.scan_begin()
	check(sim._scan == null, "referans yolda oturum acildi")
	sim.scan_end()
	sim._scan_off = false
	stage_done("sizinti")
