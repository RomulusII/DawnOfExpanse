extends TestCase
## Ussu yeniden duzenleme (docs/08 §9, 2026-12-29).
##
## Plan (core/rearrange.gd) kok disindaki modulleri otomatik yerlestirmenin
## sectigi yerlere sirayla koyar; Sim'in "rearrange" eylemi plani uygular ve
## kurallari yeniden denetler. Tasima bedelsiz ve anliktir: modul kimligi,
## durumu ve yapi taslari degismez; gemi limaniyla birlikte gider.


func expected_stages() -> Array[String]:
	return ["plan", "ikinci_kez", "daginik", "bolge", "kucukler", "durum", "gemi", "bilim", "gecersiz", "asteroit", "kilitli", "cikmayan"]


func run() -> void:
	var db := ContentLoader.new().load_all()
	var open := _open_db()
	_test_plan(open)
	_test_again(open)
	_test_sprawl(open)
	_test_zones(open)
	_test_small(open)
	_test_states(open)
	_test_ship(open)
	_test_science(open)
	_test_invalid(open)
	_test_outpost(open)
	_test_locked(db)
	_test_stuck()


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


const SEQS := [
	["truss", "warehouse", "solar", "radiator", "habitat", "battery", "tank_water", "rd_core",
		"lab_bio", "lab_fluids", "electrolyzer", "tank_gas", "thruster", "docking", "robot_station", "ship_port",
		"warehouse_2", "habitat_2", "radiator_2", "solar_2", "lab_power", "exposure_platform", "warehouse",
		"battery", "solar", "habitat", "lab_materials", "tank_water_2", "warehouse_2", "radiator", "truss",
		"lab_propulsion", "habitat_2", "battery_2", "tank_gas", "warehouse", "solar_2", "observatory", "slipway"],
	["warehouse_3", "radiator_3", "rd_core_2", "tank_gas_3", "warehouse_4", "robot_station_2", "electrolyzer_2",
		"habitat", "solar", "radiator", "truss", "carbon_silo", "composite_shop", "metal_refinery", "lab_power",
		"lab_propulsion", "habitat_2", "warehouse_2", "solar_2", "battery_3", "tank_water_4", "habitat_3",
		"warehouse", "lab_bio", "observatory", "habitat", "warehouse_3", "radiator_2", "battery_2", "habitat_2",
		"exposure_platform", "solar_2", "tank_gas", "warehouse_2", "lab_fluids", "habitat", "docking", "ship_port"],
]


## Otomatik yerlestirmeyle kurulmus, hepsi KURULU bir us.
func _world(db: ContentDb, seq: Array) -> Sim:
	var sim := Sim.new(db)
	var n := 0
	for mid: String in seq:
		if sim.apply_action({ "type": "quick_build", "module": mid }):
			n += 1
	gte(n, 25, "deneme ussunde kurulan modul az")
	for m in sim.modules:
		if not m.is_built():
			m.state = Sim.ModuleState.IDLE
			m.staged = {}
			sim._mark_built(m.def_id)
	sim._recalc_station()
	return sim


func _built(sim: Sim, mid: String, x: int, y: int) -> Sim.StationModule:
	check(sim.module_at(x, y) == null, "deneme kurulumu: (%d,%d) dolu" % [x, y])
	sim._spawn_built(mid, x, y)
	return sim.modules[sim.modules.size() - 1]


## Plani sonuna kadar cikarir.
func _plan(st: Sim) -> Rearrange:
	var r := Rearrange.begin(st)
	var guard := 0
	while r.step():
		guard += 1
		if guard > 5000:
			check(false, "plan bitmedi")
			break
	return r


func _apply(st: Sim, steps: Array) -> bool:
	return st.world().apply_action({ "type": "rearrange", "steps": steps, "station": st.station_id })


## Us tek parca, basincli govde tek parca, her bilim platformu govdeye bitisik.
func _sound(sim: Sim) -> String:
	if not sim._stays_connected_without(null, false):
		return "us bolundu"
	if not sim._stays_connected_without(null, true):
		return "basincli govde bolundu"
	for m: Sim.StationModule in sim.modules:
		if sim._needs_hull(m) and not sim._has_hull_neighbor(m, null):
			return "%s govdeden koptu" % m.def_id
	return ""


## Izgara modullerle tutarli mi (her hucre sahibinde, fazlasi yok)?
func _grid_ok(sim: Sim) -> bool:
	var want := {}
	for m in sim.modules:
		for c in sim.module_cells(m):
			if want.has(sim._key(c.x, c.y)):
				return false           # iki modul ayni hucrede
			want[sim._key(c.x, c.y)] = m.id
	return want == sim._grid


## Ustekı yapi taslari: depo + modullere odenmis ya da tasinmis olanlar.
func _worth(sim: Sim) -> Dictionary:
	var out := {}
	for rid in sim.content.block_order:
		out[rid] = int(sim.store.get(rid, 0))
	for m: Sim.StationModule in sim.modules:
		var held: Dictionary = sim.content.get_module(m.def_id).cost if m.is_paid() else m.staged
		for rid in held.keys():
			out[rid] = int(out.get(rid, 0)) + int(held[rid])
	return out


## Modullerin kimlik -> [tip, durum, ilerleme] ozeti (dolgu parcalar haric).
func _roster(sim: Sim) -> Dictionary:
	var out := {}
	for m in sim.modules:
		if not sim.content.get_module(m.def_id).filler:
			out[m.id] = [m.def_id, m.state, m.build_progress, m.enabled, m.staged.duplicate()]
	return out


func _order(sim: Sim) -> Array:
	var out: Array = []
	for m in sim.modules:
		out.append(m.id)
	return out


## Kutunun alani (butun hucreler).
func _area(sim: Sim) -> int:
	var x0 := 1 << 30
	var x1 := -(1 << 30)
	var y0 := 1 << 30
	var y1 := -(1 << 30)
	for m in sim.modules:
		for c in sim.module_cells(m):
			x0 = mini(x0, c.x)
			x1 = maxi(x1, c.x)
			y0 = mini(y0, c.y)
			y1 = maxi(y1, c.y)
	return (x1 - x0 + 1) * (y1 - y0 + 1)


func _sig(sim: Sim) -> int:
	var d := sim.to_dict()
	var grid: Dictionary = d["_grid"]
	d.erase("_grid")
	var keys: Array = grid.keys()
	keys.sort()
	var cells: Array = []
	for k in keys:
		cells.append([k, grid[k]])
	return [d, cells].hash()


## Iki bolgeye (docs/08 §10) uymayan moduller: kokun sutunu ve batisi basincli
## govdenin, dogusu basincsiz modullerin; bilim platformlari iki yanda da olur.
func _zone_bad(sim: Sim) -> Array:
	var out: Array = []
	var rx := sim._root_cell().x
	for m in sim.modules:
		var d := sim.content.get_module(m.def_id)
		if d.is_root or (not d.pressurized and not d.rd_addon.is_empty()):
			continue
		for c in sim.module_cells(m):
			if d.pressurized != (c.x <= rx):
				out.append("%s (%d,%d)" % [m.def_id, m.x, m.y])
				break
	return out


func _test_plan(db: ContentDb) -> void:
	for seq: Array in SEQS:
		var sim := _world(db, seq)
		eq(_zone_bad(sim), [], "otomatik kurulan us iki bolgeye uymuyor")
		sim.store["struct"] = 0            # iade depoya sigsin, sayim tam olsun
		var sig := _sig(sim)
		var roster := _roster(sim)
		var worth := _worth(sim)
		var order := _order(sim)
		var root := sim.get_module(sim._root_id())
		var root_at := Vector2i(root.x, root.y)
		var r := _plan(sim)
		eq(r.failed, "", "plan cikmadi")
		eq(r.done, true, "plan bitmis sayilmiyor")
		eq(r.placed(), r.total, "plan bitti ama ilerleme tam degil")
		gte(r.total, 25, "plandaki modul sayisi az")
		eq(_sig(sim), sig, "plan cikarmak gercek kosuyu degistirdi")
		# Ayni usten ayni plan (deterministik).
		eq(_plan(sim).steps, r.steps, "ayni us iki kez planlaninca plan degisti")
		# Plan boyunca acik tutulan arama oturumu sonucu degistirmez.
		var plain := Rearrange.begin(sim, false)
		while plain.step():
			pass
		eq(plain.steps, r.steps, "acik arama oturumu plani degistirdi")
		var next0: int = sim._next_id
		var fresh := 0
		for s: Array in r.steps:
			if int(s[0]) == 0:
				fresh += 1
		check(_apply(sim, r.steps), "plan uygulanamadi")
		eq(_sound(sim), "", "yeniden duzenlenen us saglam degil")
		eq(_zone_bad(sim), [], "yeniden duzenlenen us iki bolgeye uymuyor")
		check(_grid_ok(sim), "izgara modullerle tutarsiz")
		eq(_roster(sim), roster, "modullerin kimligi / durumu degisti")
		eq(_worth(sim), worth, "yapi tasi korunmadi")
		eq(sim._next_id, next0 + fresh, "kimlik sayaci yeni omurga sayisindan fazla ilerledi")
		eq(sim.planned_count(), fresh, "tasari sayisi yeni omurga sayisi degil")
		var root2 := sim.get_module(sim._root_id())
		eq(Vector2i(root2.x, root2.y), root_at, "kok yerinden oynadi")
		# Liste sirasi: kalan eski moduller eski sirasinda, yeni omurgalar sonda.
		var kept: Array = []
		for id: int in order:
			if sim.get_module(id) != null:
				kept.append(id)
		eq(_order(sim).slice(0, kept.size()), kept, "modul listesinin sirasi degisti")
		for id: int in _order(sim).slice(kept.size()):
			gte(id, next0, "listenin sonunda yeni omurga disinda modul var")
		# Tip sayimlari modullerle tutarli.
		var counts := {}
		for m in sim.modules:
			counts[m.def_id] = int(counts.get(m.def_id, 0)) + 1
		for mid: String in counts.keys():
			eq(sim.instance_count(mid), int(counts[mid]), "%s sayimi" % mid)
		eq(sim.instance_count("corridor"), 0, "koridor sayimi")
		# Plandaki yerler uygulanan yerlerdir.
		for s: Array in r.steps:
			if int(s[0]) != 0:
				var m := sim.get_module(int(s[0]))
				eq(Vector2i(m.x, m.y), Vector2i(int(s[1]), int(s[2])), "modul plandaki yerinde degil")
		# Kayit: yuklenen us ayni.
		eq(_sig(Sim.from_dict(db, sim.to_dict())), _sig(sim), "yeniden duzenlenen us kayittan ayni donmedi")
	stage_done("plan")


## Duzenlenmis us ikinci kez duzenlenince hicbir sey degismez.
func _test_again(db: ContentDb) -> void:
	for seq: Array in SEQS:
		var sim := _world(db, seq)
		var r := _plan(sim)
		check(_apply(sim, r.steps), "ilk duzenleme uygulanamadi")
		var r2 := _plan(sim)
		eq(r2.failed, "", "ikinci plan cikmadi")
		eq(r2.moved, 0, "duzenli us ikinci kez duzenlenince modul kaydi")
		eq(r2.changes(), false, "duzenli us icin plan 'degisiklik var' diyor")
		var sig := _sig(sim)
		check(_apply(sim, r2.steps), "ikinci plan uygulanamadi")
		eq(_sig(sim), sig, "degisiklik getirmeyen plan durumu degistirdi")
		# Hicbir sey kaymasa da fazladan bir omurga varsa plan onu soker.
		var edge: Vector2i = sim.placeable_cells("truss")[0]
		var extra := _built(sim, "truss", edge.x, edge.y)
		var r3 := _plan(sim)
		eq(r3.moved, 0, "fazladan omurga eklenince modul kaydi")
		check(r3.changes(), "sokulecek omurga varken plan 'degisiklik yok' diyor")
		check(_apply(sim, r3.steps), "fazla omurgayi soken plan uygulanamadi")
		check(sim.get_module(extra.id) == null, "fazladan omurga sokulmedi")
		eq(_sig(sim) != sig, true, "deneme: iade depoya yansimali")
	# Omurgalarin kimligi bosuna yer degistirmez: duzenli uste iki omurganin
	# yeri takas edilirse (yerlesim ayni) plan hicbir sey kaydirmaz.
	var sw := _world(db, SEQS[0])
	check(_apply(sw, _plan(sw).steps), "takas denemesi: ilk duzenleme uygulanamadi")
	var trusses: Array = sw.modules.filter(func(m: Sim.StationModule) -> bool: return m.def_id == "truss")
	gte(trusses.size(), 2, "takas denemesi: duzenli uste en az iki omurga olmali")
	if trusses.size() >= 2:
		var a: Sim.StationModule = trusses[0]
		var b: Sim.StationModule = trusses[trusses.size() - 1]
		var ax := a.x
		var ay := a.y
		a.x = b.x
		a.y = b.y
		b.x = ax
		b.y = ay
		sw._rebuild_grid()
		var r4 := _plan(sw)
		eq(r4.failed, "", "takas denemesi: plan cikmadi")
		eq(r4.moved, 0, "yerinde duran omurgalar kimlik sirasina gore yer degistirdi")
		eq(r4.changes(), false, "takas denemesi: plan 'degisiklik var' diyor")
	stage_done("ikinci_kez")


## Uzun omurga zincirlerinin ucuna dizilmis us toplanir: kutu kuculur, gereksiz
## omurgalar ve koridorlar sokulur, bedelleri iade edilir.
func _sprawl(db: ContentDb) -> Sim:
	var sim := Sim.new(db)
	for i in range(1, 13):
		_built(sim, "truss", i, 0)
		_built(sim, "truss", -i, 0)
	_built(sim, "warehouse", 13, 0)
	_built(sim, "warehouse", 13, 1)
	_built(sim, "solar", -13, 0)
	_built(sim, "solar", -13, 1)
	_built(sim, "corridor", 0, 1)
	_built(sim, "corridor", 0, 2)
	_built(sim, "habitat", 0, 3)
	_built(sim, "tank_water", 12, 1)
	_built(sim, "radiator", -12, 1)
	sim.store["struct"] = 0
	sim._recalc_station()
	return sim


func _test_sprawl(db: ContentDb) -> void:
	var sim := _sprawl(db)
	# Kimligi en kucuk alti omurga henuz TASARI: kurulu olanlar once kullanilir.
	var draft := 0
	for m in sim.modules:
		if m.def_id == "truss" and draft < 6:
			m.state = Sim.ModuleState.PLANNED
			draft += 1
	var area := _area(sim)
	var worth := _worth(sim)
	var truss0: int = sim.instance_count("truss") - draft
	var struct0: int = sim.amount_of("struct")
	gte(_zone_bad(sim).size(), 10, "deneme: daginik uste bolge disi modul az")
	var r := _plan(sim)
	eq(r.failed, "", "daginik us icin plan cikmadi")
	check(r.changes(), "daginik us icin plan 'degisiklik yok' diyor")
	gte(r.moved, 5, "daginik uste kayan modul az")
	check(_apply(sim, r.steps), "daginik us duzenlenemedi")
	eq(_sound(sim), "", "daginik us: yapi")
	lte(_area(sim) * 4, area, "us toplanmadi (kutu %d -> %d hucre)" % [area, _area(sim)])
	eq(sim.instance_count("corridor"), 0, "gereksiz koridorlar sokulmedi")
	lte(sim.instance_count("truss"), 4, "gereksiz omurgalar sokulmedi")
	eq(sim.planned_count(), 0, "eldeki omurgalar yeterken yenisi istendi")
	gte(sim.amount_of("struct"), struct0 + (truss0 - sim.instance_count("truss")) * int(db.get_module("truss").cost["struct"]),
		"sokulen omurgalarin bedeli iade edilmedi")
	eq(_worth(sim), worth, "daginik us: yapi tasi korunmadi")
	eq(_zone_bad(sim), [], "daginik us: duzenlenince iki bolgeye uymuyor")
	stage_done("daginik")


## Iki bolge (docs/08 §10): govde dogu yanda, sanayi bati yanda kurulmus TERS
## bir us duzenlenince yer degistirirler; govdenin bati yani acik kalir.
func _test_zones(db: ContentDb) -> void:
	var sim := Sim.new(db)
	# Bolgelerin bicimi: kokun sutunu govde tarafinda, ucu acik.
	var res := sim.hull_reserve()
	var root := sim._root_cell()
	check(Sim._rect_has(res, root.x, root.y - 500) and Sim._rect_has(res, root.x - 500, root.y + 500),
		"govde tarafi kokun sutununu ve batisini kapsamiyor")
	check(not Sim._rect_has(res, root.x + 1, root.y), "govde tarafi kokun dogusuna tasiyor")
	var work := Sim.work_side(res)
	check(Sim._rect_has(work, root.x + 1, root.y - 500) and Sim._rect_has(work, root.x + 500, root.y + 500),
		"basincsiz taraf kokun dogusunu kapsamiyor")
	check(not Sim._rect_has(work, root.x, root.y + 3), "basincsiz taraf kokun sutununa tasiyor")
	check(Sim.work_side({}).is_empty(), "bolgesiz uste basincsiz taraf uretildi")
	# Istisna: bilim platformu basincsizdir ama govde tarafina, cekirdegin
	# yanina kurulur.
	var lab := Sim.new(db)
	_built(lab, "habitat", -1, 0)
	var core := _built(lab, "rd_core", -2, 0)
	lab._recalc_station()
	check(lab.apply_action({ "type": "quick_build", "module": "exposure_platform" }), "bilim platformu kurulamadi")
	var plat: Sim.StationModule = lab.modules[lab.modules.size() - 1]
	eq(plat.def_id, "exposure_platform", "deneme: son modul platform degil")
	check(lab.neighbors_of(plat.x, plat.y).has(core.id) and plat.x <= 0,
		"bilim platformu cekirdegin yanina (govde tarafina) kurulmadi: (%d,%d)" % [plat.x, plat.y])
	# Ters us: basincli moduller doguda, basincsizlar batida.
	for x in range(1, 6):
		_built(sim, "habitat", x, 0)
	_built(sim, "rd_core", 3, 1)
	_built(sim, "lab_bio", 4, 1)
	_built(sim, "exposure_platform", 3, 2)
	_built(sim, "truss", -1, 0)
	for x in range(2, 7):
		_built(sim, "warehouse", -x, 0)
	_built(sim, "truss", -3, 1)
	_built(sim, "solar", -3, 2)
	_built(sim, "radiator", -4, 1)
	_built(sim, "ship_port", -7, 0)
	sim._recalc_station()
	eq(_sound(sim), "", "deneme: ters us basta saglam degil")
	gte(_zone_bad(sim).size(), 15, "deneme: ters uste bolge disi modul az")
	var linked := sim._science_linked().size()
	gte(linked, 2, "deneme: ters uste bagli bilim modulu az")
	var r := _plan(sim)
	eq(r.failed, "", "ters us icin plan cikmadi")
	check(_apply(sim, r.steps), "ters us duzenlenemedi")
	eq(_sound(sim), "", "ters us: yapi")
	eq(_zone_bad(sim), [], "ters us duzenlenince iki bolgeye uymuyor")
	eq(sim._science_linked().size(), linked, "ters us: bilim baglantisi")
	# Govdenin onu acik: en batidaki basincli modulun batisi bos, oraya yenisi
	# konabilir; otomatik yerlestirme de yeni yasam birimini govde tarafina koyar.
	var west: Sim.StationModule = null
	for m in sim.modules:
		if db.get_module(m.def_id).pressurized and (west == null or m.x < west.x):
			west = m
	check(sim.can_place(west.x - 1, west.y, "habitat"), "govdenin bati ucu kapali")
	for i in 6:
		check(sim.apply_action({ "type": "quick_build", "module": "habitat" }), "yasam birimi kurulamadi")
		check(sim.apply_action({ "type": "quick_build", "module": "warehouse" }), "ambar kurulamadi")
	eq(_zone_bad(sim), [], "duzenli uste otomatik kurulum iki bolgeye uymuyor")
	stage_done("bolge")


## Insaati bitmemis moduller de tasinir, durumlari kalir; kurulular once
## yerlesir (kurulu govde yarim modullere dayanmaz).
## Kurulu sayar (deneme): modulu aninda kurar.
func _finish(sim: Sim, m: Sim.StationModule) -> void:
	m.state = Sim.ModuleState.IDLE
	m.staged = {}
	sim._mark_built(m.def_id)
	sim._recalc_station()


func _plan_drop(st: Sim) -> Rearrange:
	var r := Rearrange.begin(st, true, true)
	var guard := 0
	while r.step():
		guard += 1
		if guard > 5000:
			check(false, "plan bitmedi")
			break
	return r


func _apply_drop(st: Sim, steps: Array) -> bool:
	return st.world().apply_action({ "type": "rearrange", "steps": steps, "station": st.station_id, "drop_small": true })


## Bu modulun ayni turden daha buyuk KURULU bir kardesi var mi?
func _has_bigger(sim: Sim, m: Sim.StationModule) -> bool:
	var d := sim.content.get_module(m.def_id)
	for o in sim.modules:
		var od := sim.content.get_module(o.def_id)
		if o != m and o.is_built() and od.base_id() == d.base_id() and od.tier > d.tier:
			return true
	return false


## "Kucuk modulleri sok" (Akin, 2026-12-29; docs/08 §9): ayni turun daha buyuk
## boyu kurulu olan moduller plana girmez; uygulanirken sokulur, bedelleri iade
## edilir. Isaret yokken eksik plan reddedilir.
func _test_small(db: ContentDb) -> void:
	# Kural: her turun en buyuk KURULU boyu kalir.
	var s0 := Sim.new(db)
	for i in range(1, 7):
		_built(s0, "truss", i, 0)
	var e1 := _built(s0, "electrolyzer", 1, 1)
	var e2 := _built(s0, "electrolyzer", 2, 1)
	var t1 := _built(s0, "tank_gas", 3, 1)
	s0._recalc_station()
	eq(s0.droppable_small().size(), 0, "buyugu olmayan modul sokulecek sayildi")
	check(s0.apply_action({ "type": "quick_build", "module": "electrolyzer_2" }), "deneme: buyuk elektrolizor konamadi")
	var big: Sim.StationModule = s0.modules[s0.modules.size() - 1]
	eq(big.def_id, "electrolyzer_2", "deneme: son modul buyuk elektrolizor degil")
	check(not big.is_built(), "deneme: buyuk elektrolizor kurulu geldi")
	eq(s0.droppable_small().size(), 0, "buyugu kurulmadan kucukler sokulecek sayildi")
	_finish(s0, big)
	var small := s0.droppable_small()
	eq(small.size(), 2, "iki kucuk elektrolizor sokulecek sayilmadi")
	check(small.has(e1) and small.has(e2) and not small.has(t1) and not small.has(big), "sokulecekler yanlis")
	# Insaati bitmemis kucuk durur (denetcideki dugme de yalniz kuruluyu soker).
	e2.state = Sim.ModuleState.AWAITING
	eq(s0.droppable_small(), [e1] as Array[Sim.StationModule], "insaati bitmemis kucuk sokulecek sayildi")
	e2.state = Sim.ModuleState.IDLE
	# Uc basamak: Dev kurulunca Buyuk de kucuktur.
	check(s0.apply_action({ "type": "quick_build", "module": "electrolyzer_3" }), "deneme: dev elektrolizor konamadi")
	var huge: Sim.StationModule = s0.modules[s0.modules.size() - 1]
	_finish(s0, huge)
	small = s0.droppable_small()
	check(small.size() == 3 and small.has(big) and not small.has(huge), "Dev kurulunca Buyuk kucuk sayilmadi")
	# Kok ve dolgu parcalar hic sokulmez.
	for m in small:
		check(not s0._stays_put(m) and not db.get_module(m.def_id).filler, "kok ya da dolgu parca sokulecek sayildi")

	# Plan + uygulama (otomatik kurulmus us).
	var sim := _world(db, SEQS[0])
	var drop := sim.droppable_small()
	gte(drop.size(), 5, "deneme ussunde kucuk modul az")
	var drop_ids := {}
	var by_def := {}
	for m in drop:
		drop_ids[m.id] = true
		by_def[m.def_id] = int(by_def.get(m.def_id, 0)) + 1
	var movable := 0
	for m in sim.modules:
		var d := db.get_module(m.def_id)
		if d.filler or sim._stays_put(m):
			check(not drop_ids.has(m.id), "%s sokulecek sayildi" % m.def_id)
			continue
		movable += 1
		eq(drop_ids.has(m.id), m.is_built() and _has_bigger(sim, m), "%s: kucuk mu?" % m.def_id)
	var worth0 := _worth(sim)
	var roster0 := _roster(sim)
	var sig0 := _sig(sim)
	var plain := _plan(sim)
	eq(plain.dropped_n, 0, "isaretsiz plan kucukleri soktu")
	eq(plain.total, movable, "isaretsiz planda modul eksik")
	var r := _plan_drop(sim)
	eq(r.failed, "", "kucukler: plan cikmadi")
	eq(r.dropped_n, drop.size(), "sokulecek kucuk sayisi")
	eq(r.dropped, by_def, "sokulecek kucuklerin tur dokumu")
	eq(r.total, movable - drop.size(), "plana giren modul sayisi")
	check(r.changes(), "kucuk soken plan degisiklik saymadi")
	for s: Array in r.steps:
		check(not drop_ids.has(int(s[0])), "sokulecek kucuk plana girdi")
	eq(_sig(sim), sig0, "kucukler: plan gercek ussu degistirdi")
	# Isaret yokken eksik plan reddedilir, us degismez.
	check(not _apply(sim, r.steps), "isaretsiz eylem kucuklerin eksik oldugu plani kabul etti")
	eq(_sig(sim), sig0, "reddedilen plan ussu degistirdi")
	# Isaretle bile: sokulemeyecek (buyugu olmayan) bir modul eksikse reddedilir.
	var cut: Array = []
	var skipped := false
	for s: Array in r.steps:
		var sm := sim.get_module(int(s[0]))
		if not skipped and sm != null and sm.def_id == "ship_port":
			skipped = true
			continue
		cut.append(s)
	check(skipped, "deneme: planda liman yok")
	check(not _apply_drop(sim, cut), "buyugu olmayan modulun eksik oldugu plan kabul edildi")
	eq(_sig(sim), sig0, "reddedilen eksik plan ussu degistirdi")
	check(_apply_drop(sim, r.steps), "kucukler: plan uygulanamadi")
	for id: int in drop_ids.keys():
		check(sim.get_module(id) == null, "kucuk modul sokulmedi")
	var roster1 := _roster(sim)
	for id: int in roster0.keys():
		if drop_ids.has(id):
			check(not roster1.has(id), "sokulen kucuk listede")
		else:
			eq(roster1.get(id), roster0[id], "kalan modulun kimligi / durumu degisti")
	eq(roster1.size(), roster0.size() - drop.size(), "kalan modul sayisi")
	eq(_worth(sim), worth0, "kucuklerin bedeli iade edilmedi (yapi tasi korunmali)")
	eq(_sound(sim), "", "kucukler: yapi")
	check(_grid_ok(sim), "kucukler: izgara")
	eq(_zone_bad(sim), [], "kucukler: bolge")
	eq(sim.droppable_small().size(), 0, "sokumden sonra hala kucuk var")
	for def: String in by_def.keys():
		var left := 0
		for m in sim.modules:
			if m.def_id == def:
				left += 1
		eq(sim.instance_count(def), left, "%s sayimi" % def)
	# Kayittan gecer.
	var back := Sim.from_dict(db, sim.to_dict())
	eq(_sig(back), _sig(sim), "kucukler: kayit")

	# Kucuk ARGE cekirdegi ve kucuk gozlemevi de sokulur: baglantisini "yitirdi"
	# sayilmaz; kalan bilim modulleri bagli kalir.
	var sc := _world(db, SEQS[0])
	for mid: String in ["rd_core_2", "observatory_2"]:
		check(sc.apply_action({ "type": "quick_build", "module": mid }), "deneme: %s konamadi" % mid)
	for m in sc.modules:
		if not m.is_built():
			_finish(sc, m)
	sc._recalc_station()
	var linked0 := sc._science_linked()
	gte(linked0.size(), 3, "deneme: bagli bilim modulu az")
	var gone := {}
	for m in sc.droppable_small():
		gone[m.id] = m.def_id
	check(gone.values().has("rd_core") and gone.values().has("observatory"), "kucuk bilim modulleri sokulecek sayilmadi")
	var rs := _plan_drop(sc)
	eq(rs.failed, "", "bilim: plan cikmadi")
	check(_apply_drop(sc, rs.steps), "kucuk bilim modulu sokulen plan reddedildi")
	var linked1 := sc._science_linked()
	for id: int in linked0.keys():
		if gone.has(id):
			check(sc.get_module(id) == null, "kucuk bilim modulu sokulmedi")
		else:
			check(linked1.has(id), "%s ARGE baglantisini yitirdi" % sc.get_module(id).def_id)
	eq(_sound(sc), "", "bilim: yapi")

	# Asteroit ussunde de ayni kural (kazici turu).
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
		var o: Sim = w.outposts[0]
		for mid: String in ["truss", "regolith_digger", "regolith_silo", "solar", "regolith_digger_2", "solar_2", "regolith_silo"]:
			check(w.apply_action({ "type": "quick_build", "module": mid, "station": o.station_id }), "deneme: asteroitte %s konamadi" % mid)
		for m in o.modules:
			if not m.is_built():
				m.state = Sim.ModuleState.IDLE
				m.staged = {}
		o._recalc_station()
		var od := {}
		for m in o.droppable_small():
			od[m.id] = m.def_id
		eq(od.size(), 2, "asteroitte sokulecek kucuk sayisi")
		check(od.values().has("regolith_digger") and od.values().has("solar"), "asteroitte kucukler yanlis")
		var ro := _plan_drop(o)
		eq(ro.failed, "", "asteroit: kucuklu plan cikmadi")
		check(_apply_drop(o, ro.steps), "asteroit: kucuklu plan uygulanamadi")
		for id: int in od.keys():
			check(o.get_module(id) == null, "asteroitte kucuk sokulmedi")
		eq(_sound(o), "", "asteroit: yapi")
		eq(w.droppable_small().size(), 0, "asteroit duzenlemesi Safak'ta kucuk buldu")
	else:
		check(false, "deneme: asteroit ussu kurulamadi")
	stage_done("kucukler")


func _test_states(db: ContentDb) -> void:
	var sim := Sim.new(db)
	for i in range(1, 6):
		_built(sim, "truss", i, 0)
	check(sim.apply_action({ "type": "place", "x": 0, "y": 1, "module": "habitat" }), "tasari yasam konamadi")
	var planned: Sim.StationModule = sim.modules[sim.modules.size() - 1]
	check(sim.apply_action({ "type": "place", "x": 0, "y": 2, "module": "habitat" }), "bekleyen yasam konamadi")
	var waiting: Sim.StationModule = sim.modules[sim.modules.size() - 1]
	waiting.state = Sim.ModuleState.AWAITING
	waiting.staged = { "struct": 3 }
	check(sim.apply_action({ "type": "place", "x": 0, "y": 3, "module": "lab_bio" }), "insaattaki lab konamadi")
	var building: Sim.StationModule = sim.modules[sim.modules.size() - 1]
	building.state = Sim.ModuleState.BUILDING
	building.build_progress = 77
	# Kurulu modul en SON eklenir (kimligi en buyuk): sirayi kimlik degil durum belirlemeli.
	var built := _built(sim, "habitat", 6, 0)
	var worth := _worth(sim)
	var r := _plan(sim)
	eq(r.failed, "", "durum: plan cikmadi")
	# Kurulu modul plan sirasinda yarim modullerden once gelir.
	var at := {}
	for i in r.steps.size():
		at[int(r.steps[i][0])] = i
	check(int(at[built.id]) < int(at[planned.id]) and int(at[built.id]) < int(at[waiting.id])
		and int(at[built.id]) < int(at[building.id]), "kurulu modul yarim modullerden sonra yerlesti")
	check(_apply(sim, r.steps), "durum: plan uygulanamadi")
	eq(planned.state, Sim.ModuleState.PLANNED, "tasari modulun durumu degisti")
	eq(waiting.state, Sim.ModuleState.AWAITING, "bekleyen modulun durumu degisti")
	eq(waiting.staged, { "struct": 3 }, "bekleyen modulun tasinmis yapi tasi degisti")
	eq(building.state, Sim.ModuleState.BUILDING, "insaattaki modulun durumu degisti")
	eq(building.build_progress, 77, "insaat ilerlemesi degisti")
	check(built.is_built(), "kurulu modul kurulu kalmadi")
	eq(_worth(sim), worth, "durum: yapi tasi korunmadi")
	eq(_sound(sim), "", "durum: yapi")
	stage_done("durum")


## Limandaki gemi limaniyla birlikte gider (kimlikle bagli).
func _test_ship(db: ContentDb) -> void:
	var sim := Sim.new(db)
	for i in range(1, 9):
		_built(sim, "truss", i, 0)
	var port := _built(sim, "ship_port", 9, 0)
	_built(sim, "warehouse", 0, 1)
	sim._recalc_station()
	var sh := Sim.Ship.new()
	sh.id = sim._next_ship_id
	sim._next_ship_id += 1
	sh.design = db.get_variant("core_ship", "mk1").design.duplicate(true)
	sh.def_id = sim.ship_def(sh).id
	sh.at = 0
	sh.berth = port.id
	sh.state = Sim.ShipState.BERTHED
	sim.ships.append(sh)
	check(sim.ship_at_port(port.id) == sh, "deneme: gemi limanda degil")
	var r := _plan(sim)
	eq(r.failed, "", "gemi: plan cikmadi")
	check(_apply(sim, r.steps), "gemi: plan uygulanamadi")
	check(port.x != 9 or port.y != 0, "liman yerinden oynamadi")
	check(sim.ship_at_port(port.id) == sh, "gemi limanindan ayrildi")
	eq(sh.berth, port.id, "geminin limani degisti")
	eq(sh.state, Sim.ShipState.BERTHED, "gemi limandan cikti")
	# Kizaktaki gemi de kizagiyla gider; bolgenin yonu yeni yerine gore yeniden
	# belirlenir (kizak bir dogu, bir bati ucundan baslar: yeni yon ikisinde ayni).
	for side: int in [1, -1]:
		var sim2 := Sim.new(db)
		for i in range(1, 9):
			_built(sim2, "truss", i * side, 0)
		var slip := _built(sim2, "slipway", 9 * side, 0)
		slip.zone_dir = "e" if side == 1 else "w"
		sim2._recalc_station()
		var hull := Sim.Ship.new()
		hull.id = sim2._next_ship_id
		sim2._next_ship_id += 1
		hull.design = db.get_variant("core_ship", "mk1").design.duplicate(true)
		hull.def_id = sim2.ship_def(hull).id
		hull.slipway = slip.id
		hull.state = Sim.ShipState.BUILDING
		sim2.ships.append(hull)
		var r2 := _plan(sim2)
		eq(r2.failed, "", "kizak: plan cikmadi")
		check(_apply(sim2, r2.steps), "kizak: plan uygulanamadi")
		check(slip.x != 9 * side or slip.y != 0, "kizak yerinden oynamadi")
		eq(hull.slipway, slip.id, "insaattaki geminin kizagi degisti")
		eq(hull.state, Sim.ShipState.BUILDING, "insaattaki geminin durumu degisti")
		# Yon tek komsunun tersidir; bolge yeni yerde bos.
		var near := sim2.neighbors_of(slip.x, slip.y)
		eq(near.size(), 1, "tasinan kizagin tek komsusu olmali")
		if near.size() == 1:
			var n := sim2.get_module(near[0])
			var want := "e" if n.x < slip.x else ("w" if n.x > slip.x else ("s" if n.y < slip.y else "n"))
			eq(slip.zone_dir, want, "tasinan kizagin bolgesi komsusunun tersine bakmiyor")
		var zone := sim2.zone_rect(slip.x, slip.y, slip.zone_dir, db.get_module("slipway"))
		for m in sim2.modules:
			check(not Sim._rect_has(zone, m.x, m.y), "kizak bolgesinde modul var: %s" % m.def_id)
	stage_done("gemi")


## ARGE'ye bagli calisan bilim modulu baglantisini yitirmez; yitirtecek plan
## reddedilir.
func _test_science(db: ContentDb) -> void:
	var sim := Sim.new(db)
	var core := _built(sim, "rd_core", 1, 0)
	var lab := _built(sim, "lab_bio", 2, 0)
	var plat := _built(sim, "lab_power", 1, 1)
	for i in range(1, 6):
		_built(sim, "truss", -i, 0)
	_built(sim, "warehouse", -6, 0)
	check(sim.apply_action({ "type": "place", "x": 0, "y": 1, "module": "habitat" }), "tasari yasam konamadi")
	var hab: Sim.StationModule = sim.modules[sim.modules.size() - 1]
	var dock := sim.module_at(0, -1)
	sim._recalc_station()
	eq(sim._science_linked().size(), 2, "deneme: iki bilim modulu bagli olmali")
	var r := _plan(sim)
	eq(r.failed, "", "bilim: plan cikmadi")
	var copy := Sim.from_dict(db, sim.to_dict())
	check(_apply(copy, r.steps), "bilim: plan uygulanamadi")
	eq(copy._science_linked().size(), 2, "duzenleme bilim baglantisini kopardi")
	# Elle yazilmis plan: laboratuvar kurulu govdeye degil, TASARI yasam
	# modulunun arkasina konur (kurallara uyar ama cekirdekten kopar).
	var wh := sim.modules.filter(func(m: Sim.StationModule) -> bool: return m.def_id == "warehouse")[0] as Sim.StationModule
	var truss := sim.modules.filter(func(m: Sim.StationModule) -> bool: return m.def_id == "truss")[0] as Sim.StationModule
	var bad: Array = [[dock.id, 0, -1], [core.id, 1, 0], [plat.id, 1, 1], [hab.id, 0, 1], [lab.id, 0, 2],
		[truss.id, -1, 0], [wh.id, -2, 0]]
	var sig := _sig(sim)
	check(not _apply(sim, bad), "bilim baglantisini koparan plan kabul edildi")
	eq(_sig(sim), sig, "reddedilen plan durumu degistirdi")
	# Ayni plan, laboratuvar kurulu govdede: kabul.
	var good: Array = [[dock.id, 0, -1], [core.id, 1, 0], [plat.id, 1, 1], [hab.id, 0, 1], [lab.id, 2, 0],
		[truss.id, -1, 0], [wh.id, -2, 0]]
	check(_apply(sim, good), "gecerli elle plan reddedildi")
	eq(sim._science_linked().size(), 2, "elle plan: bilim baglantisi")
	eq(sim.instance_count("truss"), 1, "elle plan: fazla omurgalar sokulmedi")
	stage_done("bilim")


## Kurala uymayan ya da eksik plan hicbir sey degistirmeden reddedilir.
func _test_invalid(db: ContentDb) -> void:
	var sim := _world(db, SEQS[0])
	var r := _plan(sim)
	var sig := _sig(sim)
	var steps: Array = r.steps
	var cases := {}
	cases["bos plan"] = []
	cases["eksik modul"] = steps.slice(0, steps.size() - 1)
	# Ayni modul iki kez: ikincisi baska, kurala uygun bir hucrede.
	var done := Sim.from_dict(db, sim.to_dict())
	check(_apply(done, steps), "deneme: plan kopyada uygulanamadi")
	# Sondan basa, ikinci bir yeri olan ilk modul (kizagin, limanin olmayabilir).
	var last: Sim.StationModule = null
	var spare := Vector2i.ZERO
	done._owned = true
	for i in range(steps.size() - 1, -1, -1):
		last = done.get_module(int(steps[i][0]))
		for c: Vector2i in done.placeable_cells(last.def_id):
			spare = c
			break
		if spare != Vector2i.ZERO:
			break
	check(spare != Vector2i.ZERO, "deneme: ikinci yer bulunamadi")
	var twice: Array = steps.duplicate(true)
	twice.append([last.id, spare.x, spare.y])
	cases["ayni modul iki kez"] = twice
	# Yeni omurga kondu, sonra plan eksik kaldi: kimlik sayaci da geri donmeli.
	cases["yeni omurga, eksik modul"] = [[0, 1, 0]]
	var same_cell: Array = steps.duplicate(true)
	same_cell[1] = [int(steps[1][0]), int(steps[0][1]), int(steps[0][2])]
	cases["dolu hucre"] = same_cell
	var far: Array = steps.duplicate(true)
	far[0] = [int(steps[0][0]), 500, 500]
	cases["usten kopuk hucre"] = far
	var unknown: Array = steps.duplicate(true)
	unknown[0] = [987654, int(steps[0][1]), int(steps[0][2])]
	cases["bilinmeyen modul"] = unknown
	var root_step: Array = steps.duplicate(true)
	root_step.append([sim._root_id(), 40, 40])
	cases["kok tasiniyor"] = root_step
	var short: Array = steps.duplicate(true)
	short[0] = [int(steps[0][0]), int(steps[0][1])]
	cases["bozuk adim"] = short
	var text: Array = steps.duplicate(true)
	text[0] = "x"
	cases["adim dizi degil"] = text
	for name: String in cases.keys():
		check(not _apply(sim, cases[name]), "gecersiz plan kabul edildi: %s" % name)
		eq(_sig(sim), sig, "reddedilen plan durumu degistirdi: %s" % name)
		check(_grid_ok(sim), "reddedilen plandan sonra izgara bozuk: %s" % name)
	# Basincsiz modul govdeye baglanamaz: ilk adim olarak ambar kokun yanina.
	var wh := sim.modules.filter(func(m: Sim.StationModule) -> bool: return m.def_id == "warehouse")[0] as Sim.StationModule
	var first: Array = [[wh.id, 1, 0]]
	first.append_array(steps.filter(func(s: Array) -> bool: return int(s[0]) != wh.id))
	check(not _apply(sim, first), "baglanamayan komsuya konan modul kabul edildi")
	eq(_sig(sim), sig, "reddedilen plan durumu degistirdi: baglanamayan komsu")
	# Us tek parca kalsa da hucre kurali tutmali: kizagin insaat bolgesine,
	# kizaga bitisik bir ambar (baglanir ama bolgenin icinde).
	var slip := done.modules.filter(func(m: Sim.StationModule) -> bool: return m.def_id == "slipway")[0] as Sim.StationModule
	var ahead := Vector2i(slip.x + Fixed.dir_delta_x(slip.zone_dir), slip.y + Fixed.dir_delta_y(slip.zone_dir))
	eq(done.zone_owner_at(ahead.x, ahead.y), slip.id, "deneme: kizagin onu bolgesinde degil")
	var zoned: Array = []
	var held: Array = []
	for s: Array in steps:
		if int(s[0]) == wh.id:
			held = [wh.id, ahead.x, ahead.y]
		else:
			zoned.append(s)
	zoned.append(held)
	check(not _apply(sim, zoned), "kizak bolgesine konan modul kabul edildi")
	eq(_sig(sim), sig, "reddedilen plan durumu degistirdi: kizak bolgesi")
	check(_apply(sim, steps), "gecerli plan reddedildi")
	stage_done("gecersiz")


## Asteroit ussu: Capa ve usle gelen kontrol modulu yerinde kalir, otekiler tasinir.
func _test_outpost(db: ContentDb) -> void:
	var w := Sim.new(db)
	var sh := Sim.Ship.new()
	sh.id = w._next_ship_id
	w._next_ship_id += 1
	sh.design = db.get_variant("core_ship", "mk1").design.duplicate(true)
	sh.def_id = w.ship_def(sh).id
	sh.target = db.nea_targets()[0].id
	w.ships.append(sh)
	w._found_outpost(sh)
	eq(w.outposts.size(), 1, "asteroit istasyonu kurulamadi")
	if w.outposts.is_empty():
		stage_done("asteroit")
		return
	var o: Sim = w.outposts[0]
	for m in o.modules:
		if not m.is_built():
			m.state = Sim.ModuleState.IDLE
			m.staged = {}
	var n := 0
	for mid: String in ["truss", "truss", "regolith_digger", "regolith_silo", "solar", "shelter", "radiator",
			"warehouse", "habitat", "regolith_digger", "warehouse_2", "battery", "refinery", "tank_water_3", "solar"]:
		if w.apply_action({ "type": "quick_build", "module": mid, "station": o.station_id }):
			n += 1
	gte(n, 10, "asteroit ussunde kurulan modul az")
	# Asteroitten cikmayan maddenin modulu (C-tipinde metal silosu) yeni
	# kurulamaz; onceden kurulu olan durur ve duzenlemede tasinir.
	check(not w.apply_action({ "type": "quick_build", "module": "metal_silo", "station": o.station_id }),
		"C-tipi asteroitte metal silosu kurulabildi")
	var silo_at := Vector2i(99, 99)
	for cell in o._frontier():
		if o._cell_error(cell.x, cell.y, db.get_module("metal_silo")) == Sim.PlaceError.OK:
			silo_at = cell
			break
	check(silo_at.x != 99, "deneme: metal silosuna hucre yok")
	o._spawn_built("metal_silo", silo_at.x, silo_at.y)
	var silo_id := o.module_at(silo_at.x, silo_at.y).id
	var fixed := {}
	for m in o.modules:
		if o._stays_put(m):
			fixed[m.id] = Vector2i(m.x, m.y)
	gte(fixed.size(), 1, "asteroitte yerinde kalan modul yok")
	var roster := _roster(o)
	var main_sig := _sig(Sim.from_dict(db, w.to_dict()))
	var r := _plan(o)
	eq(r.failed, "", "asteroit: plan cikmadi")
	eq(_sig(Sim.from_dict(db, w.to_dict())), main_sig, "asteroit: plan cikarmak dunyayi degistirdi")
	check(r.work.world() != null and r.work.world() != w and r.work != o, "plan kopyasinin kendi dunyasi yok")
	for s: Array in r.steps:
		check(not fixed.has(int(s[0])), "yerinde kalmasi gereken modul plana girdi")
	check(_apply(o, r.steps), "asteroit: plan uygulanamadi")
	for id: int in fixed.keys():
		var m := o.get_module(id)
		eq(Vector2i(m.x, m.y), fixed[id], "%s yerinden oynadi" % m.def_id)
	eq(_roster(o), roster, "asteroit: modul kimligi / durumu degisti")
	check(o.get_module(silo_id) != null and o.get_module(silo_id).def_id == "metal_silo",
		"kurulu metal silosu duzenlemede kayboldu")
	check(o.hull_reserve().is_empty() and not o._zoned(), "asteroit ussunde bolge var (kok basincli degil)")
	eq(_sound(o), "", "asteroit: yapi")
	check(_grid_ok(o), "asteroit: izgara")
	# Safak'a dokunulmadi.
	eq(w.modules.size(), 2, "asteroit duzenlemesi Safak'i degistirdi")
	stage_done("asteroit")


## Kilitli ama usse konmus modul (hazir yerlesim) de tasinir: kilit, adet ve on
## modul kosullari yeni kurulum icindir.
func _test_locked(db: ContentDb) -> void:
	var sim := Sim.new(db)
	var locked := ""
	for mid: String in ["warehouse_3", "habitat_2", "rd_core", "tug"]:
		if sim.quick_block(mid) != Sim.PlaceError.OK:
			locked = mid
			break
	check(locked != "", "deneme: kilitli modul bulunamadi")
	if locked == "":
		stage_done("kilitli")
		return
	for i in range(1, 8):
		_built(sim, "truss", i, 0)
	var far := _built(sim, "truss", 8, 0)
	sim._spawn_built(locked, 8, 1)
	var m: Sim.StationModule = sim.modules[sim.modules.size() - 1]
	if db.get_module(locked).multicell:
		m.foot_dir = "s"
		sim._rebuild_grid()
	sim._recalc_station()
	var r := _plan(sim)
	eq(r.failed, "", "kilitli modul icin plan cikmadi (%s)" % locked)
	check(_apply(sim, r.steps), "kilitli modullu plan uygulanamadi")
	check(m.x != 8 or m.y != 1, "kilitli modul tasinmadi")
	check(sim.get_module(far.id) == null or sim.instance_count("truss") < 8, "gereksiz omurgalar kaldi")
	eq(_sound(sim), "", "kilitli: yapi")
	# Kosullar gercek kosuda yerinde: kilitli modul hala kurulamaz.
	check(sim.quick_block(locked) != Sim.PlaceError.OK, "plan gercek kosunun kilidini acti")
	stage_done("kilitli")


## Yerlesemeyen modul: plan sonsuza donmez, basarisiz biter ve hicbir sey
## onermez. (Omurga kurulamiyor, panel de govdeye dogrudan baglanamiyor.)
func _test_stuck() -> void:
	var db := _open_db()
	var sim := Sim.new(db)
	sim._spawn_built("solar", 1, 0)        # kuralsiz: yalniz deneme icin
	sim._recalc_station()
	db.get_module("truss").max_instances = 0
	var r := _plan(sim)
	eq(r.done, true, "cikmayan plan bitmedi")
	eq(r.failed, "solar", "yerlesemeyen modul bildirilmedi")
	eq(r.steps, [], "cikmayan plan adim oneriyor")
	eq(r.changes(), false, "cikmayan plan 'degisiklik var' diyor")
	# Yerinde kalan modul koke baska modullerle bagliysa hic baslanmaz.
	var db2 := _open_db()
	var w := Sim.new(db2)
	var sh := Sim.Ship.new()
	sh.id = w._next_ship_id
	w._next_ship_id += 1
	sh.design = db2.get_variant("core_ship", "mk1").design.duplicate(true)
	sh.def_id = w.ship_def(sh).id
	sh.target = db2.nea_targets()[0].id
	w.ships.append(sh)
	w._found_outpost(sh)
	if w.outposts.is_empty():
		check(false, "asteroit istasyonu kurulamadi")
		stage_done("cikmayan")
		return
	var o: Sim = w.outposts[0]
	var ctl: Sim.StationModule = null
	for m in o.modules:
		if db2.get_module(m.def_id).arm_only:
			ctl = m
	check(ctl != null, "deneme: usle gelen kontrol modulu yok")
	if ctl != null:
		# Kontrol modulu uzaga alinir, koke omurgalarla baglanir.
		var far := 0
		for m in o.modules:
			far = maxi(far, int(o.module_rect(m)["x1"]))
		ctl.x = far + 4
		ctl.y = 40
		o._rebuild_grid()
		var root := o.get_module(o._root_id())
		for y in range(root.y + 1, 41):
			if o.module_at(root.x, y) == null:
				o._spawn_built("truss", root.x, y)
		for x in range(root.x + 1, far + 4):
			if o.module_at(x, 40) == null:
				o._spawn_built("truss", x, 40)
		var r2 := _plan(o)
		eq(r2.done, true, "kopuk sabit modul: plan bitmedi")
		eq(r2.failed, ctl.def_id, "kopuk sabit modul bildirilmedi")
		eq(r2.changes(), false, "kopuk sabit modul: plan 'degisiklik var' diyor")
	stage_done("cikmayan")
