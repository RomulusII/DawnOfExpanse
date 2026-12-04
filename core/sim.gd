class_name Sim
extends RefCounted
## [1] Deterministik tick simulasyonu — yorunge istasyonu modeli.
##
## Bu sinif motora hicbir bicimde bagimli degildir: sahne, render, girdi, dosya IO
## ve kayan nokta kullanmaz. Girdi = (seed, eylem listesi); cikti = (durum, skor).
## Ayni girdi her platformda bit-birebir ayni ciktiyi vermek zorundadir.
##
## MODEL: Istasyon bir izgara uzerinde modullerden olusur. Moduller portlarindan
## birbirine tutunur. Fiziksel olarak bagli olan her sey ORTAK HATTI paylasir —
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
	## Baglanti agaci: her modulun tam bir ebeveyni vardir (kok haric).
	## Bitisiklik tek basina baglanti sayilmaz — boylece port butcesi kazara
	## olusan halkalarla bozulmaz ve yapi her zaman bagli bir agac kalir.
	var parent_id: int = 0
	var child_count: int = 0
	var state: int = ModuleState.PLANNED
	var stall_reason: int = StallReason.NONE
	var build_progress: int = 0
	var cycle_progress: int = 0
	var running: bool = false
	var enabled: bool = true
	## Cevrim boyunca tutulan iskelenin modul id'si (0 = tutmuyor). Cevrim
	## bitene kadar birakilmaz: yanasmis tanker kargonun yerini kapar.
	var berth_id: int = 0

	func is_built() -> bool:
		return state >= ModuleState.IDLE

	## Malzemesi odenmis mi? Odenmemis modul sokulurse iade de olmaz.
	func is_paid() -> bool:
		return state >= ModuleState.BUILDING

	func connection_count() -> int:
		return child_count + (1 if parent_id != 0 else 0)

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
var sunlit: bool = true

## Zafer takibi
var won: bool = false
var win_tick: int = -1
var _prod_window: Array[int] = []
var _prod_window_sum: int = 0
var _sustain: int = 0


func _init(content_db: ContentDb) -> void:
	content = content_db
	rng = DetRng.new(content.scenario.seed_value)
	_prod_window.resize(Fixed.TICKS_PER_HOUR)
	_prod_window.fill(0)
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
	_spawn_built(root_id, 0, 0, 0)
	var host := get_module(1)
	for mid in content.module_order:
		var d := content.get_module(mid)
		if not d.starts_built or d.is_root:
			continue
		# Kok modulun ilk bos portuna yerlestirilir.
		for dir in Fixed.DIRS:
			var nx := Fixed.dir_delta_x(dir)
			var ny := Fixed.dir_delta_y(dir)
			if _grid.has(_key(nx, ny)) or free_port_count(host) <= 0:
				continue
			_spawn_built(mid, nx, ny, host.id)
			host.child_count += 1
			break


func _spawn_built(def_id: String, x: int, y: int, parent_id: int) -> void:
	var m := StationModule.new()
	m.id = _next_id
	_next_id += 1
	m.def_id = def_id
	m.x = x
	m.y = y
	m.parent_id = parent_id
	m.state = ModuleState.IDLE
	modules.append(m)
	_grid[_key(x, y)] = m.id
	_instance_count[def_id] = int(_instance_count.get(def_id, 0)) + 1


# ---------------------------------------------------------------- eylemler ---

## Bir oyuncu eylemini uygular. Basarisizsa false doner ve durum degismez.
func apply_action(action: Dictionary) -> bool:
	var ok := false
	match String(action.get("type", "")):
		"attach":
			ok = _do_attach(int(action.get("parent", 0)), String(action.get("dir", "")),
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
	if ok:
		# Zafer sifir oyuncu mudahalesi gerektirir: her eylem sayaci sifirlar.
		_sustain = 0
		_recalc_station()
	return ok


## Bir modulu, ebeveynin verilen yonundeki portuna tutturur.
## Uc kosul birden saglanmalidir: ebeveynde o yonde bos port, yeni modulde
## karsi yonde port, ve hedef hucrenin bos olmasi.
func _do_attach(parent_id: int, dir: String, def_id: String) -> bool:
	var parent := get_module(parent_id)
	if parent == null or not Fixed.DIRS.has(dir):
		return false
	var d := content.get_module(def_id)
	if d == null or d.is_root:
		return false
	if d.max_instances >= 0 and int(_instance_count.get(def_id, 0)) >= d.max_instances:
		return false
	if not can_attach(parent_id, dir, def_id):
		return false

	var m := StationModule.new()
	m.id = _next_id
	_next_id += 1
	m.def_id = def_id
	m.x = parent.x + Fixed.dir_delta_x(dir)
	m.y = parent.y + Fixed.dir_delta_y(dir)
	m.parent_id = parent.id
	# Yeni modul once TASARIDIR. Malzeme ancak "Insa Et" dendikten ve fatura
	# karsilandiktan sonra harcanir; boylece tasarlamak bedava, kurmak pahalidir.
	m.state = ModuleState.PLANNED
	parent.child_count += 1
	modules.append(m)
	_grid[_key(m.x, m.y)] = m.id
	_instance_count[def_id] = int(_instance_count.get(def_id, 0)) + 1
	return true


func can_attach(parent_id: int, dir: String, def_id: String) -> bool:
	var parent := get_module(parent_id)
	var d := content.get_module(def_id)
	if parent == null or d == null or not Fixed.DIRS.has(dir):
		return false
	if d.requires_module != "" and not has_module_type(d.requires_module):
		return false
	if not expandable_dirs(parent).has(dir):
		return false
	var tx := parent.x + Fixed.dir_delta_x(dir)
	var ty := parent.y + Fixed.dir_delta_y(dir)
	if _grid.has(_key(tx, ty)):
		return false
	return _chain_fits(parent, def_id)


## Bu tipte bir modul istasyonda var mi? TASARI olanlar da sayilir: oyuncu
## tezgahi ve romorkoru ayni tasarim turunda cizebilmeli, once birini kurup
## sonra otekini eklemeye zorlanmamali.
func has_module_type(def_id: String) -> bool:
	for m in modules:
		if m.def_id == def_id:
			return true
	return false


func free_port_count(m: StationModule) -> int:
	return content.get_module(m.def_id).port_count - m.connection_count()


## Bir modulun port butcesinin izin verdigi yonler — hucre dolulugundan
## BAGIMSIZ. Dogrusal moduller yalnizca ebeveynden gelen yonun karsisina
## uzar: guc ve isi kollari duz kalir, dallanma omurgaya aittir.
func expandable_dirs(m: StationModule) -> Array[String]:
	var out: Array[String] = []
	if free_port_count(m) <= 0:
		return out
	var d := content.get_module(m.def_id)
	if d.linear and m.parent_id != 0:
		var p := get_module(m.parent_id)
		if p != null:
			var away := Fixed.dir_from_delta(m.x - p.x, m.y - p.y)
			if away != "":
				out.append(away)
			return out
	for dir in Fixed.DIRS:
		out.append(dir)
	return out


## Kol uzunlugu siniri: ayni tipten kac modul arka arkaya dizilebilir.
## Sinirsiz olsaydi tek bir omurga portundan bitimsiz panel dizisi cikardi ve
## port butcesi anlamini yitirirdi.
func _chain_fits(parent: StationModule, def_id: String) -> bool:
	var d := content.get_module(def_id)
	if d.max_chain <= 0:
		return true
	var run := 1
	var cur := parent
	while cur != null and cur.def_id == def_id:
		run += 1
		if run > d.max_chain:
			return false
		cur = get_module(cur.parent_id)
	return true


## Bir modulun genisleyebilecegi yonler: port butcesi izin veriyorsa, bos
## komsu hucreler.
func free_ports(module_id: int) -> Array[String]:
	var out: Array[String] = []
	var m := get_module(module_id)
	if m == null:
		return out
	for dir in expandable_dirs(m):
		if not _grid.has(_key(m.x + Fixed.dir_delta_x(dir), m.y + Fixed.dir_delta_y(dir))):
			out.append(dir)
	return out


## Kok modul sokulemez. Uzerine baska modul takilmis bir modul de sokulemez:
## istasyon parcalanamaz, once uc modulleri kaldirilmalidir.
func _do_remove(module_id: int) -> bool:
	var m := get_module(module_id)
	if m == null:
		return false
	if content.get_module(m.def_id).is_root or m.child_count > 0:
		return false

	for i in modules.size():
		if modules[i].id == module_id:
			modules.remove_at(i)
			break
	_grid.erase(_key(m.x, m.y))
	var parent := get_module(m.parent_id)
	if parent != null:
		parent.child_count -= 1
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
	if s == null or not (raw_items is Dictionary):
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


## Inemeyen bir siparisi geri gonderir. Bedelin yarisi geri alinir — depo
## kapasitesini yanlis planlamanin bedeli budur.
func _do_return_order(order_id: int) -> bool:
	for i in orders.size():
		if orders[i].id != order_id:
			continue
		credits += orders[i].cost / 2
		orders.remove_at(i)
		return true
	return false


# ------------------------------------------------------------------- tick ---

## Simulasyonu bir tick ilerletir. delta ALMAZ: gercek zaman yalnizca sunum
## katmaninda, tick arasi gorsel interpolasyon icin kullanilir.
func step() -> void:
	if won:
		return
	tick += 1
	sunlit = Fixed.is_sunlit(tick)
	_recalc_station()
	_step_logistics()
	_step_builds()
	var produced := _step_systems()
	_step_altitude()
	_step_victory(produced)


func run_ticks(count: int) -> void:
	for _i in count:
		if won:
			return
		step()


## Kurulu modullerden turetilen toplamlar. Her tick yeniden hesaplanir ki
## sokme/ekleme sonrasi durum tutarsiz kalmasin.
func _recalc_station() -> void:
	store_capacity.clear()
	battery_capacity = 0
	heat_capacity = 0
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
## Zafer kaynagindan bu tick uretilen miktari dondurur.
func _step_systems() -> int:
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
	var victory_res := content.scenario.victory.resource
	var produced := 0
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
				if rid == victory_res:
					produced += amount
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
	return produced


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


## Atmosferik surukleme LEO'ya ozgudur: istasyon irtifa kaybeder ve buyudukce
## (panel/radyator alani arttikca) daha hizli kaybeder. Iticiler bunu yakit
## yakarak telafi eder — urettigin sey ayni zamanda tukettigin sey olur.
func _step_altitude() -> void:
	var s := content.scenario
	var area := s.base_drag
	for m in modules:
		if m.is_built():
			area += content.get_module(m.def_id).drag_area
	drag_per_tick = s.drag_factor * area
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
		var fuel := content.scenario.victory.resource
		if int(store.get(fuel, 0)) < d.thrust_propellant:
			_stall(m, StallReason.NO_FUEL)
			continue
		store[fuel] = int(store.get(fuel, 0)) - d.thrust_propellant
		altitude += d.thrust_altitude
		m.state = ModuleState.RUNNING
		m.stall_reason = StallReason.NONE


func _step_victory(produced: int) -> void:
	var v := content.scenario.victory
	if v.resource == "" or v.rate_per_hour <= 0:
		return
	var slot := tick % Fixed.TICKS_PER_HOUR
	_prod_window_sum += produced - _prod_window[slot]
	_prod_window[slot] = produced
	# Olcum penceresi dolmadan zafer sayilmaz.
	if tick < Fixed.TICKS_PER_HOUR:
		_sustain = 0
		return
	# Yorungeden dusen bir istasyon basarili sayilmaz.
	if _prod_window_sum >= v.rate_per_hour and altitude >= v.min_altitude:
		_sustain += 1
		if _sustain >= v.sustain_ticks:
			won = true
			win_tick = tick
	else:
		_sustain = 0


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


## Son bir oyun-saatindeki zafer kaynagi uretimi (birim / saat).
func current_rate_per_hour() -> int:
	return _prod_window_sum


func sustain_progress() -> int:
	return _sustain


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
func clone() -> Sim:
	var c := Sim.new(content)
	c.rng.set_state(rng.get_state())
	c.tick = tick
	c.modules = []
	for m in modules:
		var n := StationModule.new()
		n.id = m.id
		n.def_id = m.def_id
		n.x = m.x
		n.y = m.y
		n.parent_id = m.parent_id
		n.child_count = m.child_count
		n.state = m.state
		n.stall_reason = m.stall_reason
		n.build_progress = m.build_progress
		n.cycle_progress = m.cycle_progress
		n.running = m.running
		n.enabled = m.enabled
		n.berth_id = m.berth_id
		c.modules.append(n)
	c._grid = _grid.duplicate()
	c._next_id = _next_id
	c._instance_count = _instance_count.duplicate()
	c.store = store.duplicate()
	c.store_capacity = store_capacity.duplicate()
	c.credits = credits
	c.orders = []
	for o in orders:
		var q := Order.new()
		q.id = o.id
		q.supplier_id = o.supplier_id
		q.items = o.items.duplicate()
		q.cost = o.cost
		q.arrive_tick = o.arrive_tick
		q.state = o.state
		q.berth_module = o.berth_module
		c.orders.append(q)
	c._next_order_id = _next_order_id
	c.port_locked = port_locked
	c.power_generated = power_generated
	c.power_used = power_used
	c.battery_charge = battery_charge
	c.battery_capacity = battery_capacity
	c.brownout = brownout
	c.heat_generated = heat_generated
	c.heat_capacity = heat_capacity
	c.overheat = overheat
	c.power_limited = power_limited
	c.heat_limited = heat_limited
	c.altitude = altitude
	c.drag_per_tick = drag_per_tick
	c.sunlit = sunlit
	c.won = won
	c.win_tick = win_tick
	c._prod_window = _prod_window.duplicate()
	c._prod_window_sum = _prod_window_sum
	c._sustain = _sustain
	return c


## Determinizm testleri icin durumun bit-birebir parmak izi.
func fingerprint() -> String:
	var parts: Array[String] = []
	parts.append("t=%d" % tick)
	parts.append("p=%d/%d b=%d" % [power_used, power_generated, battery_charge])
	parts.append("h=%d/%d" % [heat_generated, heat_capacity])
	parts.append("alt=%d drag=%d" % [altitude, drag_per_tick])
	parts.append("cr=%d lock=%d" % [credits, int(port_locked)])
	for o in orders:
		var okeys: Array = o.items.keys()
		okeys.sort()
		var items: Array[String] = []
		for k in okeys:
			items.append("%s=%d" % [k, int(o.items[k])])
		parts.append("o%d:%s:%d:%d:%s" % [o.id, o.supplier_id, o.state, o.arrive_tick, ",".join(items)])
	for m in modules:
		parts.append("m%d:%s@%d,%d:%d:%d:%d" % [
			m.id, m.def_id, m.x, m.y, m.state, m.build_progress, m.cycle_progress])
	var keys: Array = store.keys()
	keys.sort()
	for k in keys:
		if int(store[k]) != 0:
			parts.append("s.%s=%d" % [k, int(store[k])])
	parts.append("w=%d:%d:%d:%d" % [int(won), win_tick, _prod_window_sum, _sustain])
	return "|".join(parts)
