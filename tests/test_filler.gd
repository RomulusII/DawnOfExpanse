extends TestCase
## Dolgu parca kurallari (docs/05, 2026-12-29).
##
## 1) Sokum hicbir bitisiklik kuralini bozmaz: modul sokulunce us ya da basincli
##    govde bolunecekse (ya da bir bilim platformu govdeden kopacaksa) yerinde
##    dolgu parca kalir; basinclinin yerinde koridor, digerlerinin yerinde omurga.
##    Cok hucreli modulde yalniz gereken hucrelere kalir. Dolgu parcanin kendisi
##    yerine bir sey birakmaz (boluyorsa sokulemez); sokumden kalan parca ucta
##    kalinca kendiliginden sokulur.
## 2) Dolgu parcanin ustune baska modul kurulabilir: hucre bos olsaydi oraya
##    konabilecekse ve yerine gecince yapi bozulmuyorsa.


func expected_stages() -> Array[String]:
	return ["tek_hucre", "durum", "zincir", "basincli", "bilim", "cok_hucre", "rastgele_sokum",
		"ustune", "ustune_cok_hucre", "rastgele_ustune", "kucukleri_sok", "kayit"]


func run() -> void:
	var db := _open_db()
	_test_single(db)
	_test_states(db)
	_test_chain(db)
	_test_hull(db)
	_test_science(db)
	_test_multicell(db)
	var worlds := _worlds(db)
	_test_random_remove(db, worlds)
	_test_over(db)
	_test_over_multicell(db)
	_test_random_over(db, worlds)
	_test_replace_small(db)
	_test_save(db)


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


func _built(sim: Sim, mid: String, x: int, y: int) -> Sim.StationModule:
	check(sim.module_at(x, y) == null, "deneme kurulumu: (%d,%d) dolu" % [x, y])
	sim._spawn_built(mid, x, y)
	return sim.modules[sim.modules.size() - 1]


func _def_at(sim: Sim, x: int, y: int) -> String:
	var m := sim.module_at(x, y)
	return "" if m == null else m.def_id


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


## Durumun ozeti. Izgara sozlugu ayri: gecici kaldirip geri koymak anahtarlarin
## SIRASINI degistirir (icerigi degil; kayitta izgara zaten yeniden kurulur).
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


func _copy(sim: Sim) -> Sim:
	return Sim.from_dict(sim.content, sim.to_dict())


## Ustekı yapi taslari: depodakiler + modullere odenmis ya da insaat alanina
## tasinmis olanlar. Sokum ve ustune kurma bunu degistirmemeli (yapi tasi
## yoktan var olmaz, yok da olmaz).
func _worth(sim: Sim) -> Dictionary:
	var out := {}
	for rid in sim.content.block_order:
		out[rid] = int(sim.store.get(rid, 0))
	for m: Sim.StationModule in sim.modules:
		var held: Dictionary = sim.content.get_module(m.def_id).cost if m.is_paid() else m.staged
		for rid in held.keys():
			out[rid] = int(out.get(rid, 0)) + int(held[rid])
	return out


func _test_single(db: ContentDb) -> void:
	var sim := Sim.new(db)
	check(sim.apply_action({ "type": "place", "x": 1, "y": 0, "module": "truss" }), "omurga konamadi")
	check(sim.apply_action({ "type": "place", "x": 2, "y": 0, "module": "warehouse" }), "ambar konamadi")
	check(sim.apply_action({ "type": "place", "x": 3, "y": 0, "module": "warehouse" }), "ikinci ambar konamadi")
	var truss := sim.module_at(1, 0)
	var mid := sim.module_at(2, 0)
	var tip := sim.module_at(3, 0)
	eq(sim.remove_error(mid.id), Sim.RemoveError.OK, "ussu tutan ambar sokulemiyor")
	eq(sim.remove_filler(mid.id), "truss", "ussu tutan ambarin yerinde omurga kalmali")
	eq(sim.remove_filler(tip.id), "", "uctaki ambarin yerinde bir sey kalmamali")
	# Dolgu parcanin kendisi yerine bir sey birakmaz: boluyorsa sokulemez.
	eq(sim.remove_error(truss.id), Sim.RemoveError.SPLITS_STATION, "ussu tutan omurga sokulebildi")
	eq(sim.remove_filler(truss.id), "", "omurganin yerinde omurga kalamaz")
	check(not sim.apply_action({ "type": "remove", "module": truss.id }), "ussu bolen omurga sokuldu")
	var next: int = sim._next_id
	check(sim.apply_action({ "type": "remove", "module": mid.id }), "ussu tutan ambar sokulemedi")
	var left := sim.module_at(2, 0)
	check(left != null and left.def_id == "truss" and left.left, "ambarin yerinde sokumden kalan omurga yok")
	if left != null:
		eq(left.id, next, "kalan omurganin kimligi sirada degil")
		eq(left.state, Sim.ModuleState.PLANNED, "tasari ambarin yerinde kalan omurga tasari degil")
	check(sim.module_at(3, 0) == tip, "uctaki ambar yerinde degil")
	eq(sim.instance_count("warehouse"), 1, "ambar sayisi")
	eq(sim.instance_count("truss"), 2, "omurga sayisi")
	eq(_sound(sim), "", "sokumden sonra yapi")
	# Kalan omurga ucta kalinca kendiliginden sokulur; oyuncunun omurgasi kalir.
	check(sim.apply_action({ "type": "remove", "module": tip.id }), "uctaki ambar sokulemedi")
	check(sim.module_at(2, 0) == null, "ucta kalan dolgu omurga kendiliginden sokulmedi")
	check(sim.module_at(1, 0) == truss, "oyuncunun koydugu omurga da sokuldu")
	eq(sim.instance_count("truss"), 1, "omurga sayisi (sonda)")
	stage_done("tek_hucre")


## Kalan parca modulun durumunu devralir; bedeli iadeden dusulur.
func _test_states(db: ContentDb) -> void:
	var wd := db.get_module("warehouse")
	var td := db.get_module("truss")
	for state in [Sim.ModuleState.IDLE, Sim.ModuleState.BUILDING, Sim.ModuleState.AWAITING, Sim.ModuleState.PLANNED]:
		var sim := Sim.new(db)
		_built(sim, "truss", 1, 0)
		var w := _built(sim, "warehouse", 2, 0)
		_built(sim, "warehouse", 3, 0)
		w.state = state
		w.build_progress = 100 if state == Sim.ModuleState.BUILDING else 0
		if state == Sim.ModuleState.AWAITING:
			w.staged = { "struct": int(td.cost["struct"]) + 2, "mech": 1 }
		var before: Dictionary = sim.store.duplicate()
		check(sim._do_remove(w.id), "durum %d: sokulemedi" % state)
		var f := sim.module_at(2, 0)
		check(f != null and f.def_id == "truss" and f.left, "durum %d: kalan omurga yok" % state)
		if f == null:
			continue
		var got := {}
		for rid in sim.store.keys():
			if int(sim.store[rid]) != int(before.get(rid, 0)):
				got[rid] = int(sim.store[rid]) - int(before.get(rid, 0))
		# Beklenen iade: modul bedeli - omurga bedeli (sifir olan yazilmaz).
		var paid := {}
		for rid in wd.cost.keys():
			var n := int(wd.cost[rid]) - int(td.cost.get(rid, 0))
			if n > 0:
				paid[rid] = n
		match state:
			Sim.ModuleState.IDLE:
				eq(f.state, Sim.ModuleState.IDLE, "kurulu modulun yerinde kalan parca kurulu degil")
				eq(got, paid, "kurulu: iade = modul bedeli - omurga bedeli")
			Sim.ModuleState.BUILDING:
				eq(f.state, Sim.ModuleState.BUILDING, "insaattaki modulun yerinde kalan parca insaatta degil")
				eq(f.build_progress, 0, "kalan parcanin insaati sifirdan baslamali")
				eq(got, paid, "insaatta: iade = modul bedeli - omurga bedeli")
			Sim.ModuleState.AWAITING:
				eq(f.state, Sim.ModuleState.AWAITING, "bekleyen modulun yerinde kalan parca beklemiyor")
				eq(f.staged, { "struct": int(td.cost["struct"]) }, "alana tasinmis yapi taslarindan omurganin payi")
				eq(got, { "struct": 2, "mech": 1 }, "bekleyen: artan yapi taslari depoya donmeli")
			Sim.ModuleState.PLANNED:
				eq(f.state, Sim.ModuleState.PLANNED, "tasarinin yerinde kalan parca tasari degil")
				eq(got, {}, "tasari: depo degismemeli")
	# Iade omurga bedeline yetmiyorsa fark depodan alinir: panel (6 yapi) < omurga (8 yapi).
	var sd := db.get_module("solar")
	var gap := int(td.cost["struct"]) - int(sd.cost["struct"])
	gte(gap, 1, "deneme: panel omurgadan ucuz olmali")
	var sim2 := Sim.new(db)
	_built(sim2, "truss", 1, 0)
	var p := _built(sim2, "solar", 2, 0)
	_built(sim2, "solar", 3, 0)
	var before2: int = sim2.amount_of("struct")
	var elec2: int = sim2.amount_of("elec")
	var worth2 := _worth(sim2)
	check(sim2._do_remove(p.id), "ortadaki panel sokulemedi")
	eq(_def_at(sim2, 2, 0), "truss", "panelin yerinde omurga yok")
	check(sim2.module_at(2, 0).is_built(), "farki depodan odenen omurga kurulu gelmedi")
	eq(sim2.amount_of("struct"), before2 - gap, "omurganin farki depodan alinmadi")
	eq(sim2.amount_of("elec"), elec2 + int(sd.cost["elec"]), "panelin elektronigi iade edilmedi")
	eq(_worth(sim2), worth2, "ucuz modulun yerinde omurga: yapi tasi korunmadi")
	# Depo da yetmiyorsa omurga elindeki payla malzeme bekler.
	var sim3 := Sim.new(db)
	_built(sim3, "truss", 1, 0)
	var p3 := _built(sim3, "solar", 2, 0)
	_built(sim3, "solar", 3, 0)
	sim3.store["struct"] = gap - 1
	var worth3 := _worth(sim3)
	check(sim3._do_remove(p3.id), "ortadaki panel (bos depo) sokulemedi")
	var f3 := sim3.module_at(2, 0)
	check(f3 != null and f3.def_id == "truss" and f3.state == Sim.ModuleState.AWAITING, "bedeli karsilanamayan omurga beklemiyor")
	if f3 != null:
		eq(f3.staged, { "struct": int(sd.cost["struct"]) }, "bekleyen omurganin payi")
	eq(sim3.amount_of("struct"), gap - 1, "bos depodan yapi tasi alindi")
	eq(_worth(sim3), worth3, "bekleyen omurga: yapi tasi korunmadi")
	eq(_sound(sim3), "", "bekleyen omurga ussu tutmali")
	stage_done("durum")


## Zinciri icten disa sokmek ardinda bos omurga birakmaz; iade tamdir.
func _test_chain(db: ContentDb) -> void:
	var sim := Sim.new(db)
	_built(sim, "truss", 1, 0)
	var w1 := _built(sim, "warehouse", 2, 0)
	var w2 := _built(sim, "warehouse", 3, 0)
	var w3 := _built(sim, "warehouse", 4, 0)
	var before: Dictionary = sim.store.duplicate()
	var worth := _worth(sim)
	check(sim._do_remove(w1.id) and sim._do_remove(w2.id), "ortadaki ambarlar sokulemedi")
	eq(_worth(sim), worth, "zincir: ara durumda yapi tasi korunmadi")
	eq(_def_at(sim, 2, 0) + "," + _def_at(sim, 3, 0), "truss,truss", "iki ambarin yerinde omurga kalmali")
	eq(_sound(sim), "", "zincir: ara durumda yapi")
	check(sim._do_remove(w3.id), "uctaki ambar sokulemedi")
	check(sim.module_at(2, 0) == null and sim.module_at(3, 0) == null and sim.module_at(4, 0) == null,
		"uc sokulunce kalan omurgalar kendiliginden sokulmedi")
	eq(_def_at(sim, 1, 0), "truss", "oyuncunun omurgasi da sokuldu")
	var wd := db.get_module("warehouse")
	for rid in wd.cost.keys():
		eq(int(sim.store.get(rid, 0)) - int(before.get(rid, 0)), 3 * int(wd.cost[rid]), "zincir: %s iadesi tam degil" % rid)
	eq(sim.modules.size(), 3, "zincirden sonra modul sayisi")
	# Kalan omurgaya oyuncu bir sey baglarsa omurga durur.
	var s2 := Sim.new(db)
	_built(s2, "truss", 1, 0)
	var a := _built(s2, "warehouse", 2, 0)
	var b := _built(s2, "warehouse", 3, 0)
	check(s2._do_remove(a.id), "ambar sokulemedi")
	check(s2.apply_action({ "type": "place", "x": 2, "y": 1, "module": "solar" }), "kalan omurgaya panel konamadi")
	check(s2._do_remove(b.id), "uctaki ambar sokulemedi")
	eq(_def_at(s2, 2, 0), "truss", "panel tutan dolgu omurga sokuldu")
	eq(_sound(s2), "", "zincir: panelli durumda yapi")
	# Kalan omurganin iki komsusu olsa da (ucta degil) tuttugu sey gidince gider:
	# ambar (2,0) hem (1,0) hem (2,1) omurgasina bitisik, yalniz (3,0)'i tutuyor.
	var s3 := Sim.new(db)
	_built(s3, "truss", 1, 0)
	_built(s3, "truss", 1, 1)
	_built(s3, "truss", 2, 1)
	var c := _built(s3, "warehouse", 2, 0)
	var e := _built(s3, "warehouse", 3, 0)
	var worth3 := _worth(s3)
	check(s3._do_remove(c.id), "koseli ambar sokulemedi")
	eq(_def_at(s3, 2, 0), "truss", "koseli ambarin yerinde omurga yok")
	check(s3._do_remove(e.id), "uctaki ambar (3) sokulemedi")
	check(s3.module_at(2, 0) == null, "iki komsulu ama gereksiz dolgu omurga yerinde kaldi")
	eq(_def_at(s3, 2, 1), "truss", "oyuncunun omurgasi sokuldu")
	eq(_worth(s3), worth3, "koseli zincir: yapi tasi korunmadi")
	# Baska yerde gereksizlesen kalan parca ilgisiz bir sokumle kaybolmaz:
	# (2,0)'daki kalan omurgayi (1,1)-(2,1)-(3,1) yolu gereksiz kilar; sonra
	# uzaktaki (-1,0) omurgasi sokulur.
	var s4 := Sim.new(db)
	_built(s4, "truss", 1, 0)
	var mid := _built(s4, "warehouse", 2, 0)
	_built(s4, "warehouse", 3, 0)
	var far := _built(s4, "truss", -1, 0)
	check(s4._do_remove(mid.id), "ambar (4) sokulemedi")
	for cc: Vector2i in [Vector2i(1, 1), Vector2i(2, 1), Vector2i(3, 1)]:
		_built(s4, "truss", cc.x, cc.y)
	eq(s4._removal_breaks(s4.module_at(2, 0), db.get_module("truss")), Sim.RemoveError.OK, "deneme: kalan omurga gereksizlesmeliydi")
	check(s4._do_remove(far.id), "uzaktaki omurga sokulemedi")
	eq(_def_at(s4, 2, 0), "truss", "ilgisiz sokum, baska yerdeki kalan omurgayi da soktu")
	stage_done("zincir")


func _test_hull(db: ContentDb) -> void:
	# Kontrol (0,0) - yasam (1,0) - yasam (2,0): ortadaki sokulunce koridor kalir.
	var sim := Sim.new(db)
	var h1 := _built(sim, "habitat", 1, 0)
	_built(sim, "habitat", 2, 0)
	eq(sim.remove_filler(h1.id), "corridor", "govdeyi tutan basincli modulun yerinde koridor kalmali")
	check(sim._do_remove(h1.id), "govdeyi tutan yasam birimi sokulemedi")
	var c := sim.module_at(1, 0)
	check(c != null and c.def_id == "corridor" and c.left and c.is_built(), "yerinde kurulu koridor yok")
	eq(_sound(sim), "", "govde: sokumden sonra yapi")
	eq(sim.remove_error(c.id), Sim.RemoveError.SPLITS_STATION, "govdeyi tutan koridor sokulebildi")
	# Us omurgayla bagli kalsa da govde bolunuyorsa yine koridor.
	var s2 := Sim.new(db)
	_built(s2, "truss", 1, 0)
	var d2 := _built(s2, "docking", 1, -1)
	_built(s2, "truss", 2, 0)
	_built(s2, "docking", 2, -1)
	eq(s2._removal_breaks(d2, db.get_module("docking")), Sim.RemoveError.SPLITS_PRESSURE, "govde bolunmesi gorulmedi")
	eq(s2.remove_filler(d2.id), "corridor", "govde bolunurken koridor kalmali")
	check(s2._do_remove(d2.id), "ortadaki dok sokulemedi")
	eq(_def_at(s2, 1, -1), "corridor", "ortadaki dokun yerinde koridor yok")
	eq(s2.remove_error(s2.module_at(1, -1).id), Sim.RemoveError.SPLITS_PRESSURE, "govdeyi tutan koridor sokulebildi")
	eq(_sound(s2), "", "govde: ikinci duzende yapi")
	# Uctaki basincli modul basincsiz bir modulu tutuyorsa da koridor kalir.
	var s3 := Sim.new(db)
	var h3 := _built(s3, "habitat", 1, 0)
	_built(s3, "truss", 2, 0)
	eq(s3.remove_filler(h3.id), "corridor", "basinclinin yerinde koridor kalmali (omurga degil)")
	stage_done("basincli")


## Sokum bir bilim platformunu basincli govdeden koparacaksa koridor kalir.
func _test_science(db: ContentDb) -> void:
	var sim := Sim.new(db)
	var lab := _built(sim, "lab_bio", 1, 0)
	var plat := _built(sim, "lab_power", 2, 0)
	_built(sim, "truss", 0, 1)
	_built(sim, "truss", 1, 1)
	_built(sim, "truss", 2, 1)
	eq(_sound(sim), "", "bilim: baslangic yapisi")
	eq(sim._removal_breaks(lab, db.get_module("lab_bio")), Sim.RemoveError.DETACHES_SCIENCE, "platformun kopacagi gorulmedi")
	eq(sim.remove_filler(lab.id), "corridor", "platformu govdeye baglayan modulun yerinde koridor kalmali")
	check(sim._do_remove(lab.id), "laboratuvar sokulemedi")
	var c := sim.module_at(1, 0)
	check(c != null and c.def_id == "corridor", "laboratuvarin yerinde koridor yok")
	check(sim._has_hull_neighbor(plat, null), "platform govdeden koptu")
	eq(sim.remove_error(c.id), Sim.RemoveError.DETACHES_SCIENCE, "platformu tutan koridor sokulebildi")
	# Platformun baska bir basincli komsusu varsa koridor gerekmez.
	var s2 := Sim.new(db)
	var l2 := _built(s2, "lab_bio", 1, 0)
	_built(s2, "lab_power", 1, -1)      # dok (0,-1) ile de bitisik
	eq(s2.remove_filler(l2.id), "", "baska basincli komsusu olan platform icin koridor birakildi")
	stage_done("bilim")


func _cells_text(cells: Array) -> String:
	var keys: Array = []
	for c: Vector2i in cells:
		keys.append("%d:%d" % [c.x, c.y])
	keys.sort()
	return ",".join(keys)


func _left_cells(sim: Sim, from_id: int) -> Array:
	var out: Array = []
	for m: Sim.StationModule in sim.modules:
		if m.id >= from_id:
			out.append(Vector2i(m.x, m.y))
	return out


func _test_multicell(db: ContentDb) -> void:
	# Omurga (1,0) - Ambar III (2..4, -1..1) - omurga (5,0) - panel (6,0):
	# iki ucu birlestiren en kisa yol orta siradir.
	var sim := Sim.new(db)
	_built(sim, "truss", 1, 0)
	var big := _built(sim, "warehouse_3", 2, 0)
	eq(_cells_text(sim.module_cells(big)), "2:-1,2:0,2:1,3:-1,3:0,3:1,4:-1,4:0,4:1", "Ambar III alani beklenen yerde degil")
	_built(sim, "truss", 5, 0)
	_built(sim, "solar", 6, 0)
	eq(sim.remove_filler(big.id), "truss", "ussu tutan buyuk ambarin yerinde omurga kalmali")
	var next: int = sim._next_id
	var before: int = sim.amount_of("struct")
	check(sim._do_remove(big.id), "buyuk ambar sokulemedi")
	eq(_cells_text(_left_cells(sim, next)), "2:0,3:0,4:0", "kalan omurgalar en kisa yol degil")
	eq(sim.amount_of("struct") - before, int(db.get_module("warehouse_3").cost["struct"]) - 3 * 8, "iade = bedel - uc omurga")
	eq(_sound(sim), "", "cok hucre: sokumden sonra yapi")
	# Karsi uc bir sira asagida: dort hucrelik yol.
	var s2 := Sim.new(db)
	_built(s2, "truss", 1, 0)
	var big2 := _built(s2, "warehouse_3", 2, 0)
	_built(s2, "truss", 5, 1)
	var next2: int = s2._next_id
	check(s2._do_remove(big2.id), "buyuk ambar (2) sokulemedi")
	eq(_left_cells(s2, next2).size(), 4, "capraz uclar dort omurgayla baglanmali")
	eq(_sound(s2), "", "cok hucre (2): yapi")
	# Uc uc: (1,0), (5,0) ve alttan (3,2).
	var s3 := Sim.new(db)
	_built(s3, "truss", 1, 0)
	var big3 := _built(s3, "warehouse_3", 2, 0)
	_built(s3, "truss", 5, 0)
	_built(s3, "truss", 3, 2)
	var next3: int = s3._next_id
	check(s3._do_remove(big3.id), "buyuk ambar (3) sokulemedi")
	eq(_cells_text(_left_cells(s3, next3)), "2:0,3:0,3:1,4:0", "uc ucu baglayan en kisa agac degil")
	# Basincli: kontrol (0,0) - Buyuk Yasam (1..2, -1..0) - dok (3,0).
	var s4 := Sim.new(db)
	var hab := _built(s4, "habitat_2", 1, 0)
	eq(_cells_text(s4.module_cells(hab)), "1:-1,1:0,2:-1,2:0", "Buyuk Yasam alani beklenen yerde degil")
	_built(s4, "docking", 3, 0)
	var next4: int = s4._next_id
	eq(s4.remove_filler(hab.id), "corridor", "govdeyi tutan buyuk yasamin yerinde koridor kalmali")
	check(s4._do_remove(hab.id), "buyuk yasam sokulemedi")
	eq(_cells_text(_left_cells(s4, next4)), "1:0,2:0", "kalan koridorlar en kisa yol degil")
	eq(_sound(s4), "", "cok hucre (4): yapi")
	# Buyuk Yasam yalniz bir bilim platformunu govdeye bagliyor (us ve govde
	# onsuz da tek parca): platformun yaninda, govdeye bagli bir koridor kalmali.
	var s5 := Sim.new(db)
	var hab5 := _built(s5, "habitat_2", 1, 0)
	var plat := _built(s5, "lab_power", 3, -1)
	for c: Vector2i in [Vector2i(0, 1), Vector2i(1, 1), Vector2i(2, 1), Vector2i(3, 1), Vector2i(3, 0)]:
		_built(s5, "truss", c.x, c.y)
	eq(s5._removal_breaks(hab5, db.get_module("habitat_2")), Sim.RemoveError.DETACHES_SCIENCE, "deneme: yalniz platform kopmali")
	var next5: int = s5._next_id
	check(s5._do_remove(hab5.id), "buyuk yasam (5) sokulemedi")
	eq(_def_at(s5, 2, -1), "corridor", "platformun yaninda koridor kalmadi")
	check(s5._has_hull_neighbor(plat, null), "platform govdeden koptu")
	eq(_sound(s5), "", "cok hucre (5): yapi")
	lte(_left_cells(s5, next5).size(), 3, "platform icin gereginden cok koridor kaldi")
	# Koridor ambara (agir) baglanamaz: (1,1)'deki ambar ve ona bagli omurgalar
	# usse (1,0) koridoruyla degil, (2,1) omurgasinin bitistigi (2,0) ile baglanir.
	var s6 := Sim.new(db)
	var hab6 := _built(s6, "habitat_2", 1, 0)
	_built(s6, "warehouse", 1, 1)
	_built(s6, "truss", 2, 1)
	eq(s6.remove_filler(hab6.id), "corridor", "ambari tutan buyuk yasamin yerinde koridor kalmali")
	check(s6._do_remove(hab6.id), "buyuk yasam (6) sokulemedi")
	eq(_def_at(s6, 2, 0), "corridor", "omurgaya bitisik hucrede koridor kalmadi")
	eq(_sound(s6), "", "cok hucre (6): baglanamayan komsu ussu tutuyor sayildi")
	stage_done("cok_hucre")


const SEQS := [
	["truss", "warehouse", "solar", "radiator", "habitat", "battery", "tank_water", "rd_core",
		"lab_bio", "lab_fluids", "electrolyzer", "tank_gas", "thruster", "docking", "robot_station", "ship_port",
		"warehouse_2", "habitat_2", "radiator_2", "solar_2", "lab_power", "exposure_platform", "warehouse",
		"battery", "solar", "habitat", "lab_materials", "tank_water_2", "warehouse_2", "radiator", "truss",
		"lab_propulsion", "habitat_2", "battery_2", "tank_gas", "warehouse", "solar_2", "observatory"],
	["warehouse_2", "habitat_2", "radiator_2", "solar_2", "tank_cryo", "o2_transfer", "lab_materials",
		"observatory", "exposure_platform", "truss", "warehouse", "radiator", "battery_2", "tank_water_2",
		"carbonyl_refinery", "fuel_depot", "warehouse_3", "habitat", "rd_core", "lab_power", "solar", "solar", "habitat_2",
		"warehouse_2", "tank_gas_3", "radiator_3", "battery", "lab_bio", "warehouse", "habitat", "docking",
		"warehouse_3", "solar_2", "tank_water", "lab_propulsion", "habitat_2", "radiator_2", "warehouse_2"],
	["warehouse_3", "radiator_3", "rd_core_2", "tank_gas_3", "warehouse_4", "robot_station_2", "electrolyzer_2",
		"habitat", "solar", "radiator", "truss", "carbon_silo", "composite_shop", "foundry", "lab_power",
		"lab_propulsion", "habitat_2", "warehouse_2", "solar_2", "battery_3", "tank_water_4", "habitat_3",
		"warehouse", "lab_bio", "observatory", "habitat", "warehouse_3", "radiator_2", "battery_2", "habitat_2",
		"exposure_platform", "solar_2", "tank_gas", "warehouse_2", "lab_fluids", "habitat", "docking"],
]


## Otomatik yerlestirmeyle kurulmus uc us (derli toplu: cogu modul ortada) ve
## elle, hep en uzak hucreye kurulmus iki daginik us (uzun zincirler: cogu modul
## ussu tutar). Daginik usler otomatik yerlestirmenin puanlamasina bagli degil:
## yerlesim kurali degisince de sokumde parca kalan durumlar eksilmez.
func _worlds(db: ContentDb) -> Array:
	var out: Array = []
	for seq: Array in SEQS:
		var sim := Sim.new(db)
		var n := 0
		for mid: String in seq:
			if sim.apply_action({ "type": "quick_build", "module": mid }):
				n += 1
		gte(n, 25, "deneme ussunde kurulan modul az")
		eq(_sound(sim), "", "deneme ussu basta saglam degil")
		out.append(sim)
	for seq: Array in [SEQS[0], SEQS[2]]:
		var sim := Sim.new(db)
		var n := 0
		for mid: String in seq:
			if _place_far(sim, mid):
				n += 1
		gte(n, 25, "daginik deneme ussunde kurulan modul az")
		eq(_sound(sim), "", "daginik deneme ussu basta saglam degil")
		out.append(sim)
	return out


## Modulu konabildigi hucrelerden koke EN UZAK olana elle koyar; hic yeri yoksa
## once en uzak hucreye bir omurga ekleyip yeniden dener.
func _place_far(sim: Sim, mid: String) -> bool:
	for attempt in 2:
		var best := Vector2i.ZERO
		var far := -1
		for c: Vector2i in sim.placeable_cells(mid):
			var dist := absi(c.x) + absi(c.y)
			if dist > far:
				far = dist
				best = c
		if far >= 0:
			return sim.apply_action({ "type": "place", "x": best.x, "y": best.y, "module": mid })
		if attempt == 0 and not _place_far(sim, "truss"):
			return false
	return false


## Her modul tek tek sokulur: yapi saglam kalmali, kalan parcalar gerekli ve
## yeterli olmali (hicbiri cikarilamaz), modulun eski alaninda durmali.
func _test_random_remove(db: ContentDb, worlds: Array) -> void:
	var plain := 0
	var kept := 0
	var big_kept := 0
	var pruned := 0
	var refused := 0
	for base: Sim in worlds:
		for m0: Sim.StationModule in base.modules:
			var sim := _copy(base)
			var m := sim.get_module(m0.id)
			var d := db.get_module(m.def_id)
			var err := sim.remove_error(m.id)
			var fid := sim.remove_filler(m.id)
			var breaks: int = Sim.RemoveError.OK if d.is_root else sim._removal_breaks(m, d)
			var rect := sim.module_rect(m)
			var cells := sim.module_cells(m).size()
			var next: int = sim._next_id
			var count := sim.modules.size()
			var sig := _sig(sim)
			var worth := _worth(sim)
			var ok := sim._do_remove(m.id)
			eq(_worth(sim), worth, "%s #%d: sokumde yapi tasi korunmadi" % [m.def_id, m.id])
			if err != Sim.RemoveError.OK:
				refused += 1
				check(not ok and _sig(sim) == sig, "%s #%d: reddedilen sokum durumu degistirdi" % [m.def_id, m.id])
				check(d.is_root or d.filler, "%s #%d: dolgu parca olmayan modul sokulemedi (%d)" % [m.def_id, m.id, err])
				continue
			check(ok, "%s #%d: sokulebilir denen modul sokulemedi" % [m.def_id, m.id])
			eq(_sound(sim), "", "%s #%d sokulunce" % [m.def_id, m.id])
			check((fid != "") == (breaks != Sim.RemoveError.OK), "%s #%d: dolgu karari kural yoklamasiyla uyusmuyor" % [m.def_id, m.id])
			if fid == "":
				plain += 1
				eq(sim.modules.size(), count - 1, "%s #%d: yerinde bir sey kalmamaliydi" % [m.def_id, m.id])
				continue
			kept += 1
			var fd := db.get_module(fid)
			eq(fd.pressurized, d.pressurized, "%s #%d: dolgu turu yanlis (%s)" % [m.def_id, m.id, fid])
			var left := 0
			for f: Sim.StationModule in sim.modules:
				if f.id < next:
					continue
				left += 1
				check(f.def_id == fid and f.left, "%s #%d: kalan parca beklenen turde degil" % [m.def_id, m.id])
				check(Sim._rect_has(rect, f.x, f.y), "%s #%d: kalan parca modulun alaninin disinda" % [m.def_id, m.id])
				# Gerekli: bu parca da cikarilsa yapi bozulur.
				check(sim._removal_breaks(f, fd) != Sim.RemoveError.OK,
					"%s #%d: (%d,%d) parcasi gereksiz kaldi" % [m.def_id, m.id, f.x, f.y])
			gte(left, 1, "%s #%d: dolgu parca kalmadi" % [m.def_id, m.id])
			eq(sim.modules.size(), count - 1 + left, "%s #%d: modul sayisi" % [m.def_id, m.id])
			if cells > 1:
				big_kept += 1
				if left < cells:
					pruned += 1
	gte(plain, 40, "yerinde bir sey birakmadan sokulen modul az")
	gte(kept, 40, "yerinde dolgu parca kalan modul az")
	gte(big_kept, 12, "yerinde dolgu parca kalan cok hucreli modul az")
	gte(pruned, 8, "alaninin yalniz bir kismina parca kalan cok hucreli modul az")
	gte(refused, 3, "sokulemeyen (kok, dolgu) modul az")
	stage_done("rastgele_sokum")


func _test_over(db: ContentDb) -> void:
	var td := db.get_module("truss")
	var sim := Sim.new(db)
	_built(sim, "truss", 1, 0)
	var t2 := _built(sim, "truss", 2, 0)
	var w := _built(sim, "warehouse", 3, 0)
	# Ayni tur ve dolgu olmayan hucre: ustune kurma soz konusu degil.
	eq(sim.place_over_error(2, 0, "truss"), Sim.NO_OVER, "omurganin ustune omurga")
	eq(sim.place_over_error(3, 0, "battery"), Sim.NO_OVER, "ambarin ustune kurma denendi")
	eq(sim.place_over_error(5, 5, "warehouse"), Sim.NO_OVER, "bos hucrede ustune kurma denendi")
	check(not sim.apply_action({ "type": "place", "x": 2, "y": 0, "module": "truss" }), "omurganin ustune omurga kondu")
	check(not sim.apply_action({ "type": "place", "x": 3, "y": 0, "module": "battery" }), "ambarin ustune batarya kondu")
	# Ambar (agir) kontrole (basincli) baglanamaz: (1,0)'daki omurganin yerine
	# gecerse ambarlar usten kopar.
	var sig := _sig(sim)
	eq(sim.place_over_error(1, 0, "warehouse"), Sim.PlaceError.OVER_DETACHES, "ussu koparan ustune kurma")
	check(not sim.can_place_any(1, 0, "warehouse"), "ussu koparan ustune kurma kabul edildi")
	eq(_sig(sim), sig, "ustune kurma yoklamasi durumu degistirdi")
	check(not sim.apply_action({ "type": "place", "x": 1, "y": 0, "module": "warehouse" }), "ussu koparan modul kondu")
	eq(_sig(sim), sig, "reddedilen ustune kurma durumu degistirdi")
	# (2,0)'daki omurganin yerine ambar: omurgaya (1,0) ve ambara (3,0) baglanir.
	eq(sim.place_over_error(2, 0, "warehouse"), Sim.PlaceError.OK, "omurganin ustune ambar")
	check(not sim.can_place(2, 0, "warehouse") and sim.can_place_any(2, 0, "warehouse"), "can_place_any")
	# Arama oturumu acikken de ayni yanit; oturum acik kalir.
	sim.scan_begin()
	eq(sim.place_over_error(2, 0, "warehouse"), Sim.PlaceError.OK, "oturumda omurganin ustune ambar")
	check(sim._scan != null and sim._scan.depth == 1, "ustune kurma yoklamasi arama oturumunu kapatti")
	sim.scan_end()
	eq(_sig(sim), sig, "oturumdaki yoklama durumu degistirdi")
	var next: int = sim._next_id
	var struct_before: int = sim.amount_of("struct")
	check(sim._do_place(2, 0, "warehouse"), "omurganin ustune ambar konamadi")
	var nw := sim.module_at(2, 0)
	check(nw != null and nw.def_id == "warehouse" and nw.state == Sim.ModuleState.PLANNED and nw.id == next,
		"omurganin yerinde tasari ambar yok")
	check(sim.get_module(t2.id) == null, "altta kalan omurga listede duruyor")
	eq(sim.amount_of("struct") - struct_before, int(td.cost["struct"]), "altta kalan omurganin bedeli iade edilmedi")
	eq(sim.instance_count("truss"), 1, "omurga sayisi")
	eq(sim.instance_count("warehouse"), 2, "ambar sayisi")
	check(sim.module_at(3, 0) == w, "komsu ambar yerinde degil")
	eq(_sound(sim), "", "ustune kurmadan sonra yapi")
	# Panel (kanat) yalniz omurgaya bagli: omurganin yerine batarya gelirse kopar.
	var s2 := Sim.new(db)
	_built(s2, "truss", 1, 0)
	_built(s2, "truss", 2, 0)
	_built(s2, "solar", 3, 0)
	eq(s2.place_over_error(2, 0, "battery"), Sim.PlaceError.OVER_DETACHES, "paneli koparan batarya")
	eq(s2.place_over_error(2, 0, "solar"), Sim.PlaceError.OK, "omurganin ustune panel")
	# Basincli: omurganin ustune, govdeye bitisikse basincli modul kurulur.
	var s3 := Sim.new(db)
	_built(s3, "truss", 1, 0)
	_built(s3, "truss", 2, 0)
	eq(s3.place_over_error(1, 0, "habitat"), Sim.PlaceError.OK, "govdeye bitisik omurganin ustune yasam birimi")
	eq(s3.place_over_error(2, 0, "habitat"), Sim.PlaceError.PRESSURE_DETACHED, "govdeden uzak omurganin ustune yasam birimi")
	check(s3.apply_action({ "type": "place", "x": 1, "y": 0, "module": "habitat" }), "omurganin ustune yasam birimi konamadi")
	eq(_def_at(s3, 1, 0), "habitat", "omurganin yerinde yasam birimi yok")
	eq(_sound(s3), "", "basincli ustune kurmadan sonra yapi")
	# Koridor govdeyi tutuyorsa yerine basincsiz modul gelemez, basincli gelir.
	var s4 := Sim.new(db)
	_built(s4, "corridor", 1, 0)
	_built(s4, "docking", 2, 0)
	eq(s4.place_over_error(1, 0, "truss"), Sim.PlaceError.OVER_SPLITS_PRESSURE, "govdeyi bolen omurga")
	eq(s4.place_over_error(1, 0, "habitat"), Sim.PlaceError.OK, "koridorun ustune yasam birimi")
	var s5 := Sim.new(db)
	_built(s5, "corridor", 1, 0)
	eq(s5.place_over_error(1, 0, "truss"), Sim.PlaceError.OK, "uctaki koridorun ustune omurga")
	eq(s5.place_over_error(1, 0, "warehouse"), Sim.PlaceError.INCOMPATIBLE, "kontrole baglanamayan ambar")
	# Koridor bir bilim platformunu govdeye bagliyorsa yerine basincsiz gelemez.
	var s6 := Sim.new(db)
	_built(s6, "corridor", 1, 0)
	_built(s6, "lab_power", 2, 0)
	_built(s6, "truss", 0, 1)
	_built(s6, "truss", 1, 1)
	_built(s6, "truss", 2, 1)
	eq(s6.place_over_error(1, 0, "truss"), Sim.PlaceError.OVER_SCIENCE, "platformu govdeden koparan omurga")
	eq(s6.place_over_error(1, 0, "lab_bio"), Sim.PlaceError.OK, "koridorun ustune laboratuvar")
	stage_done("ustune")


func _test_over_multicell(db: ContentDb) -> void:
	# Buyuk ambar sokulur, yerinde uc omurga kalir; ayni yere Ambar II kurulur.
	var sim := Sim.new(db)
	_built(sim, "truss", 1, 0)
	var big := _built(sim, "warehouse_3", 2, 0)
	_built(sim, "truss", 5, 0)
	_built(sim, "solar", 6, 0)
	check(sim._do_remove(big.id), "buyuk ambar sokulemedi")
	check(not sim.can_place(2, 0, "warehouse_2"), "dolu hucreye olagan yerlesim")
	# Batiya uzarsa (1,0)'daki omurgayi da yutar ve kontrole baglanamaz: us
	# kopar; doguya uzarsa (2,0) ve (3,0)'i yutar, (1,0) ve (4,0)'a baglanir.
	eq(sim.place_over_error(2, 0, "warehouse_2"), Sim.PlaceError.OK, "kalan omurgalarin ustune Ambar II")
	var sig := _sig(sim)
	sim.place_over_error(2, 0, "warehouse_2")
	eq(_sig(sim), sig, "cok hucreli yoklama durumu degistirdi")
	check(sim.apply_action({ "type": "place", "x": 2, "y": 0, "module": "warehouse_2" }), "omurgalarin ustune Ambar II konamadi")
	var nb := sim.module_at(2, 0)
	check(nb != null and nb.def_id == "warehouse_2", "Ambar II yerinde degil")
	if nb != null:
		eq(nb.foot_dir, "e", "Ambar II yapiyi bozmayan yone uzamali")
		eq(_cells_text(sim.module_cells(nb)), "2:-1,2:0,3:-1,3:0", "Ambar II alani")
		check(sim.module_at(3, 0) == nb and sim.module_at(2, -1) == nb, "Ambar II hucreleri izgarada degil")
	eq(_def_at(sim, 4, 0), "truss", "alanin disindaki omurga da sokuldu")
	eq(_def_at(sim, 1, 0), "truss", "bati omurgasi sokuldu")
	eq(_sound(sim), "", "cok hucreli ustune kurmadan sonra yapi")
	# Hucre bos ama alanin her yonunde omurga var: (3,3)'un cevresi omurga halkasi.
	var s2 := Sim.new(db)
	for c: Vector2i in [Vector2i(1, 0), Vector2i(2, 0), Vector2i(2, 1), Vector2i(2, 2), Vector2i(3, 2), Vector2i(4, 2),
			Vector2i(2, 3), Vector2i(4, 3), Vector2i(2, 4), Vector2i(3, 4), Vector2i(4, 4)]:
		_built(s2, "truss", c.x, c.y)
	check(not s2.can_place(3, 3, "warehouse_2"), "halkanin ortasina olagan yerlesim")
	eq(s2.place_over_error(3, 3, "warehouse_2"), Sim.PlaceError.OK, "halkanin ortasindan omurgalarin ustune")
	var count := s2.modules.size()
	check(s2.apply_action({ "type": "place", "x": 3, "y": 3, "module": "warehouse_2" }), "halkaya Ambar II konamadi")
	eq(s2.modules.size(), count - 3 + 1, "uc omurga yutulmaliydi")
	eq(_sound(s2), "", "halka: yapi")
	# Alaninda dolgu olmayan modul bulunan yon denenmez (bati ve kuzey: kontrol);
	# kalan yonler iki omurgayi da yutar, ambarlar kontrole baglanamaz.
	var s3 := Sim.new(db)
	_built(s3, "truss", 1, 0)
	_built(s3, "truss", 2, 0)
	_built(s3, "warehouse", 3, 0)
	eq(s3.place_over_error(1, 0, "warehouse_2"), Sim.PlaceError.OVER_DETACHES, "uygun yonlerin hepsi ussu kopariyor")
	# Her yonde dolgu olmayan bir modul: ustune kurma soz konusu degil.
	var s4 := Sim.new(db)
	_built(s4, "truss", 1, 0)
	_built(s4, "truss", 2, 0)
	_built(s4, "warehouse", 2, -1)
	_built(s4, "warehouse", 2, 1)
	_built(s4, "warehouse", 3, 0)
	eq(s4.place_over_error(2, 0, "warehouse_2"), Sim.NO_OVER, "her yonu dolu hucrede ustune kurma denendi")
	check(not s4.apply_action({ "type": "place", "x": 2, "y": 0, "module": "warehouse_2" }), "her yonu dolu hucreye Ambar II kondu")
	stage_done("ustune_cok_hucre")


const TOOLS := ["warehouse", "habitat", "solar", "battery", "truss", "corridor", "lab_power", "warehouse_2",
	"habitat_2", "radiator", "docking"]


## Rastgele uslerde her dolgu parcanin ustune her arac denenir: yoklama durumu
## degistirmez; "olur" denen yerlesim uygulanir ve yapi saglam kalir, "olmaz"
## denen uygulanmaz.
func _test_random_over(db: ContentDb, worlds: Array) -> void:
	var yes := 0
	var no := 0
	var multi := 0
	var whys := {}
	var filler_total := 0
	for base0: Sim in worlds:
		# Once ussu tutan bazi modulleri sok: yerlerinde dolgu parcalar olussun.
		var base := _copy(base0)
		var turn := 0
		for m0: Sim.StationModule in base0.modules:
			if base.get_module(m0.id) != null and base.remove_filler(m0.id) != "":
				turn += 1
				if turn % 2 == 0:
					base.apply_action({ "type": "remove", "module": m0.id })
		eq(_sound(base), "", "dolgulu deneme ussu saglam degil")
		var sig := _sig(base)
		var fillers: Array = []
		for m: Sim.StationModule in base.modules:
			if db.get_module(m.def_id).filler:
				fillers.append(m)
		# Derli toplu (otomatik) uste ussu tutan modul az; daginiklarda cok.
		gte(fillers.size(), 4, "deneme ussunde dolgu parca az")
		filler_total += fillers.size()
		for f: Sim.StationModule in fillers:
			for tool: String in TOOLS:
				var e := base.place_over_error(f.x, f.y, tool)
				if _sig(base) != sig:
					check(false, "%s -> (%d,%d): yoklama durumu degistirdi" % [tool, f.x, f.y])
					sig = _sig(base)
				var sim := _copy(base)
				var count := sim.modules.size()
				var worth := _worth(sim)
				var ok := sim._do_place(f.x, f.y, tool)
				eq(_worth(sim), worth, "%s -> (%d,%d): ustune kurmada yapi tasi korunmadi" % [tool, f.x, f.y])
				check(ok == (e == Sim.PlaceError.OK), "%s -> (%d,%d): yoklama %d, uygulama %s" % [tool, f.x, f.y, e, ok])
				if not ok:
					no += 1
					whys[e] = true
					check(_sig(sim) == sig, "%s -> (%d,%d): reddedilen yerlesim durumu degistirdi" % [tool, f.x, f.y])
					continue
				yes += 1
				var m := sim.module_at(f.x, f.y)
				check(m != null and m.def_id == tool and sim.get_module(f.id) == null,
					"%s -> (%d,%d): parcanin yerinde yeni modul yok" % [tool, f.x, f.y])
				eq(_sound(sim), "", "%s -> (%d,%d) ustune kurulunca" % [tool, f.x, f.y])
				lte(sim.modules.size(), count, "%s -> (%d,%d): modul sayisi artti" % [tool, f.x, f.y])
				if db.get_module(tool).multicell:
					multi += 1
	gte(filler_total, 40, "deneme uslerinde toplam dolgu parca az")
	gte(yes, 60, "kabul edilen ustune kurma az")
	gte(no, 60, "reddedilen ustune kurma az")
	gte(multi, 6, "kabul edilen cok hucreli ustune kurma az")
	gte(whys.size(), 4, "ret nedenleri cesitli degil: %s" % str(whys.keys()))
	stage_done("rastgele_ustune")


## "Kurulunca kucukleri sok": ussu tutan kucugun yerinde dolgu parca kalir.
func _test_replace_small(db: ContentDb) -> void:
	var sim := Sim.new(db)
	_built(sim, "truss", 1, 0)
	_built(sim, "warehouse", 2, 0)
	var bat := _built(sim, "battery", 3, 0)
	var tip := _built(sim, "warehouse", 1, -1)
	var big := _built(sim, "warehouse_2", 1, 1)
	check(sim.apply_action({ "type": "replace_small", "module": big.id, "on": true }), "kucukleri sok uygulanamadi")
	eq(_def_at(sim, 2, 0), "truss", "bataryayi tutan kucuk ambarin yerinde omurga yok")
	check(sim.get_module(tip.id) == null and sim.module_at(1, -1) == null, "uctaki kucuk ambar sokulmedi")
	check(sim.get_module(bat.id) != null, "batarya gitti")
	eq(sim.instance_count("warehouse"), 0, "kucuk ambar kaldi")
	eq(_sound(sim), "", "kucukleri sok: yapi")
	# Kucukler birbirini tutuyorsa ardlarinda omurga kalmaz (sira farketmez).
	var s2 := Sim.new(db)
	_built(s2, "truss", 1, 0)
	_built(s2, "truss", 1, 1)
	_built(s2, "truss", 2, 1)
	_built(s2, "warehouse", 2, 0)
	_built(s2, "warehouse", 3, 0)
	_built(s2, "warehouse", 4, 0)
	var big2 := _built(s2, "warehouse_2", 1, 2)
	check(s2.apply_action({ "type": "replace_small", "module": big2.id, "on": true }), "kucukleri sok (2) uygulanamadi")
	check(s2.module_at(2, 0) == null and s2.module_at(3, 0) == null and s2.module_at(4, 0) == null,
		"birbirini tutan kucuklerin ardinda parca kaldi")
	eq(s2.instance_count("truss"), 3, "kucukleri sok (2): omurga sayisi")
	eq(_sound(s2), "", "kucukleri sok (2): yapi")
	stage_done("kucukleri_sok")


func _test_save(db: ContentDb) -> void:
	var sim := Sim.new(db)
	_built(sim, "truss", 1, 0)
	var w := _built(sim, "warehouse", 2, 0)
	_built(sim, "warehouse", 3, 0)
	check(sim._do_remove(w.id), "ambar sokulemedi")
	var back := _copy(sim)
	var f := back.module_at(2, 0)
	check(f != null and f.left and f.def_id == "truss", "kalan parca isareti kayittan donmedi")
	eq(_sig(back), _sig(sim), "kayit gidis donusu")
	# Yuklenen uste de ucta kalinca kendiliginden sokulur.
	check(back.apply_action({ "type": "remove", "module": back.module_at(3, 0).id }), "uctaki ambar sokulemedi")
	check(back.module_at(2, 0) == null, "yuklenen uste kalan omurga sokulmedi")
	# Ayni eylemler ayni sonucu verir (taslak ile gercek kosu).
	var a := Sim.new(db)
	var b := Sim.new(db)
	for s: Sim in [a, b]:
		for act: Dictionary in [
				{ "type": "place", "x": 1, "y": 0, "module": "truss" },
				{ "type": "place", "x": 2, "y": 0, "module": "warehouse" },
				{ "type": "place", "x": 3, "y": 0, "module": "warehouse" },
				{ "type": "remove", "module": 4 },
				{ "type": "place", "x": 2, "y": 0, "module": "tank_water" },
				{ "type": "commit" }]:
			s.apply_action(act)
	eq(_sig(a), _sig(b), "ayni eylemler farkli sonuc verdi")
	eq(_def_at(a, 2, 0), "tank_water", "kalan omurganin ustune tank konamadi")
	stage_done("kayit")
