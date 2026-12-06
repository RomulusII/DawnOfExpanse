class_name Sim
extends RefCounted
## [1] Deterministik tick simulasyonu — yorunge istasyonu modeli.
##
## Bu sinif motora hicbir bicimde bagimli degildir: sahne, render, girdi, dosya IO
## ve kayan nokta kullanmaz. Girdi = (seed, eylem listesi); cikti = (durum, skor).
## Ayni girdi her platformda bit-birebir ayni ciktiyi vermek zorundadir.
##
## MODEL: Istasyon bir izgara uzerinde modullerden olusur. Bitisik moduller
## kendiliginden baglidir (docs/05). Bagli olan her sey ORTAK HATTI paylasir —
## tek bir guc barasi, tek bir isi butcesi, tek bir madde stogu. Gercek
## istasyonlar boyle calisir ve bu, elle kablolamayi tumden ortadan kaldirir.
## Oksijen fazlasi gerilimi kaybolmaz: ortak stokta O2 birikir, tank kapasitesi
## dolar, elektrolizor geri basincla durur.

## Bir modulun yasam dongusu. Oyuncu once TASARLAR (PLANNED), sonra "Insa Et"
## der (AWAITING); malzeme geldiginde insaat baslar (BUILDING).
## Sira onemlidir: is_built() bunun uzerine kuruludur.
enum ModuleState { PLANNED, AWAITING, BUILDING, IDLE, RUNNING, STALLED }

## Siparisin yolculugu: yolda -> dok bekliyor -> dokta bosaltiliyor.
enum OrderState { TRANSIT, WAITING_BERTH, BERTHED }

## Bir modulun NEDEN durdugu. Sadece "DURDU" demek yetmez: istasyonun toplam
## isi/guc gostergesi saglikli gorunurken bir surec yine de durabilir, cunku
## duran surec kendi yukunu da uretmez. Sebep kaydedilmezse oyuncu bakip
## "bozuk galiba" der — nitekim dedi.
enum StallReason {
	NONE,
	INPUT,          ## girdi kaynagi yok
	OUTPUT_FULL,    ## cikti icin depo kapasitesi yok (geri basinc)
	POWER,          ## enerji butcesi yetmedi
	HEAT,           ## atik isi atilamiyor (radyator yuzeyi yetmiyor)
	BLACKOUT,       ## taban yukler bile karsilanamiyor
	OVERHEAT,       ## taban isi bile atilamiyor
	NO_FUEL,        ## itici yakacak yakit bulamadi
	NO_BERTH,       ## bos iskele yok (tanker yanasamiyor)
}

class StationModule extends RefCounted:
	var id: int
	var def_id: String
	var x: int
	var y: int
	var state: int = ModuleState.PLANNED
	var stall_reason: int = StallReason.NONE
	var build_progress: int = 0
	var cycle_progress: int = 0
	var running: bool = false
	var enabled: bool = true
	## Cevrim boyunca tutulan iskelenin modul id'si (0 = tutmuyor). Cevrim
	## bitene kadar birakilmaz: yanasmis tanker kargonun yerini kapar.
	var berth_id: int = 0
	## Kizaksa insaat bolgesinin baktigi yon (konduğu anda tek komsunun tersi).
	var zone_dir: String = ""

	func is_built() -> bool:
		return state >= ModuleState.IDLE

	## Malzemesi odenmis mi? Odenmemis modul sokulurse iade de olmaz.
	func is_paid() -> bool:
		return state >= ModuleState.BUILDING

class Order extends RefCounted:
	var id: int
	var supplier_id: String
	var items: Dictionary = {}       ## kaynak_id -> kalan miktar
	var cost: int = 0
	var arrive_tick: int = 0
	var state: int = OrderState.TRANSIT
	var berth_module: int = 0        ## hangi dokta bagli

	func remaining() -> int:
		var total := 0
		for rid in items.keys():
			total += int(items[rid])
		return total

var content: ContentDb
var rng: DetRng

var tick: int = 0
var modules: Array = []              ## StationModule, id sirasinda
var _grid: Dictionary = {}           ## "x:y" -> modul id
var _next_id: int = 1
var _instance_count: Dictionary = {} ## def_id -> kurulu + insa halindeki sayi

## Ortak stok: istasyon genelinde tek envanter.
var store: Dictionary = {}           ## kaynak_id -> miktar
var store_capacity: Dictionary = {}  ## kaynak_id -> kapasite (kurulu depolardan)

## Ekonomi
var credits: int = 0
var orders: Array = []               ## Order, id sirasinda
var _next_order_id: int = 1
## Depo dolu oldugu icin bosaltilamayan siparis var mi (dok kilitli)?
var port_locked: bool = false

## Guc hatti
var power_generated: int = 0
var power_used: int = 0
var battery_charge: int = 0
var battery_capacity: int = 0
var brownout: bool = false

## Isi hatti
var heat_generated: int = 0
var heat_capacity: int = 0
var overheat: bool = false

## Bu tick en az bir surec ENERJI / ISI yetmedigi icin durdu mu?
##
## Genel karartma ve asiri isinma bayraklari yetmez: taban yukler karsilaniyor
## ama surecler icin artan kalmiyorsa istasyon "saglikli" gorunurken uretim
## durur. Bu iki bayrak darbogazin gercek sebebini ayirt eder.
var power_limited: bool = false
var heat_limited: bool = false

## Yorunge
var altitude: int = 0
var drag_per_tick: int = 0
## Kurulu modullerin toplam kuru kutlesi (mili-kg).
var station_mass: int = 0
var sunlit: bool = true

## Son tick'te sureclerin urettigi miktar, kaynak_id -> miktar. Yalnizca bir
## istatistiktir; oyun kurali degildir. (Eski yakit hedefi/zafer sayaci burada
## yasiyordu; docs/05 A1 ile oyundan cikti, olcumu tests/fuel_goal.gd yapar.)
var produced: Dictionary = {}

## Yatirimla acilmis tedarikciler, tedarikci_id -> true (docs/09). Bastan acik
## tedarikciler burada tutulmaz.
var unlocked: Dictionary = {}


func _init(content_db: ContentDb) -> void:
	content = content_db
	rng = DetRng.new(content.scenario.seed_value)
	altitude = content.scenario.start_altitude
	credits = content.scenario.start_credits
	_place_start_modules()
	_recalc_station()
	# Baslangic stogu kapasite hesaplandiktan SONRA konur, yoksa kirpilir.
	for rid in content.scenario.start_store.keys():
		store[rid] = mini(int(content.scenario.start_store[rid]), capacity_of(rid))


## Oyun bos bir izgarada baslamaz: kontrol modulu merkezde, yaninda en az bir
## dok hazir durur. Dok olmadan hicbir siparis inemez, yani oyun baslamaz bile.
func _place_start_modules() -> void:
	var root_id := content.root_module_id()
	if root_id == "":
		return
	_spawn_built(root_id, 0, 0)
	for mid in content.module_order:
		var d := content.get_module(mid)
		if not d.starts_built or d.is_root:
			continue
		# Kok modulun ilk bos komsusuna yerlestirilir.
		for dir in Fixed.DIRS:
			var nx := Fixed.dir_delta_x(dir)
			var ny := Fixed.dir_delta_y(dir)
			if _grid.has(_key(nx, ny)):
				continue
			_spawn_built(mid, nx, ny)
			break


func _spawn_built(def_id: String, x: int, y: int) -> void:
	var m := StationModule.new()
	m.id = _next_id
	_next_id += 1
	m.def_id = def_id
	m.x = x
	m.y = y
	m.state = ModuleState.IDLE
	modules.append(m)
	_grid[_key(x, y)] = m.id
	_instance_count[def_id] = int(_instance_count.get(def_id, 0)) + 1


# ---------------------------------------------------------------- eylemler ---

## Bir oyuncu eylemini uygular. Basarisizsa false doner ve durum degismez.
func apply_action(action: Dictionary) -> bool:
	var ok := false
	match String(action.get("type", "")):
		"place":
			ok = _do_place(int(action.get("x", 0)), int(action.get("y", 0)),
				String(action.get("module", "")))
		"attach":
			# Eski bicim (komsu + yon). Ayni hucreye "place" demektir; eski
			# replay'ler ve testler bu yuzden aynen gecerli kalir.
			var parent := get_module(int(action.get("parent", 0)))
			var dir := String(action.get("dir", ""))
			if parent != null and Fixed.DIRS.has(dir):
				ok = _do_place(parent.x + Fixed.dir_delta_x(dir), parent.y + Fixed.dir_delta_y(dir),
					String(action.get("module", "")))
		"remove":
			ok = _do_remove(int(action.get("module", 0)))
		"toggle":
			ok = _do_toggle(int(action.get("module", 0)), bool(action.get("enabled", true)))
		"commit":
			ok = _do_commit()
		"order":
			ok = _do_order(String(action.get("supplier", "")), action.get("items", {}))
		"return_order":
			ok = _do_return_order(int(action.get("order", 0)))
		"purge":
			ok = _do_purge(int(action.get("module", 0)))
		"invest":
			ok = _do_invest(String(action.get("supplier", "")))
	if ok:
		_recalc_station()
	return ok


## Bir modulu bos bir hucreye koyar. Proje karari (2026-12-04, docs/05): port
## butcesi yoktur; ussun herhangi bir modulune BITISIK her bos hucreye modul
## konabilir ve bitisik her modul bagli sayilir (basincli ciftler tunelle,
## digerleri kafesle). Hepsi ortak havuzu paylasir.
func _do_place(x: int, y: int, def_id: String) -> bool:
	if not can_place(x, y, def_id):
		return false
	var m := StationModule.new()
	m.id = _next_id
	_next_id += 1
	m.def_id = def_id
	m.x = x
	m.y = y
	# Yeni modul once TASARIDIR. Malzeme ancak "Insa Et" dendikten ve fatura
	# karsilandiktan sonra harcanir; boylece tasarlamak bedava, kurmak pahalidir.
	m.state = ModuleState.PLANNED
	if content.get_module(def_id).has_zone():
		m.zone_dir = slipway_dir(x, y)
	modules.append(m)
	_grid[_key(m.x, m.y)] = m.id
	_instance_count[def_id] = int(_instance_count.get(def_id, 0)) + 1
	return true


## Yerlestirme reddinin sebebi. Arayuz bunu oyuncuya okunur bir mesaja cevirir;
## cekirdek metin uretmez.
enum PlaceError {
	OK,
	UNKNOWN,           ## tanimsiz tip ya da kok tipi
	MAX_INSTANCES,     ## tip sinirina ulasildi
	REQUIRES,          ## on kosul modulu yok
	OCCUPIED,          ## hucre dolu
	DETACHED,          ## usse bitisik degil
	INCOMPATIBLE,      ## hicbir komsusuna baglanamaz (docs/08 §2)
	PRESSURE_DETACHED, ## basincli modul basincli govdeye bitismiyor
	BLOCKS_FREE_SIDE,  ## komsunun son bos yanini kapatir (dok, itici, tahliye)
	NO_FREE_SIDE,      ## kendisi bos yan isteyen modul, hucrenin bos yani yok
	IN_BUILD_ZONE,     ## hucre bir kizagin insaat bolgesinde (docs/08 §7)
	SLIPWAY_EDGE,      ## kizak tam bir komsuyla, ussun ucuna konur
	ZONE_BLOCKED,      ## kizagin bolgesine bir modul dusuyor
	ZONE_OVERLAP,      ## kizagin bolgesi baska bir kizagin bolgesiyle cakisiyor
}

## Sokum reddinin sebebi.
enum RemoveError {
	OK,
	UNKNOWN,           ## modul yok
	ROOT,              ## kok modul sokulemez
	SPLITS_STATION,    ## us ikiye bolunur
	SPLITS_PRESSURE,   ## basincli govde ikiye bolunur
}


## Bu tip bu hucreye konabilir mi?
func can_place(x: int, y: int, def_id: String) -> bool:
	return place_error(x, y, def_id) == PlaceError.OK


## Yerlesim kurallari (docs/05 bitisiklik + docs/08 siniflar):
## hucre bos ve en az bir komsuya BAGLANABILIR (izinsiz komsu yan yana durabilir
## ama baglanmaz); basincli modul basincli govdeye baglanir; bos yan isteyen
## modullerin bos yani korunur.
func place_error(x: int, y: int, def_id: String) -> int:
	var d := content.get_module(def_id)
	if d == null or d.is_root:
		return PlaceError.UNKNOWN
	if d.max_instances >= 0 and int(_instance_count.get(def_id, 0)) >= d.max_instances:
		return PlaceError.MAX_INSTANCES
	if d.requires_module != "" and not has_module_type(d.requires_module):
		return PlaceError.REQUIRES
	if _grid.has(_key(x, y)):
		return PlaceError.OCCUPIED
	if zone_owner_at(x, y) != 0:
		return PlaceError.IN_BUILD_ZONE
	var near := neighbors_of(x, y)
	if near.is_empty():
		return PlaceError.DETACHED
	if linked_neighbors(x, y, def_id).is_empty():
		return PlaceError.INCOMPATIBLE
	if d.pressurized:
		var touches := false
		for nid in near:
			if content.get_module(get_module(nid).def_id).pressurized:
				touches = true
		if not touches:
			return PlaceError.PRESSURE_DETACHED
	if d.needs_free_side and near.size() >= Fixed.DIRS.size():
		return PlaceError.NO_FREE_SIDE
	for nid in near:
		var n := get_module(nid)
		if content.get_module(n.def_id).needs_free_side and free_ports(nid).size() <= 1:
			return PlaceError.BLOCKS_FREE_SIDE
	if d.has_zone():
		if near.size() != 1:
			return PlaceError.SLIPWAY_EDGE
		var r := zone_rect(x, y, slipway_dir(x, y), d)
		for m in modules:
			if _rect_has(r, m.x, m.y):
				return PlaceError.ZONE_BLOCKED
		for z in build_zones():
			if _rects_overlap(r, z):
				return PlaceError.ZONE_OVERLAP
	return PlaceError.OK


## Tek komsulu hucreye konan kizagin bolge yonu: komsunun tersi ("" = tek komsu yok).
func slipway_dir(x: int, y: int) -> String:
	var dirs: Array[String] = []
	for dir in Fixed.DIRS:
		if _grid.has(_key(x + Fixed.dir_delta_x(dir), y + Fixed.dir_delta_y(dir))):
			dirs.append(dir)
	if dirs.size() != 1:
		return ""
	return Fixed.dir_opposite(dirs[0])


## Kizagin (x, y) ve yon dir icin insaat bolgesi: { x0, y0, x1, y1 } (uclar dahil).
## Bolge kizagin hemen onunden baslar, boyu dir yonunde, eni ona dik ve ortalidir.
func zone_rect(x: int, y: int, dir: String, d: ContentDb.ModuleDef) -> Dictionary:
	var dx := Fixed.dir_delta_x(dir)
	var dy := Fixed.dir_delta_y(dir)
	var half := d.zone_width / 2
	var ax := x + dx
	var ay := y + dy
	var bx := x + dx * d.zone_length
	var by := y + dy * d.zone_length
	# Dik eksende genislik: yon yataysa y'de, dikeyse x'te.
	if dx != 0:
		return { "x0": mini(ax, bx), "x1": maxi(ax, bx), "y0": y - half, "y1": y + half }
	return { "x0": x - half, "x1": x + half, "y0": mini(ay, by), "y1": maxi(ay, by) }


## Var olan (tasari dahil) butun kizaklarin bolgeleri, modul id sirasinda.
## Her biri zone_rect sozlugu + "module": kizagin id'si.
func build_zones() -> Array:
	var out: Array = []
	for m in modules:
		if m.zone_dir == "":
			continue
		var r := zone_rect(m.x, m.y, m.zone_dir, content.get_module(m.def_id))
		r["module"] = m.id
		out.append(r)
	return out


## Hucre hangi kizagin insaat bolgesinde? (0 = hicbirinin)
func zone_owner_at(x: int, y: int) -> int:
	for z in build_zones():
		if _rect_has(z, x, y):
			return int(z["module"])
	return 0


static func _rect_has(r: Dictionary, x: int, y: int) -> bool:
	return x >= int(r["x0"]) and x <= int(r["x1"]) and y >= int(r["y0"]) and y <= int(r["y1"])


static func _rects_overlap(a: Dictionary, b: Dictionary) -> bool:
	return int(a["x0"]) <= int(b["x1"]) and int(b["x0"]) <= int(a["x1"]) 		and int(a["y0"]) <= int(b["y1"]) and int(b["y0"]) <= int(a["y1"])


## Hucreye bu tip konursa baglanamayacagi ilk komsu (0 = yok). Arayuz,
## neden konamadigini anlatirken ornek olarak kullanir.
func incompatible_neighbor(x: int, y: int, def_id: String) -> int:
	var d := content.get_module(def_id)
	for nid in neighbors_of(x, y):
		if not content.can_link(d, content.get_module(get_module(nid).def_id)):
			return nid
	return 0


## Hucreye bu tip konursa BAGLANACAGI komsular. Yan yana gelen ama izinsiz
## cift baglanmaz: aralarinda ne tunel ne kafes olur, ortak hat da oradan gecmez.
func linked_neighbors(x: int, y: int, def_id: String) -> Array[int]:
	var d := content.get_module(def_id)
	var out: Array[int] = []
	for nid in neighbors_of(x, y):
		if content.can_link(d, content.get_module(get_module(nid).def_id)):
			out.append(nid)
	return out


## Eski bicimle uyumluluk: komsunun verilen yonundeki hucreye konabilir mi?
func can_attach(parent_id: int, dir: String, def_id: String) -> bool:
	var parent := get_module(parent_id)
	if parent == null or not Fixed.DIRS.has(dir):
		return false
	return can_place(parent.x + Fixed.dir_delta_x(dir), parent.y + Fixed.dir_delta_y(dir), def_id)


## Bir hucrenin dolu komsulari (modul id'leri, DIRS sirasinda).
func neighbors_of(x: int, y: int) -> Array[int]:
	var out: Array[int] = []
	for dir in Fixed.DIRS:
		var k := _key(x + Fixed.dir_delta_x(dir), y + Fixed.dir_delta_y(dir))
		if _grid.has(k):
			out.append(int(_grid[k]))
	return out


## Bu tipte bir modul istasyonda var mi? TASARI olanlar da sayilir: oyuncu
## tezgahi ve romorkoru ayni tasarim turunda cizebilmeli, once birini kurup
## sonra otekini eklemeye zorlanmamali.
func has_module_type(def_id: String) -> bool:
	for m in modules:
		if m.def_id == def_id:
			return true
	return false


## Bir modulun bos komsu yonleri.
func free_ports(module_id: int) -> Array[String]:
	var out: Array[String] = []
	var m := get_module(module_id)
	if m == null:
		return out
	for dir in Fixed.DIRS:
		if not _grid.has(_key(m.x + Fixed.dir_delta_x(dir), m.y + Fixed.dir_delta_y(dir))):
			out.append(dir)
	return out


## Kok modul sokulemez. Sokum ussu ikiye bolecekse de sokulemez: istasyon
## hicbir zaman parcalanamaz (kopan parca yorungede suzulurdu). Basincli govde
## de bolunemez: ortadaki basincli modul, uctakiler sokulmeden sokulemez.
func can_remove(module_id: int) -> bool:
	return remove_error(module_id) == RemoveError.OK


func remove_error(module_id: int) -> int:
	var m := get_module(module_id)
	if m == null:
		return RemoveError.UNKNOWN
	var d := content.get_module(m.def_id)
	if d.is_root:
		return RemoveError.ROOT
	if not _stays_connected_without(m, false):
		return RemoveError.SPLITS_STATION
	if d.pressurized and not _stays_connected_without(m, true):
		return RemoveError.SPLITS_PRESSURE
	return RemoveError.OK


## Kokten baslayip `gone` disindaki modullere BAGLANTILAR uzerinden ulasilabiliyor
## mu? Yan yana ama izinsiz komsular baglanti sayilmaz.
## pressurized_only: yalnizca basincli moduller uzerinden yururluk; kalan her
## basincli modul kokun basincli govdesine bagli kalmali.
func _stays_connected_without(gone: StationModule, pressurized_only: bool) -> bool:
	var root: StationModule = null
	for m in modules:
		if m != gone and content.get_module(m.def_id).is_root:
			root = m
			break
	if root == null:
		return false
	var seen := { root.id: true }
	var queue: Array = [root]
	while not queue.is_empty():
		var c: StationModule = queue.pop_back()
		for nid in neighbors_of(c.x, c.y):
			if nid == gone.id or seen.has(nid):
				continue
			if not content.can_link(content.get_module(c.def_id), content.get_module(get_module(nid).def_id)):
				continue
			if pressurized_only and not content.get_module(get_module(nid).def_id).pressurized:
				continue
			seen[nid] = true
			queue.append(get_module(nid))
	var expected := 0
	for m in modules:
		if m == gone:
			continue
		if not pressurized_only or content.get_module(m.def_id).pressurized:
			expected += 1
	return seen.size() == expected


func _do_remove(module_id: int) -> bool:
	if not can_remove(module_id):
		return false
	var m := get_module(module_id)
	for i in modules.size():
		if modules[i].id == module_id:
			modules.remove_at(i)
			break
	_grid.erase(_key(m.x, m.y))
	_instance_count[m.def_id] = int(_instance_count.get(m.def_id, 1)) - 1

	# Yapi taslari TAM iade edilir. Skor = sure oldugu icin bedel zaten zamandir;
	# malzemeden ayrica kesmek "kur, sok, yeniden kur" denemelerini cezalandirir
	# ve speedrun oyununda tam istenmeyen sey odur.
	# Not: depo kapasitesi yetmiyorsa tasan kisim kaybolur (_recalc_station kirpar).
	if m.is_paid():
		var d := content.get_module(m.def_id)
		for rid in d.cost.keys():
			store[rid] = int(store.get(rid, 0)) + int(d.cost[rid])
	return true


func _do_toggle(module_id: int, enabled: bool) -> bool:
	var m := get_module(module_id)
	if m == null:
		return false
	m.enabled = enabled
	# Kapatmak iskeleyi ANINDA birakir: lojistik surec adimindan once islediginden
	# aksi halde kapali modul limani bir tick daha kilitli tutardi.
	if not enabled:
		m.running = false
		_release_berth(m)
	return true


## Tasarimi onaylar: butun PLANNED moduller malzeme kuyruguna girer.
func _do_commit() -> bool:
	var changed := false
	for m in modules:
		if m.state == ModuleState.PLANNED:
			m.state = ModuleState.AWAITING
			changed = true
	return changed


func _do_order(supplier_id: String, raw_items: Variant) -> bool:
	var s := content.get_supplier(supplier_id)
	if s == null or not (raw_items is Dictionary) or not is_supplier_open(supplier_id):
		return false
	# Kalemler deterministik sirada saklanir: sozluk sirasina guvenilmez.
	var items := {}
	var keys: Array = (raw_items as Dictionary).keys()
	keys.sort()
	for k in keys:
		var amount := int((raw_items as Dictionary)[k])
		if amount > 0:
			items[String(k)] = amount
	if items.is_empty():
		return false
	var cost := content.order_cost(supplier_id, items)
	if cost < 0 or cost > credits:
		return false
	# Roketin tasima kapasitesi: asan siparis hic verilemez.
	if s.max_payload > 0 and content.order_payload(items) > s.max_payload:
		return false

	credits -= cost
	var o := Order.new()
	o.id = _next_order_id
	_next_order_id += 1
	o.supplier_id = supplier_id
	o.items = items
	o.cost = cost
	o.arrive_tick = tick + s.transit_ticks
	o.state = OrderState.TRANSIT
	orders.append(o)
	return true


## Tek seferlik yatirimla bir tedarik hattini acar (docs/09). Pencere acik
## olmali, hat zaten acik olmamali, bedel karsilanabilmeli.
func _do_invest(supplier_id: String) -> bool:
	var s := content.get_supplier(supplier_id)
	if s == null or is_supplier_open(supplier_id):
		return false
	var cost := s.invest_cost_at(tick)
	if cost < 0 or cost > credits:
		return false
	credits -= cost
	unlocked[supplier_id] = true
	return true


## Tedarikciye siparis verilebilir mi?
func is_supplier_open(supplier_id: String) -> bool:
	var s := content.get_supplier(supplier_id)
	if s == null:
		return false
	return not s.needs_invest() or unlocked.has(supplier_id)


## Su anki yatirim bedeli; pencere acilmadiysa -1, hat aciksa 0.
func invest_cost(supplier_id: String) -> int:
	var s := content.get_supplier(supplier_id)
	if s == null:
		return -1
	if is_supplier_open(supplier_id):
		return 0
	return s.invest_cost_at(tick)


## Ortak stoktaki akiskanlari uzaya bosaltir: modulun DEPOLADIGI ya da
## URETTIGI kaynaklar. Yapi taslari dokulmez — onlar kargodur, tikanma sebebi
## degildir.
##
## Kilitlenmenin ELLE cozumu budur. Geri basinc zinciri durdurdugunda oyuncu
## tanki bosaltip yeniden baslatabilir; bedeli kaynagin tamamen kaybidir.
## Tahliye modulu bu isi surekli ve otomatik yapar — bu dugme acil valftir.
func _do_purge(module_id: int) -> bool:
	var m := get_module(module_id)
	if m == null or not m.is_built():
		return false
	var d := content.get_module(m.def_id)
	var targets := {}
	for rid in d.storage.keys():
		targets[String(rid)] = true
	if d.has_process():
		for rid in d.process.outputs.keys():
			targets[String(rid)] = true

	var keys: Array = targets.keys()
	keys.sort()
	var dumped := false
	for rid in keys:
		if content.block_order.has(rid):
			continue
		if int(store.get(rid, 0)) <= 0:
			continue
		store[rid] = 0
		dumped = true
	return dumped


## Bir modulun bosaltabilecegi akiskanlar. Arayuz dugmeyi buna gore gosterir.
func purgeable(module_id: int) -> Array[String]:
	var out: Array[String] = []
	var m := get_module(module_id)
	if m == null or not m.is_built():
		return out
	var d := content.get_module(m.def_id)
	var targets := {}
	for rid in d.storage.keys():
		targets[String(rid)] = true
	if d.has_process():
		for rid in d.process.outputs.keys():
			targets[String(rid)] = true
	var keys: Array = targets.keys()
	keys.sort()
	for rid in keys:
		if content.block_order.has(rid):
			continue
		if int(store.get(rid, 0)) > 0:
			out.append(String(rid))
	return out


## Inemeyen bir siparisi geri gonderir. Yalnizca HENUZ INMEMIS malin bedelinin
## yarisi geri alinir, kargo ucreti hic — depo kapasitesini yanlis planlamanin
## bedeli budur. Inmis mal sayilmaz: yoksa fazla ismarlayip neredeyse hepsini
## indirdikten sonra iade etmek kazandirirdi.
func _do_return_order(order_id: int) -> bool:
	for i in orders.size():
		if orders[i].id != order_id:
			continue
		credits += return_refund(order_id)
		orders.remove_at(i)
		return true
	return false


## Siparis iade edilirse geri gelecek kredi; siparis yoksa 0.
func return_refund(order_id: int) -> int:
	for o in orders:
		if o.id != order_id:
			continue
		var s := content.get_supplier(o.supplier_id)
		var goods := content.order_cost(o.supplier_id, o.items)
		if s == null or goods < 0:
			return 0
		return maxi(goods - s.cargo_fee, 0) / 2
	return 0


## Dokta bosaltamadan bekleyen (limani kilitleyen) ilk siparis; yoksa null.
func stuck_order() -> Order:
	if not port_locked:
		return null
	for o in orders:
		if o.state == OrderState.BERTHED and o.remaining() > 0:
			return o
	return null


# ------------------------------------------------------------------- tick ---

## Simulasyonu bir tick ilerletir. delta ALMAZ: gercek zaman yalnizca sunum
## katmaninda, tick arasi gorsel interpolasyon icin kullanilir.
func step() -> void:
	tick += 1
	sunlit = Fixed.is_sunlit(tick)
	_recalc_station()
	_step_logistics()
	_step_builds()
	_step_systems()
	_step_altitude()


func run_ticks(count: int) -> void:
	for _i in count:
		step()


## Kurulu modullerden turetilen toplamlar. Her tick yeniden hesaplanir ki
## sokme/ekleme sonrasi durum tutarsiz kalmasin.
func _recalc_station() -> void:
	store_capacity.clear()
	battery_capacity = 0
	heat_capacity = 0
	var mass := 0
	for m in modules:
		if m.is_built():
			mass += content.get_module(m.def_id).mass
	station_mass = maxi(mass, 1)
	for m in modules:
		if not m.is_built() or not m.enabled:
			continue
		var d := content.get_module(m.def_id)
		for rid in d.storage.keys():
			store_capacity[rid] = int(store_capacity.get(rid, 0)) + int(d.storage[rid])
		battery_capacity += d.battery_capacity
		heat_capacity += d.heat_reject
	battery_charge = mini(battery_charge, battery_capacity)
	# Kapasite dusunce tasan stok kaybolur (tank sokuldu, icindeki gitti).
	for rid in store.keys():
		store[rid] = mini(int(store[rid]), capacity_of(rid))


func capacity_of(resource_id: String) -> int:
	return int(store_capacity.get(resource_id, 0))


func _step_builds() -> void:
	# 1) Malzemesi tamamlanan tasarilar insaata gecer. KISMI TEDARIK: her modul
	#    KENDI faturasi karsilandiginda baslar. Aksi halde tek eksik elektronik
	#    butun tasarimi dondurur ve bu can sikici olur.
	for m in modules:
		if m.state != ModuleState.AWAITING:
			continue
		var d := content.get_module(m.def_id)
		if not _can_afford_build(d):
			continue
		for rid in d.cost.keys():
			store[rid] = int(store.get(rid, 0)) - int(d.cost[rid])
		m.state = ModuleState.BUILDING if d.build_ticks > 0 else ModuleState.IDLE

	# 2) Tersane kapasitesi: ayni anda yalnizca N insaat ilerler.
	var slots := content.scenario.base_build_slots
	for m in modules:
		if m.is_built() and m.enabled:
			slots += content.get_module(m.def_id).build_slots
	for m in modules:
		if slots <= 0:
			break
		if m.state != ModuleState.BUILDING:
			continue
		m.build_progress += 1
		slots -= 1
		if m.build_progress >= content.get_module(m.def_id).build_ticks:
			m.state = ModuleState.IDLE


func _can_afford_build(d: ContentDb.ModuleDef) -> bool:
	for rid in d.cost.keys():
		if int(store.get(rid, 0)) < int(d.cost[rid]):
			return false
	return true


## Siparislerin yolculugu: transit -> dok bekleme -> bosaltma.
##
## Depo doluysa kargo dokta bekler ve o dok KILITLI kalir; arkadaki siparisler
## de inemez. Depo kapasitesi boylece bir sayidan zamanlama problemine doner.
func _step_logistics() -> void:
	port_locked = false
	var occupied := _occupied_berths()

	var done: Array[int] = []
	for o in orders:
		if o.state == OrderState.TRANSIT:
			if tick >= o.arrive_tick:
				o.state = OrderState.WAITING_BERTH
			else:
				continue
		if o.state == OrderState.WAITING_BERTH:
			var berth := _find_free_berth(occupied)
			if berth == 0:
				continue
			o.state = OrderState.BERTHED
			o.berth_module = berth
			occupied[berth] = true
		# Bosaltma: sigan kadari aktarilir, gerisi dokta bekler.
		var keys: Array = o.items.keys()
		keys.sort()
		var moved := false
		for rid in keys:
			var remaining := int(o.items[rid])
			if remaining <= 0:
				continue
			var space := capacity_of(rid) - int(store.get(rid, 0))
			var amount := mini(remaining, maxi(space, 0))
			if amount <= 0:
				continue
			store[rid] = int(store.get(rid, 0)) + amount
			o.items[rid] = remaining - amount
			moved = true
		if o.remaining() <= 0:
			done.append(o.id)
		elif not moved:
			port_locked = true

	for oid in done:
		for i in orders.size():
			if orders[i].id == oid:
				orders.remove_at(i)
				break


## Cevrim baslarken iskele tutar. Basarisizsa modul hic baslamaz — yarim
## kalmis bir transfer iskeleyi bosuna kilitlemesin.
func _claim_berth(m: StationModule) -> bool:
	if m.berth_id != 0:
		return true
	var berth := _find_free_berth(_occupied_berths())
	if berth == 0:
		return false
	m.berth_id = berth
	return true


## Iskeleyi birakir. Cevrim bitince, modul kapatilinca ya da sokulunce cagrilir;
## aksi halde kapali bir modul limani sonsuza dek kilitli tutardi.
func _release_berth(m: StationModule) -> void:
	m.berth_id = 0


## O an dolu iskeleler: hem yanasmis kargo, hem cevrimi suren satis modulu.
## Ikisi ayni havuzdan beslenir — iskele bu yuzden gercek bir kitliktir.
func _occupied_berths() -> Dictionary:
	var occupied := {}
	for o in orders:
		if o.state == OrderState.BERTHED:
			occupied[o.berth_module] = true
	for m in modules:
		if m.berth_id != 0:
			occupied[m.berth_id] = true
	return occupied


func _find_free_berth(occupied: Dictionary) -> int:
	for m in modules:
		if not m.is_built() or not m.enabled:
			continue
		if content.get_module(m.def_id).berths <= 0:
			continue
		if not occupied.has(m.id):
			return m.id
	return 0


## Guc, isi ve uretim tek fazda cozulur cunku birbirlerine bagimlidirlar.
## Bu tick uretilenler produced sozlugune yazilir.
func _step_systems() -> void:
	# 1) Taban yukler ve kapasiteler
	power_generated = 0
	heat_generated = 0
	var base_use := 0
	var battery_rate := 0
	for m in modules:
		if not m.is_built() or not m.enabled:
			continue
		var d := content.get_module(m.def_id)
		if sunlit:
			power_generated += d.power_solar
		base_use += d.power_use
		heat_generated += d.heat_out
		battery_rate += d.battery_rate

	# 2) Guc butcesi: uretim + bataryadan bu tick cekilebilecek
	var budget := power_generated + mini(battery_charge, battery_rate)
	power_used = 0
	brownout = false
	if budget >= base_use:
		budget -= base_use
		power_used += base_use
	else:
		# Taban yuk bile karsilanamiyorsa istasyon karartmaya duser.
		power_used += budget
		budget = 0
		brownout = true

	# 3) Isi butcesi: taban isi once atilir
	var heat_budget := heat_capacity - heat_generated
	overheat = heat_budget < 0
	if overheat:
		heat_budget = 0

	# 4) Surecler, modul id sirasinda -> deterministik tahsis
	produced = {}
	power_limited = false
	heat_limited = false
	for m in modules:
		if not m.is_built():
			continue
		var d := content.get_module(m.def_id)
		if not d.has_process():
			m.state = ModuleState.RUNNING if (m.enabled and _passive_active(d)) else ModuleState.IDLE
			continue
		if not m.enabled:
			m.state = ModuleState.IDLE
			m.running = false
			_release_berth(m)
			continue
		if brownout or overheat:
			_stall(m, StallReason.BLACKOUT if brownout else StallReason.OVERHEAT)
			continue

		var p := d.process
		if not m.running:
			var blocker := _start_blocker(p)
			if blocker == StallReason.NONE:
				_consume_inputs(p)
				m.running = true
				m.cycle_progress = 0
			else:
				_stall(m, blocker)
				continue

		var need := p.energy_per_tick()
		if need > budget:
			power_limited = true
			_stall(m, StallReason.POWER)
			continue
		if p.heat_per_tick > heat_budget:
			heat_limited = true
			_stall(m, StallReason.HEAT)
			continue
		# Tanker yalnizca BITIS tick'inde yanasir. Cevrim boyunca tutsaydi liman
		# surekli dolu kalir, kargo hic inemezdi. Yer yoksa yuk bekler, kaybolmaz.
		if d.needs_berth and m.cycle_progress + 1 >= p.cycle_ticks and not _claim_berth(m):
			_stall(m, StallReason.NO_BERTH)
			continue

		m.stall_reason = StallReason.NONE
		budget -= need
		power_used += need
		heat_budget -= p.heat_per_tick
		heat_generated += p.heat_per_tick
		m.cycle_progress += 1
		m.state = ModuleState.RUNNING
		if m.cycle_progress >= p.cycle_ticks:
			for rid in p.outputs.keys():
				var amount := int(p.outputs[rid])
				store[rid] = int(store.get(rid, 0)) + amount
				produced[rid] = int(produced.get(rid, 0)) + amount
			credits += p.credits_per_cycle
			m.running = false
			m.cycle_progress = 0
			_release_berth(m)

	# 5) Batarya dengelemesi
	var net := power_generated - power_used
	if net >= 0:
		battery_charge = mini(battery_capacity, battery_charge + mini(net, battery_rate))
	else:
		battery_charge = maxi(0, battery_charge + net)


## Sureci olmayan modullerden hangileri "calisiyor" sayilir (gosterim icin).
func _passive_active(d: ContentDb.ModuleDef) -> bool:
	if d.is_generator():
		return sunlit
	return d.heat_reject > 0 or d.battery_capacity > 0 or d.build_slots > 0


func _stall(m: StationModule, reason: int) -> void:
	m.state = ModuleState.STALLED
	m.stall_reason = reason


## Cevrimin baslamasini ENGELLEYEN sebep; engel yoksa StallReason.NONE.
func _start_blocker(p: ContentDb.ProcessDef) -> int:
	for rid in p.inputs.keys():
		if int(store.get(rid, 0)) < int(p.inputs[rid]):
			return StallReason.INPUT
	# Ortak stokta yer yoksa cevrim baslamaz -> geri basinc (backpressure).
	# Oksijen fazlasi gerilimi buradan dogar.
	for rid in p.outputs.keys():
		if int(store.get(rid, 0)) + int(p.outputs[rid]) > capacity_of(rid):
			return StallReason.OUTPUT_FULL
	return StallReason.NONE


func _consume_inputs(p: ContentDb.ProcessDef) -> void:
	for rid in p.inputs.keys():
		store[rid] = int(store.get(rid, 0)) - int(p.inputs[rid])


## Referans kutle icin yazilmis bir irtifa degisimini gercek kutleye olcekler
## (yuvarlayarak). Kutle iki yonde de ayni oranda etki ettigi icin irtifayi
## korumanin yakit bedeli kutleden bagimsiz kalir; fizikte de boyledir.
func _mass_scaled(meters_at_reference: int) -> int:
	var ref := content.scenario.reference_mass
	return Fixed.div_floor(meters_at_reference * ref + station_mass / 2, station_mass)


## Atmosferik surukleme LEO'ya ozgudur: istasyon irtifa kaybeder ve buyudukce
## (panel/radyator alani arttikca) daha hizli kaybeder. Iticiler bunu yakit
## yakarak telafi eder — urettigin sey ayni zamanda tukettigin sey olur.
func _step_altitude() -> void:
	var s := content.scenario
	var area := s.base_drag
	var mass := 0
	for m in modules:
		if m.is_built():
			var d := content.get_module(m.def_id)
			area += d.drag_area
			mass += d.mass
	station_mass = maxi(mass, 1)
	# Surukleme kuvveti alana, ondan dogan yavaslama kutleye baglidir.
	drag_per_tick = _mass_scaled(s.drag_factor * area)
	altitude = maxi(0, altitude - drag_per_tick)

	for m in modules:
		if not m.is_built() or not m.enabled:
			continue
		var d := content.get_module(m.def_id)
		if d.thrust_altitude <= 0:
			continue
		if altitude >= s.thrust_setpoint:
			m.state = ModuleState.IDLE
			continue
		var fuel := ContentDb.THRUST_RESOURCE
		if int(store.get(fuel, 0)) < d.thrust_propellant:
			_stall(m, StallReason.NO_FUEL)
			continue
		store[fuel] = int(store.get(fuel, 0)) - d.thrust_propellant
		# Ayni itki agir istasyonu daha az yukseltir.
		altitude += _mass_scaled(d.thrust_altitude)
		m.state = ModuleState.RUNNING
		m.stall_reason = StallReason.NONE


# ------------------------------------------------------------- sorgulamalar ---

func get_module(module_id: int) -> StationModule:
	for m in modules:
		if m.id == module_id:
			return m
	return null


func module_at(x: int, y: int) -> StationModule:
	var id: int = int(_grid.get(_key(x, y), 0))
	return null if id == 0 else get_module(id)


func instance_count(def_id: String) -> int:
	return int(_instance_count.get(def_id, 0))


func amount_of(resource_id: String) -> int:
	return int(store.get(resource_id, 0))


## Onaylanmis ama henuz malzemesi gelmemis modullerin toplam faturasi.
func pending_bill() -> Dictionary:
	var bill := {}
	for m in modules:
		if m.state != ModuleState.AWAITING:
			continue
		var d := content.get_module(m.def_id)
		for rid in d.cost.keys():
			bill[rid] = int(bill.get(rid, 0)) + int(d.cost[rid])
	return bill


## Faturanin stokla karsilanamayan kismi — siparis dugmesi bunu ismarlar.
## Yolda olan siparisler de dusulur, yoksa oyuncu ayni malzemeyi iki kez alir.
func shortfall() -> Dictionary:
	var need := pending_bill()
	for o in orders:
		for rid in o.items.keys():
			if need.has(rid):
				need[rid] = int(need[rid]) - int(o.items[rid])
	var out := {}
	for rid in content.block_order:
		var missing := int(need.get(rid, 0)) - int(store.get(rid, 0))
		if missing > 0:
			out[rid] = missing
	return out


func planned_count() -> int:
	var n := 0
	for m in modules:
		if m.state == ModuleState.PLANNED:
			n += 1
	return n


func awaiting_count() -> int:
	var n := 0
	for m in modules:
		if m.state == ModuleState.AWAITING:
			n += 1
	return n


func berth_total() -> int:
	var n := 0
	for m in modules:
		if m.is_built() and m.enabled:
			n += content.get_module(m.def_id).berths
	return n


## Yorunge dongusunde bir sonraki golge/isik gecisine kalan tick.
func ticks_to_orbit_change() -> int:
	var phase := tick % Fixed.ORBIT_TICKS
	if phase < Fixed.ORBIT_SUNLIT_TICKS:
		return Fixed.ORBIT_SUNLIT_TICKS - phase
	return Fixed.ORBIT_TICKS - phase


func _key(x: int, y: int) -> String:
	return "%d:%d" % [x, y]


## Durumun bagimsiz bir kopyasi. Sunum katmani tasarim modunda taslaklari
## bunun uzerinde dener: gercek kosuya dokunmadan "bu modul buraya takilir mi?"
## sorusu, kurallarin TEK sahibi olan bu siniftan cevaplanir. Kopya ayni
## eylemlerle ayni kimlikleri uretir; kabulde eylemler gercek kosuya aynen uygulanir.
##
## Kopya kayit bicimi uzerinden kurulur: durum alanlarinin listesi tek yerde
## (to_dict) durur, kopya ile kayit birbirinden ayrisamaz.
func clone() -> Sim:
	return Sim.from_dict(content, to_dict())


# ------------------------------------------------------------------- kayit ---

## Durum kaydinin bicim surumu. Alan EKLEMEK surum artirmaz: from_dict eksik
## alana yeni kosunun degerini verir. Bir alanin ANLAMI degisirse artar ve
## eski kayitlar reddedilir.
const STATE_VERSION := 1

## Simulasyonun tam durumu, yalnizca int / bool / String / Array / Dictionary
## ile. Anahtarlar degisken adlaridir; tests/test_save.gd her durum
## degiskeninin burada oldugunu dogrular. Icerik (ContentDb) kayda girmez:
## yukleyen taraf kendi icerigini verir.
func to_dict() -> Dictionary:
	var mods: Array = []
	for m in modules:
		mods.append({
			"id": m.id,
			"def_id": m.def_id,
			"x": m.x,
			"y": m.y,
			"state": m.state,
			"stall_reason": m.stall_reason,
			"build_progress": m.build_progress,
			"cycle_progress": m.cycle_progress,
			"running": m.running,
			"enabled": m.enabled,
			"berth_id": m.berth_id,
			"zone_dir": m.zone_dir,
		})
	var ords: Array = []
	for o in orders:
		ords.append({
			"id": o.id,
			"supplier_id": o.supplier_id,
			"items": o.items.duplicate(),
			"cost": o.cost,
			"arrive_tick": o.arrive_tick,
			"state": o.state,
			"berth_module": o.berth_module,
		})
	return {
		"version": STATE_VERSION,
		"rng": rng.get_state(),
		"tick": tick,
		"modules": mods,
		"_grid": _grid.duplicate(),
		"_next_id": _next_id,
		"_instance_count": _instance_count.duplicate(),
		"store": store.duplicate(),
		"store_capacity": store_capacity.duplicate(),
		"credits": credits,
		"orders": ords,
		"_next_order_id": _next_order_id,
		"port_locked": port_locked,
		"power_generated": power_generated,
		"power_used": power_used,
		"battery_charge": battery_charge,
		"battery_capacity": battery_capacity,
		"brownout": brownout,
		"heat_generated": heat_generated,
		"heat_capacity": heat_capacity,
		"overheat": overheat,
		"power_limited": power_limited,
		"heat_limited": heat_limited,
		"altitude": altitude,
		"drag_per_tick": drag_per_tick,
		"station_mass": station_mass,
		"sunlit": sunlit,
		"produced": produced.duplicate(),
		"unlocked": _sorted_keys(unlocked),
	}


## to_dict() ciktisindan durumu kurar. Deger JSON'dan gelmis olabilir (sayilar
## orada ondalikli okunur), bu yuzden her alan acikca tamsayiya cevrilir.
## Surum tutmuyorsa ya da kayittaki bir modul tipi icerikte yoksa null doner:
## yarim kurulmus bir simulasyon sessizce yanlis oynar.
static func from_dict(content_db: ContentDb, d: Dictionary) -> Sim:
	if int(d.get("version", 0)) != STATE_VERSION:
		return null
	var s := Sim.new(content_db)
	s.rng.set_state(int(d.get("rng", s.rng.get_state())))
	s.tick = int(d.get("tick", s.tick))
	if d.has("modules"):
		s.modules = []
		for e in d["modules"]:
			var def_id := String(e.get("def_id", ""))
			if content_db.get_module(def_id) == null:
				return null
			var m := StationModule.new()
			m.id = int(e.get("id", 0))
			m.def_id = def_id
			m.x = int(e.get("x", 0))
			m.y = int(e.get("y", 0))
			m.state = int(e.get("state", ModuleState.PLANNED))
			m.stall_reason = int(e.get("stall_reason", StallReason.NONE))
			m.build_progress = int(e.get("build_progress", 0))
			m.cycle_progress = int(e.get("cycle_progress", 0))
			m.running = bool(e.get("running", false))
			m.enabled = bool(e.get("enabled", true))
			m.berth_id = int(e.get("berth_id", 0))
			m.zone_dir = String(e.get("zone_dir", ""))
			s.modules.append(m)
	if d.has("_grid"):
		s._grid = _int_map(d["_grid"])
	s._next_id = int(d.get("_next_id", s._next_id))
	if d.has("_instance_count"):
		s._instance_count = _int_map(d["_instance_count"])
	if d.has("store"):
		s.store = _int_map(d["store"])
	if d.has("store_capacity"):
		s.store_capacity = _int_map(d["store_capacity"])
	s.credits = int(d.get("credits", s.credits))
	if d.has("orders"):
		s.orders = []
		for e in d["orders"]:
			var o := Order.new()
			o.id = int(e.get("id", 0))
			o.supplier_id = String(e.get("supplier_id", ""))
			o.items = _int_map(e.get("items", {}))
			o.cost = int(e.get("cost", 0))
			o.arrive_tick = int(e.get("arrive_tick", 0))
			o.state = int(e.get("state", OrderState.TRANSIT))
			o.berth_module = int(e.get("berth_module", 0))
			s.orders.append(o)
	s._next_order_id = int(d.get("_next_order_id", s._next_order_id))
	s.port_locked = bool(d.get("port_locked", s.port_locked))
	s.power_generated = int(d.get("power_generated", s.power_generated))
	s.power_used = int(d.get("power_used", s.power_used))
	s.battery_charge = int(d.get("battery_charge", s.battery_charge))
	s.battery_capacity = int(d.get("battery_capacity", s.battery_capacity))
	s.brownout = bool(d.get("brownout", s.brownout))
	s.heat_generated = int(d.get("heat_generated", s.heat_generated))
	s.heat_capacity = int(d.get("heat_capacity", s.heat_capacity))
	s.overheat = bool(d.get("overheat", s.overheat))
	s.power_limited = bool(d.get("power_limited", s.power_limited))
	s.heat_limited = bool(d.get("heat_limited", s.heat_limited))
	s.altitude = int(d.get("altitude", s.altitude))
	s.drag_per_tick = int(d.get("drag_per_tick", s.drag_per_tick))
	s.station_mass = int(d.get("station_mass", s.station_mass))
	s.sunlit = bool(d.get("sunlit", s.sunlit))
	s.produced = _int_map(d.get("produced", {}))
	for sid in d.get("unlocked", []):
		if content_db.get_supplier(String(sid)) != null:
			s.unlocked[String(sid)] = true
	return s


## Sozluk anahtarlari sirali dizi olarak: kayit ve parmak izi deterministik kalsin.
static func _sorted_keys(src: Dictionary) -> Array:
	var keys: Array = []
	for k in src.keys():
		keys.append(String(k))
	keys.sort()
	return keys


static func _int_map(src: Dictionary) -> Dictionary:
	var out := {}
	for k in src.keys():
		out[String(k)] = int(src[k])
	return out


## Determinizm testleri icin durumun bit-birebir parmak izi. to_dict() uzerinden
## kurulur: kayda giren her alan parmak izine de girer, ikisi ayrisamaz.
func fingerprint() -> String:
	return _canon(to_dict())


## Sirali anahtarlarla kararli metin. Dictionary'nin kendi str() ciktisi ekleme
## sirasina baglidir; ayni durum farkli sirayla kurulmus olabilir.
static func _canon(v: Variant) -> String:
	if v is Dictionary:
		var keys: Array = v.keys()
		keys.sort()
		var parts: Array[String] = []
		for k in keys:
			parts.append("%s=%s" % [k, _canon(v[k])])
		return "{" + ",".join(parts) + "}"
	if v is Array:
		var items: Array[String] = []
		for e in v:
			items.append(_canon(e))
		return "[" + ",".join(items) + "]"
	if v is bool:
		return "1" if v else "0"
	return str(v)
