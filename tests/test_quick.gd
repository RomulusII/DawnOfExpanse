extends TestCase
## Yer aramasi (otomatik yerlestirme ve tasarimdaki konabilir hucreler) hizli
## yoldan yapilir: alan listeleri arama oturumunda bir kez kurulur
## (Sim.ScanCache), buyume payi yalniz hala kazanabilecek adaylar icin olculur
## (Sim._best_cell). Hizli yol, her seyi her hucrede yeniden hesaplayan referans
## yolla (Sim._scan_off) AYNI sonucu vermelidir: ayni yer, ayni omurgalar, ayni
## kural kodlari. Sure olculmez (makineye baglidir); budamanin calistigi
## olcum sayisindan denetlenir.


func expected_stages() -> Array[String]:
	return ["onbellek", "yon_bilgisi", "ayni_yer", "izgara", "asteroit", "budama", "secim", "govde_alani",
		"toplu_eylem", "artimli_hucreler", "derli_toplu", "sizinti"]


func run() -> void:
	var db := _open_db()
	var sim := Sim.new(db)
	_test_same(db, sim)
	_test_grid(db, sim)
	_test_cache(db, sim)
	_test_outpost(db)
	_test_probe(sim)
	_test_prune(db, sim)
	_test_pick()
	_test_reserve(db, sim)
	_test_batch(db)
	_test_next(db)
	_test_compact(db)
	_test_leak(db)


## Otomatik yerlestirme ussu derli toplu tutar: buyuk boy moduller de kucukler
## gibi merkeze yakin durur. Uzaklik odulu (kizak ve kazici icin) cok hucreli
## boylara da islerken her yeni modul oncekinin en uzak ucuna takiliyor, ayni
## dizi 45 x 83 hucrelik capraz bir zincir kuruyordu (dolu hucre orani %16).
func _test_compact(db: ContentDb) -> void:
	var sim := Sim.new(db)
	var seq: Array = ["truss", "warehouse", "solar", "radiator", "habitat", "battery", "tank_water", "rd_core",
		"lab_bio", "electrolyzer", "tank_gas", "thruster", "docking", "robot_station", "ship_port"]
	for i in 16:
		seq.append("solar_2")
	for i in 6:
		seq.append("battery_3")
	for i in 5:
		seq.append("tank_water_4")
	for i in 5:
		seq.append("warehouse_4")
	for i in 4:
		seq.append("radiator_3")
	var built := 0
	for mid: String in seq:
		if sim.quick_block(mid) == Sim.PlaceError.OK and _build(sim, mid):
			built += 1
	gte(built, 45, "derli toplu denemesinde kurulan modul az")
	var root := sim._root_cell()
	var x0 := root.x
	var x1 := root.x
	var y0 := root.y
	var y1 := root.y
	var filled := 0
	var far := 0
	var far_id := ""
	for m in sim.modules:
		var d := db.get_module(m.def_id)
		for c in sim.module_cells(m):
			filled += 1
			x0 = mini(x0, c.x)
			x1 = maxi(x1, c.x)
			y0 = mini(y0, c.y)
			y1 = maxi(y1, c.y)
			var dist := absi(c.x - root.x) + absi(c.y - root.y)
			if d.multicell and dist > far:
				far = dist
				far_id = m.def_id
	var area := (x1 - x0 + 1) * (y1 - y0 + 1)
	gte(filled * 100 / area, 30, "us daginik: %d x %d hucrelik kutunun yalniz %%%d'i dolu" % [
		x1 - x0 + 1, y1 - y0 + 1, filled * 100 / area])
	lte(far, 45, "buyuk boy modul kokten cok uzaga kondu: %s, %d hucre" % [far_id, far])
	stage_done("derli_toplu")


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
	"tank_water_2", "carbonyl_refinery", "fuel_depot"]
const SEQ_C := ["warehouse_3", "radiator_3", "observatory_2", "rd_core_2", "tank_gas_3", "warehouse_4",
	"robot_station_2", "electrolyzer_2", "habitat", "solar", "radiator", "ship_port", "truss", "carbon_silo",
	"composite_shop", "foundry", "thruster_2", "lab_power", "lab_propulsion", "tank_cryo_4"]


## Izgara sorgulari (komsular, bos yanlar, alan cevresi, sinir hucreleri) tam
## sayi anahtarla ve acik yazilmis dort yonle calisir (Sim._key, KEY_ROW):
## yer aramasinin suresi bunlardadir. Burada her biri, yon listesi ve module_at
## ile yazilmis dolaysiz tanimla karsilastirilir; buyume payi dolaysiz bir
## yayilimla, baglanma tablosu sinif cifti listesiyle.
func _test_grid(db: ContentDb, sim: Sim) -> void:
	# Anahtar tek ve (y, x) sirasinda artar, eksi koordinatlarda da.
	var keys := {}
	var prev := -(1 << 62)
	var ordered := true
	for y in range(-40, 41):
		for x in range(-40, 41):
			var k: int = sim._key(x, y)
			ordered = ordered and k > prev
			prev = k
			keys[k] = true
	check(ordered, "hucre anahtari (y, x) sirasinda artmiyor")
	eq(keys.size(), 81 * 81, "hucre anahtarlari cakisiyor")

	var x0 := 0
	var x1 := 0
	var y0 := 0
	var y1 := 0
	for m in sim.modules:
		for mc in sim.module_cells(m):
			x0 = mini(x0, mc.x)
			x1 = maxi(x1, mc.x)
			y0 = mini(y0, mc.y)
			y1 = maxi(y1, mc.y)
	var wrong: Array[String] = []
	var cells := 0
	var rects := 0
	var touching := 0
	for y in range(y0 - 3, y1 + 4):
		for x in range(x0 - 3, x1 + 4):
			cells += 1
			var near: Array[int] = []
			var free: Array[Vector2i] = []
			var full: Array[String] = []
			for dir in Fixed.DIRS:
				var c := Vector2i(x + Fixed.dir_delta_x(dir), y + Fixed.dir_delta_y(dir))
				var m := sim.module_at(c.x, c.y)
				if m != null:
					near.append(m.id)
					full.append(dir)
				else:
					free.append(c)
			if str(sim.neighbors_of(x, y)) != str(near):
				wrong.append("neighbors_of(%d, %d)" % [x, y])
			if str(sim._cells_around(Vector2i(x, y))) != str(free):
				wrong.append("_cells_around(%d, %d)" % [x, y])
			if sim.slipway_dir(x, y) != (Fixed.dir_opposite(full[0]) if full.size() == 1 else ""):
				wrong.append("slipway_dir(%d, %d)" % [x, y])
			var away: Array[String] = []
			for dir in full:
				away.append(Fixed.dir_opposite(dir))
			for dir in Fixed.DIRS:
				if not away.has(dir):
					away.append(dir)
			if str(sim._multicell_dirs(x, y)) != str(away):
				wrong.append("_multicell_dirs(%d, %d)" % [x, y])
			if (x + y) % 2 != 0:
				continue
			for dir in Fixed.DIRS:
				for size: int in [2, 4]:
					rects += 1
					var r := sim.foot_rect(x, y, dir, size)
					var ids: Array[int] = []
					for cy in range(int(r["y0"]), int(r["y1"]) + 1):
						for cx in range(int(r["x0"]), int(r["x1"]) + 1):
							for d2 in Fixed.DIRS:
								var nx := cx + Fixed.dir_delta_x(d2)
								var ny := cy + Fixed.dir_delta_y(d2)
								if Sim._rect_has(r, nx, ny):
									continue
								var nm := sim.module_at(nx, ny)
								if nm != null and not ids.has(nm.id):
									ids.append(nm.id)
					var inside := 0
					for m in sim.modules:
						if Sim._rect_has(r, m.x, m.y):
							inside += 1
					if ids.size() >= 2:
						touching += 1
					if str(sim._rect_neighbors(r)) != str(ids):
						wrong.append("_rect_neighbors(%d, %d, %s, %d)" % [x, y, dir, size])
					if sim._modules_in(r) != inside or sim._any_module_in(r) != (inside > 0):
						wrong.append("_modules_in(%d, %d, %s, %d)" % [x, y, dir, size])
	for m in sim.modules:
		var ports: Array[String] = []
		for dir in Fixed.DIRS:
			if sim.module_at(m.x + Fixed.dir_delta_x(dir), m.y + Fixed.dir_delta_y(dir)) == null:
				ports.append(dir)
		if str(sim.free_ports(m.id)) != str(ports):
			wrong.append("free_ports(%d)" % m.id)
	eq(wrong.size(), 0, "izgara sorgusu dolaysiz tanimdan farkli: %s" % str(wrong.slice(0, 6)))
	gte(cells, 400, "izgara denemesi az hucre gezdi")
	gte(touching, 100, "alan cevresi denemesinde birden cok komsulu alan az")

	# Sinir hucreleri: usse bitisik bos hucrelerin hepsi, (y, x) sirasinda
	# (esit puanda ilk gelen kazanir: sira sonucu belirler).
	var edge := _edge(sim)
	edge.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return a.y < b.y if a.y != b.y else a.x < b.x)
	eq(str(sim._frontier()), str(edge), "sinir hucreleri eksik ya da (y, x) sirasinda degil")

	# Buyume payi: oturumsuz, oturumda, atlanan hucre ve ek alanla.
	var bad_growth: Array[String] = []
	var grown := 0
	eq(sim.pressure_growth(), _growth_ref(sim, Vector2i(1 << 30, 0), []), "buyume payi dolaysiz yayilimdan farkli")
	for i in range(0, edge.size(), 3):
		var c := edge[i]
		var extra: Array = [sim.foot_rect(c.x, c.y, Fixed.DIRS[i % 4], 3)] if i % 2 == 0 else []
		var want := _growth_ref(sim, c, extra)
		var plain := sim.pressure_growth(c, extra)
		sim.scan_begin()
		var cached := sim.pressure_growth(c, extra)
		sim.scan_end()
		grown += 1
		if plain != want or cached != want:
			bad_growth.append("%s ek %d: beklenen %d, oturumsuz %d, oturumda %d" % [c, extra.size(), want, plain, cached])
	eq(bad_growth.size(), 0, "buyume payi dolaysiz yayilimdan farkli: %s" % str(bad_growth.slice(0, 4)))
	gte(grown, 20, "buyume payi denemesi az")

	# Baglanma: sinif cifti tablosu, listeyi tek tek gezmekle ayni.
	var bad_link: Array[String] = []
	var links := 0
	for a_id in db.module_order:
		for b_id in db.module_order:
			var a := db.get_module(a_id)
			var b := db.get_module(b_id)
			var want := false
			if a.id == b.id and ContentDb.SAME_TYPE_LINKS.has(a.id):
				want = true
			else:
				for pair in ContentDb.PLACEMENT_LINKS:
					if (pair[0] == a.placement_class and pair[1] == b.placement_class) \
							or (pair[0] == b.placement_class and pair[1] == a.placement_class):
						want = a.id == b.id if a.placement_class == "kanat" and b.placement_class == "kanat" else true
						break
			if want:
				links += 1
			if db.can_link(a, b) != want:
				bad_link.append("%s-%s" % [a_id, b_id])
	eq(bad_link.size(), 0, "baglanma kurali sinif listesinden farkli: %s" % str(bad_link.slice(0, 6)))
	gte(links, 100, "baglanabilen cift az: deneme bir sey olcmuyor")

	# Kurulamayan tip (yer, adet, on kosul) icin yer onerilmez.
	var blocked := 0
	for mid in db.module_order:
		if sim.quick_block(mid) != Sim.PlaceError.OK:
			blocked += 1
			check(sim.quick_spot(mid).is_empty(), "%s kurulamazken yer onerildi" % mid)
	gte(blocked, 1, "kurulamayan tip yok: deneme bir sey olcmuyor")
	stage_done("izgara")


## Buyume payinin dolaysiz tanimi: basincli govdeden bos ve kapali olmayan
## hucreler uzerinden en cok GROWTH_DEPTH adimda varilan hucre sayisi.
func _growth_ref(sim: Sim, skip: Vector2i, extra: Array) -> int:
	var rects: Array = sim.build_zones()
	rects.append_array(sim.footprints())
	rects.append_array(sim.port_areas())
	rects.append_array(extra)
	var seen := {}
	var layer: Array[Vector2i] = []
	for m in sim.modules:
		if sim.content.get_module(m.def_id).pressurized:
			layer.append_array(sim.module_cells(m))
	var n := 0
	for depth in Sim.GROWTH_DEPTH:
		var next: Array[Vector2i] = []
		for c in layer:
			for dir in Fixed.DIRS:
				var nc := Vector2i(c.x + Fixed.dir_delta_x(dir), c.y + Fixed.dir_delta_y(dir))
				if seen.has(nc) or sim.module_at(nc.x, nc.y) != null:
					continue
				seen[nc] = true
				var closed := nc == skip
				for r in rects:
					if Sim._rect_has(r, nc.x, nc.y):
						closed = true
				if not closed:
					next.append(nc)
		n += next.size()
		layer = next
	return n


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


## Konabilir hucreler art arda sorulunca (Sim.placeable_next) yalniz yeni
## modulun cevresi yeniden denetlenir. Her adimda, bastan hesaplananla AYNI
## hucre kumesi cikmali: Safak'ta buyuyen us (liman, kizak, cok hucreli boylar,
## omurgali yerlestirme) ve asteroit (kok basincsiz: ilk basincli modul kurali
## her yerde degistirir; kazi sahasi).
func _test_next(db: ContentDb) -> void:
	# karsilastirma, artimli yoldan gelen, degisen yanit, araya adim girmis donus, kurulabilir tipte karsilastirma
	var counts := [0, 0, 0, 0, 0]
	var sim := Sim.new(db)
	_next_run(db, sim, SEQ_A + SEQ_B + SEQ_C, "Safak", counts)
	var w := Sim.new(db)
	var sh := Sim.Ship.new()
	sh.id = w._next_ship_id
	w._next_ship_id += 1
	sh.design = db.get_variant("core_ship", "mk1").design.duplicate(true)
	sh.def_id = w.ship_def(sh).id
	sh.target = db.nea_targets()[0].id
	w.ships.append(sh)
	w._found_outpost(sh)
	if not w.outposts.is_empty():
		_next_hull(db, w.outposts[0])
		_next_run(db, w.outposts[0], ["regolith_digger", "regolith_silo", "solar", "truss", "shelter", "radiator",
			"warehouse", "habitat", "regolith_digger", "warehouse_2", "battery", "refinery", "tank_water_3"], "asteroit", counts)
	_next_far(db)
	gte(counts[0], 600, "artimli hucre karsilastirmasi az")
	# Burada kurulamayan tipin (Safak'ta rafineri, madende fabrika) hucresi hic
	# yoktur: artimli yol ona sorulmaz, oran kurulabilir tipler uzerindendir.
	gte(counts[4], 500, "kurulabilir tipte artimli karsilastirma az")
	gte(counts[1] * 10, counts[4] * 9, "artimli yol cogu adimda kullanilmadi (%d / %d)" % [counts[1], counts[4]])
	gte(counts[2], 200, "yerlestirmeler konabilir hucreleri degistirmedi: deneme bir sey olcmuyor")
	gte(counts[3], 150, "tipe donus (arada birkac modul eklenmis) az denendi")
	stage_done("artimli_hucreler")


func _next_run(db: ContentDb, st: Sim, seq: Array, where: String, counts: Array) -> void:
	# Her adimda donen bir pencere + alanli tipler hep (etki alani en genis olanlar).
	var always: Array[String] = ["ship_port", "slipway", "habitat", "warehouse_4", "radiator_2", "lab_bio",
		"regolith_digger", "shelter"]
	# Uc adimda bir sorulanlar: oyuncu baska tipler kurup bu tipe geri doner
	# (tasarim ekrani yaniti tip basina saklar). Arada birkac modul eklenmistir.
	var spaced: Array[String] = ["warehouse", "truss", "solar", "habitat_2", "warehouse_2", "tank_water",
		"radiator", "battery", "regolith_silo"]
	var states := {}
	var step := 0
	for mid: String in seq:
		step += 1
		var tools: Array[String] = always.duplicate()
		for i in 6:
			var t: String = db.module_order[(step * 6 + i) % db.module_order.size()]
			if not tools.has(t):
				tools.append(t)
		if step % 3 == 0:
			for t in spaced:
				if not tools.has(t):
					tools.append(t)
		# Onceki durum: bu adimin araclari icin taze yanit (onceki adimdan kalan
		# varsa o da artimli gelmis olabilir: zincirleme de denenir). Saklanan
		# yanit eskiyse (arada adimlar gecti) sonuc yine bastan hesaplananla ayni olmali.
		for t in tools:
			var old: Dictionary = states.get(t, {})
			states[t] = st.placeable_next(old, t)
			if old.is_empty() or (old["sig"] as Array).size() == (states[t]["sig"] as Array).size():
				continue
			if bool(states[t]["grown"]):
				counts[3] += 1
			if _cell_set(states[t]["cells"]) != _cell_set(st.placeable_cells(t)):
				check(false, "%s adim %d: %s tipine donuste hucreler farkli (%d modul eklenmisti)" % [
					where, step, t, ((states[t]["sig"] as Array).size() - (old["sig"] as Array).size()) / Sim.SIG_N])
		if st.quick_block(mid) != Sim.PlaceError.OK or not _build(st, mid):
			continue
		for t in tools:
			var before: Dictionary = states[t]
			var n0 := st.modules.size()
			var grown: Dictionary = st.placeable_next(before, t)
			var full := st.placeable_cells(t)
			counts[0] += 1
			if _cell_set(grown["cells"]) != _cell_set(full):
				check(false, "%s adim %d (%s kuruldu): %s icin artimli hucreler farkli\n   artimli: %s\n   bastan:  %s" % [
					where, step, mid, t, _cell_set(grown["cells"]), _cell_set(full)])
			if bool(grown["ok"]):
				counts[4] += 1
			if bool(before["ok"]) and bool(grown["ok"]):
				counts[1] += 1
			if _cell_set(before["cells"]) != _cell_set(full):
				counts[2] += 1
			eq(st.modules.size(), n0, "placeable_next modul listesini degistirdi")
			states[t] = grown
	# Sokum: ozet artik eskisinin devami degil, bastan hesaplanir.
	var last: Sim.StationModule = st.modules[st.modules.size() - 1]
	if st.can_remove(last.id):
		var t := "warehouse"
		var before: Dictionary = st.placeable_next({}, t)
		check(st.world().apply_action({ "type": "remove", "module": last.id, "station": st.station_id }), "%s: son modul sokulemedi" % where)
		eq(_cell_set(st.placeable_next(before, t)["cells"]), _cell_set(st.placeable_cells(t)), "%s: sokumden sonra hucreler farkli" % where)


## Uzak etkiler: yeni modul, kendinden uzaktaki hucrenin yanitini degistirir.
## Kendiliginden buyuyen kucuk uste bunlar olusmaz; burada bilerek kurulur.
## Her sahnede once "uzaktaki hucrenin yaniti gercekten degisti" denetlenir
## (yoksa sahne bir sey olcmez), sonra artimli yanit bastan hesapla karsilastirilir.
func _next_far(db: ContentDb) -> void:
	var st := Sim.new(db)
	# Ussun dogusuna uzun bir omurga kolu (bos alana cikmak icin), ucunda iki
	# yana dogru birer sutun: kizak bolgesinin kenarina degen hucreler.
	var tip := Vector2i(-(1 << 20), 0)
	for m in st.modules:
		for mc in st.module_cells(m):
			if mc.x > tip.x:
				tip = mc
	var ok := true
	for i in 18:
		ok = ok and _place(st, Vector2i(tip.x + 1 + i, tip.y), "truss")
	check(ok, "uzak etki sahnesi: omurga kolu kurulamadi")
	var y0 := tip.y
	var xs := tip.x + 8                 # kizagin baglanacagi kol hucresi
	for i in 10:
		ok = ok and _place(st, Vector2i(xs + 5, y0 - 1 - i), "truss")    # kuzey sutunu
		ok = ok and _place(st, Vector2i(xs + 5, y0 + 1 + i), "truss")    # guney sutunu
	check(ok, "uzak etki sahnesi: sutunlar kurulamadi")

	# 1) Aracin kendi uzun alani: kizak (xs, y0+1)'e konabiliyor; bolgesinin
	#    ucuna (9 hucre otede) omurga konunca konamaz.
	var slip := Vector2i(xs, y0 + 1)
	var far1 := Vector2i(xs + 4, y0 + 10)
	_far_step(st, ["slipway", "truss", "warehouse", "warehouse_2"], far1, "truss",
		"slipway", slip, true, "kizak araci, bolgesinin ucuna omurga")

	# 2) Yeni modulun uzun alani: kizak (xs, y0-1)'e konunca bolgesinin ucundaki
	#    (sutuna bitisik) hucreye artik hicbir sey konamaz.
	var far2 := Vector2i(xs + 4, y0 - 10)
	_far_step(st, ["truss", "warehouse", "solar", "slipway", "warehouse_3"], Vector2i(xs, y0 - 1), "slipway",
		"truss", far2, true, "yeni kizagin bolgesi")

	# 3) Bos yan kurali: iticinin son bos yani kapatilamaz. Itici kolun ucunda
	#    (uc bos yan); dogusuna omurga (iki bos yan); kuzeyine omurga konunca
	#    (bir bos yan) guneyindeki hucre iki hucre oteden kapanir.
	var th := Vector2i(tip.x + 19, y0)
	check(_place(st, th, "thruster"), "uzak etki sahnesi: itici kurulamadi")
	check(_place(st, Vector2i(th.x + 1, th.y), "truss"), "uzak etki sahnesi: iticinin dogusuna omurga konamadi")
	_far_step(st, ["truss", "warehouse", "battery", "warehouse_2"], Vector2i(th.x, th.y - 1), "truss",
		"warehouse", Vector2i(th.x, th.y + 1), true, "iticinin son bos yani")

	# 3b) Ayni kural, cok hucreli iticide: bos yanlar capa hucresinden sayilir
	#     ama komsuluk alanin her hucresinden. Itici kuzey sutununun dogusunda
	#     (capasi sutundan iki hucre otede, alani kuzeybatiya uzar); capanin
	#     guneyine omurga konunca alanin UZAK kosesine bitisik hucre uc hucre
	#     oteden kapanir (etki alani payi bunun icin: PLACE_REACH_EXTRA).
	var cx := xs + 5
	var big := Vector2i(cx + 2, y0 - 5)
	check(_place(st, big, "thruster_2"), "uzak etki sahnesi: buyuk itici kurulamadi")
	var bm := st.module_at(cx + 1, y0 - 6)
	check(bm != null and bm.def_id == "thruster_2", "uzak etki sahnesi: buyuk iticinin alani beklenen yonde degil")
	eq(st.free_ports(st.module_at(big.x, big.y).id).size(), 2, "uzak etki sahnesi: buyuk iticinin iki bos yani olmali")
	var corner := Vector2i(cx + 1, y0 - 7)
	var south := Vector2i(big.x, big.y + 1)
	gte(maxi(absi(corner.x - south.x), absi(corner.y - south.y)), 3, "uzak etki sahnesi: buyuk iticide izlenen hucre yeterince uzak degil")
	_far_step(st, ["truss", "warehouse", "battery", "warehouse_2"], south, "truss",
		"warehouse", corner, true, "buyuk iticinin son bos yani")

	# 4) On kosul: romorkor montaj tezgahi olmadan hicbir yere konamaz (yanit
	#    bos). Tezgah kurulunca yanit her yerde degisir: bos yanittan buyutulmez.
	var tug0: Dictionary = st.placeable_next({}, "tug")
	eq(st.quick_block("tug"), Sim.PlaceError.REQUIRES, "romorkor tezgahsiz engellenmiyor: sahne on kosulu olcmuyor")
	check((tug0["cells"] as Array).is_empty(), "on kosulu saglanmayan tipe hucre cikti")
	check(_build(st, "assembler"), "montaj tezgahi kurulamadi")
	var tug1: Dictionary = st.placeable_next(tug0, "tug")
	gte((tug1["cells"] as Array).size(), 10, "tezgahtan sonra romorkore yer cikmadi")
	eq(_cell_set(tug1["cells"]), _cell_set(st.placeable_cells("tug")), "on kosul saglaninca artimli hucreler farkli")

	# 5) Arac degisince onceki aracin yaniti kullanilmaz.
	var wh: Dictionary = st.placeable_next({}, "warehouse")
	check(_cell_set(wh["cells"]) != _cell_set(st.placeable_cells("habitat")), "ambar ile yasam modulunun hucreleri ayni: sahne araci olcmuyor")
	eq(_cell_set(st.placeable_next(wh, "habitat")["cells"]), _cell_set(st.placeable_cells("habitat")), "arac degisince onceki aracin hucreleri kullanildi")


## Ilk basincli modul: asteroitte kok basincsizdir, basincli tip o ana dek her
## yere baglanir; ilki konunca yalniz ona bitisebilir. Yanit usun OBUR ucunda da
## degisir (hicbir alan oraya uzanmaz): uzun bir kolun ucundaki hucre izlenir.
func _next_hull(db: ContentDb, o: Sim) -> void:
	# Kurulusta gelen basincli moduller sokulur (uctan baslayarak): geriye
	# basincsiz bir us kalir, sahne ILK basincli modulu olcer.
	for _i in 8:
		for m: Sim.StationModule in o.modules.duplicate():
			if db.get_module(m.def_id).pressurized and o.can_remove(m.id):
				o.world().apply_action({ "type": "remove", "module": m.id, "station": o.station_id })
	var hull := ""
	for mid: String in db.module_order:
		var d := db.get_module(mid)
		if d.pressurized and not d.multicell and o.quick_block(mid) == Sim.PlaceError.OK:
			hull = mid
			break
	check(hull != "", "asteroitte kurulabilir basincli tip yok")
	for m in o.modules:
		check(not db.get_module(m.def_id).pressurized, "asteroitte basincli modul zaten var: sahne ilk modulu olcmuyor")
	if hull == "":
		return
	# Kolun ucu: guneye dogru 14 omurga (ya da kurulabildigi kadar).
	var tip := Vector2i(0, -(1 << 20))
	var top := Vector2i(0, 1 << 20)
	for m in o.modules:
		for mc in o.module_cells(m):
			if mc.y > tip.y:
				tip = mc
			if mc.y < top.y:
				top = mc
	var n := 0
	for _i in 14:
		if not _place(o, Vector2i(tip.x, tip.y + 1), "truss"):
			break
		tip.y += 1
		n += 1
	gte(n, 12, "asteroitte uzun kol kurulamadi")
	# Ilk basincli modul usun kuzey ucuna; izlenen hucre kolun guney ucunun otesi.
	var at := Vector2i(top.x, top.y - 1)
	if not o.can_place(at.x, at.y, hull):
		for c in _edge(o):
			if c.y <= top.y and o.can_place(c.x, c.y, hull):
				at = c
				break
	_far_step(o, [hull, "truss", "warehouse", "solar"], at, hull, hull, Vector2i(tip.x, tip.y + 1), true, "asteroitte ilk basincli modul")


## tools icin onceki yanit alinir, (at, mid) kurulur, artimli yanit bastan
## hesapla karsilastirilir. watch_tool'un watch hucresindeki yaniti kurulumdan
## once evet, sonra hayir olmali (was = true) ve hucre kurulan yerden en az iki
## hucre uzakta olmali: sahne uzak etkiyi gercekten olcuyor.
func _far_step(st: Sim, tools: Array, at: Vector2i, mid: String, watch_tool: String, watch: Vector2i,
		was: bool, where: String) -> void:
	if not tools.has(watch_tool):
		tools.append(watch_tool)
	var before := {}
	for t: String in tools:
		before[t] = st.placeable_next({}, t)
	eq((before[watch_tool]["cells"] as Array).has(watch), was, "%s: izlenen hucre kurulumdan once beklenen durumda degil" % where)
	check(_place(st, at, mid), "%s: %s kurulamadi" % [where, mid])
	gte(maxi(absi(watch.x - at.x), absi(watch.y - at.y)), 2, "%s: izlenen hucre uzak degil" % where)
	eq(st.placeable_cells(watch_tool).has(watch), not was, "%s: izlenen hucrenin yaniti degismedi" % where)
	for t: String in tools:
		var grown: Dictionary = st.placeable_next(before[t], t)
		eq(_cell_set(grown["cells"]), _cell_set(st.placeable_cells(t)), "%s: %s icin artimli hucreler farkli" % [where, t])


func _cell_set(cells: Array) -> String:
	var keys: Array = []
	for c: Vector2i in cells:
		keys.append(c.y * 100000 + c.x)
	keys.sort()
	return str(keys)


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
