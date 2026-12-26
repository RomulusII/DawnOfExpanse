class_name Flow
extends RefCounted
## Akis cekirdegi (docs/16): bir istasyonun zamani FORMULLE ilerler.
##
## Iki olay arasinda butun hizlar sabittir; her miktar "baslangic + hiz * sure"
## ile bulunur. advance(10080) ile 10080 kez advance(1) BIREBIR ayni sonucu
## verir; hiz yalniz carpani degistirir. Maliyet gecen sureyle degil olay
## sayisiyla buyur.
##
## Esitlik uc seye dayanir:
##  1) Miktarlar ve hizlar tamsayidir, ince olcektedir (SCALE); yuvarlama yok.
##  2) Hizlar yalniz ESIKLERE bakar (depo dolu/bos, bakim durumu, irtifa
##     kusagi), miktarin kendisine degil.
##  3) next_event() bu esiklerden herhangi birinin degisecegi ILK dakikadir;
##     advance() onu hicbir zaman atlamaz.
##
## Dolu depoda uretim tuketim kadar kisilir, bos depoda tuketim gelen kadar;
## ikisi de yeni bir sabit hizdir, sinirda titresim olmaz.
##
## KAPSAM: guc, isi, surecler, depolar, ekibin yasam destegi, asinma, irtifa.
## Insaat, siparis, para ve arastirma Timeline'dadir. Sim'i yalniz okur;
## gosterge alanlarini show() doldurur.

## Bir ic birimin (mili-kg, adet, metre, kredi) alt bolumu. 1..16, 20, 40, 60 ve
## 90'a tam bolunur: cevrim, saat ve yorunge paylari kusuratsiz cikar.
const SCALE := 1441440
const NEVER := 1 << 60
## Ucarken yogunluk bu yukseklikteki kusaklarda sabit sayilir (metre).
const BAND := 1000
const MAX_PASSES := 64
## Ayni anda en cok bu kadar kaynakta kayan denge aranir (ic ice).
const MAX_SLIDE := 2

enum { G_MAIN, G_ALT, G_RESERVE }

## Bir akis: tam hizda dakikada `full` seviye; seviye basina giren/cikan miktar.
class Proc extends RefCounted:
	var module: int = -1           ## modules sirasi (ilki); -1 ekip, -2 iticiler
	var mods: Array = []           ## ayni surecin art arda gelen modulleri: tek kalem
	var mid: int = -1              ## modulun kimligi
	var full: int = 0
	var cycle: int = 1
	var cap: int = 0               ## bu hesapta cikabilecegi en yuksek seviye
	var level: int = 0
	var inp: Array = []            ## [[kaynak, miktar], ...]
	var out: Array = []            ## [[kaynak, miktar, dolunca atilir mi], ...]
	var any_out: bool = false      ## rafineri: tek ciktiya yer olmasi yeter
	var energy: int = 0            ## seviye basina Wh
	var heat: int = 0
	var credits: int = 0
	var group: int = G_MAIN
	var main: Proc = null          ## yedek surecin asili
	var reserve: int = 0           ## girdide birakilacak pay, binde
	var total: int = 0             ## bugune dek toplam seviye (SCALE = 1 cevrim)

var sim: Sim
var minute: int = 0
var stock: Dictionary = {}         ## kaynak -> miktar * SCALE
var cap: Dictionary = {}           ## kaynak -> kapasite * SCALE
var vented: Dictionary = {}        ## kaynak -> uzaya atilan miktar * SCALE
var credits: int = 0               ## * SCALE
var wear: Array = []               ## sync_wear()'dan sonra gunceldir
var altitude: int = 0              ## * SCALE
var fallen: bool = false
var events: int = 0                ## yapilan hesap sayisi (olcum)
var worn: bool = false             ## bir modulun bakim durumu degisti
## Iskelede bosaltilmayi bekleyen kargo: kaynak -> miktar * SCALE. Beklerken
## depoda acilan yer uretime degil kargoya gider.
var cargo: Dictionary = {}
var cargo_rate: Dictionary = {}
## Gemi bosaltmayi bekliyor: bu kaynaklarda acilan yer uretime verilmez.
var waiting: Dictionary = {}

## Son hesabin sonucu (gosterim ve test).
var procs: Array = []
var rate: Dictionary = {}          ## kaynak -> net hiz / dakika * SCALE
var vent_rate: Dictionary = {}
var credit_rate: int = 0
var alt_rate: int = 0
var brownout: bool = false
var overheat: bool = false
var crew_supplied: bool = true

var mods: Array = []               ## wear'in sirasindaki moduller (son resync)
var _cond: Array = []              ## modul -> bakim durumu
var _wear_run: int = 0             ## wear'e henuz yazilmamis dakika
var _wear_left: int = NEVER        ## bir modulun bakim durumunun degisecegi dakika
var _iv: Array = []                ## modul -> bakim araligi
var _in_max: Dictionary = {}
var _out_max: Dictionary = {}
var _crew: Proc = null
var _thrust: Proc = null
var _thrust_unit: int = 0          ## tam itki, metre * SCALE / dakika
var _drag_base: int = 0            ## ref irtifada surukleme, metre * SCALE * 1000
var _power: int = 0                ## surecler icin guc, Wh * SCALE / dakika
var _heat: int = 0
var _net: Dictionary = {}
var _final: bool = false           ## hedefe varilan son dakika
var _full: Dictionary = {}         ## son hesapta dolu sayilan kaynaklar
var _low: Dictionary = {}
var _solar: int = 0                ## gunesteki uretim
var _base_use: int = 0
var _base_heat: int = 0
var _mass: int = 1                 ## kizaktaki gemiler dahil
var _night: int = 0                ## bir gecede bataryadan verilebilen enerji
var _shown: int = -1               ## gosterime yazilan son hesap
var _shown_sun: bool = false
var _left: int = 0                 ## siradaki olaya kalan dakika; 0 = hesapla
var _dirty: bool = true            ## surec listesi yeniden kurulmali


func _init(source: Sim) -> void:
	sim = source
	for rid in source.store.keys():
		stock[rid] = source.amount_of(rid) * SCALE
	altitude = source.altitude * SCALE
	resync()


## Moduller, kapasiteler ya da etkiler degisti: Sim'den yeniden okur. Stok ve
## irtifa buradaki ince olcekli degerinde kalir.
func resync() -> void:
	sim._recalc_station()
	cap = {}
	var kept := {}
	for rid in sim.store_capacity.keys():
		cap[rid] = sim.capacity_of(rid) * SCALE
		kept[rid] = mini(int(stock.get(rid, 0)), cap[rid])
	stock = kept
	wear = []
	mods = sim.modules.duplicate()
	_iv = []
	for m in sim.modules:
		wear.append(m.wear)
		_iv.append(sim.maint_interval_of(m.def_id) if m.is_built() and m.enabled else 0)
	_wear_run = 0
	_cond = []
	for i in wear.size():
		_cond.append(_condition(i))
	_wear_left = _wear_event()
	invalidate()


## Depodaki miktar, oyunun ic biriminde.
func amount(rid: String) -> int:
	return int(stock.get(rid, 0)) / SCALE


## Zamani `minutes` kadar ilerletir.
func advance(minutes: int) -> void:
	while minutes > 0 and not fallen:
		var n := mini(minutes, ready())
		run(n)
		minutes -= n
	sync_wear()


## Siradaki olaya kalan dakika; gerekiyorsa hizlari hesaplar.
func ready() -> int:
	if _left <= 0:
		solve()
		_left = next_event()
	return mini(_left, _wear_left)


## En cok ready() kadar ilerler.
func run(n: int) -> void:
	_left -= n
	_apply(n)


## Siradaki hesabi bastan yaptirir (test: sonuc degismemeli).
func invalidate() -> void:
	_left = 0
	_dirty = true
	_shown = -1


## Yalniz stok ya da bekleyen kargo degisti: surec listesi ayni kalir.
func stir() -> void:
	_left = 0


func _apply(n: int) -> void:
	minute += n
	for rid in rate.keys():
		stock[rid] = int(stock.get(rid, 0)) + int(rate[rid]) * n
	for rid in vent_rate.keys():
		vented[rid] = int(vented.get(rid, 0)) + int(vent_rate[rid]) * n
	for rid in cargo_rate.keys():
		cargo[rid] = int(cargo[rid]) - int(cargo_rate[rid]) * n
	credits += credit_rate * n
	altitude += alt_rate * n
	for p in procs:
		p.total += p.level * n
	_wear_run += n
	_wear_left -= n
	if _wear_left <= 0:
		_wear_step()
	if sim.site == "" and altitude <= sim.content.scenario.deorbit_altitude * SCALE:
		fallen = true


## Butun calisan moduller ayni hizla asinir: gecen dakika toplu yazilir.
func sync_wear() -> void:
	if _wear_run == 0:
		return
	for i in wear.size():
		if _iv[i] > 0:
			wear[i] = mini(wear[i] + _wear_run, _iv[i] * 3)
	_wear_run = 0


func _wear_step() -> void:
	sync_wear()
	for i in wear.size():
		var c := _condition(i)
		if c != _cond[i]:
			_cond[i] = c
			worn = true
			# Zamani gelen bakim verimi degistirmez; dusuk verim ve ariza degistirir.
			if c != Sim.Condition.DUE:
				invalidate()
	_wear_left = _wear_event()


## Bakim bitti: modulun asinmasi bastan baslar.
func set_wear(i: int, value: int) -> void:
	sync_wear()
	wear[i] = value
	_cond[i] = _condition(i)
	_wear_left = _wear_event()


# --------------------------------------------------------------- kurulum ---

func _condition(i: int) -> int:
	return mini(wear[i] / _iv[i], 3) if _iv[i] > 0 else Sim.Condition.OK


## Bakim durumuna gore verim, yarimda bir: 2 tam, 1 yarim, 0 hic.
func _halves(i: int) -> int:
	match _cond[i]:
		Sim.Condition.DEGRADED:
			return 1
		Sim.Condition.BROKEN:
			return 0
	return 2


## Surec listesi, guc ve isi butcesi. Yalniz modul durumu degisince kurulur.
func _build() -> void:
	_dirty = false
	var s := sim.content.scenario
	var totals := {}
	for p in procs:
		totals[_ref(p)] = p.total
	procs = []
	_crew = null
	_thrust = null

	if sim.crew > 0:
		_crew = Proc.new()
		_crew.full = SCALE / Fixed.TICKS_PER_HOUR
		var pm := sim.effect_pm("crew_supply", "*")
		_crew.inp = [["o2", sim.crew * s.crew_o2_per_hour * pm / 1000],
			["water", sim.crew * s.crew_water_per_hour * pm / 1000]]
		procs.append(_crew)

	var solar := 0
	var base_use := 0
	var base_heat := 0
	var reject := 0
	var bat := 0
	var bat_rate := 0
	var thrust := 0
	var propellant := 0
	var work: Array = []
	var last: Proc = null
	var last_alt: Proc = null
	var last_id := ""
	var last_half := 0
	var last_def: ContentDb.ProcessDef = null
	var pm_solar := sim.effect_pm("solar", "*")
	var pm_rad := sim.effect_pm("radiator", "*")
	var pm_use := sim.effect_pm("energy", "*")
	var pm_bat := sim.effect_pm("battery", "*")
	for i in sim.modules.size():
		var m: Sim.StationModule = sim.modules[i]
		if not m.is_built() or not m.enabled:
			continue
		var d := sim.content.get_module(m.def_id)
		var half := _halves(i)
		solar += d.power_solar * pm_solar / 1000 * half / 2
		reject += d.heat_reject * pm_rad / 1000 * half / 2
		base_use += d.power_use * pm_use / 1000
		base_heat += d.heat_out
		bat += d.battery_capacity * pm_bat / 1000
		bat_rate += d.battery_rate
		if half == 0:
			continue
		if d.thrust_altitude > 0 and sim.site == "":
			thrust += d.thrust_altitude
			propellant += d.thrust_propellant
		if d.has_process():
			var def := sim.proc_of(m, false)
			# Art arda ayni modul tek kalemdir: sirayla dagitimla ayni sonuc.
			if last != null and last_id == m.def_id and last_half == half and last_def == def:
				for q in [last, last_alt]:
					if q != null:
						q.full += SCALE / q.cycle * half / 2
						q.mods.append(i)
				continue
			var p := _proc(i, m, def, half)
			last = p
			last_alt = null
			last_id = m.def_id
			last_half = half
			last_def = def
			work.append(p)
			if def.fallback != null:
				var alt := _proc(i, m, def.fallback, half)
				alt.group = G_ALT
				alt.main = p
				work.append(alt)
				last_alt = alt

	if sim.site == "":
		_build_orbit(thrust, propellant)
	procs.append_array(work)

	# Bir dakikada en cok ne girer, ne cikar: dolu/bos esiklerinin genisligi.
	_in_max = {}
	_out_max = {}
	var demand := base_use
	for p in procs:
		p.total = int(totals.get(_ref(p), 0))
		for e in p.inp:
			_out_max[e[0]] = int(_out_max.get(e[0], 0)) + p.full * int(e[1])
		for e in p.out:
			_in_max[e[0]] = int(_in_max.get(e[0], 0)) + p.full * int(e[1])
		if p.main == null:
			demand += p.full * p.energy / SCALE

	_solar = solar
	_base_use = base_use
	_base_heat = base_heat
	brownout = not _power_budget(solar, base_use, demand, bat, bat_rate)
	_heat = (reject - base_heat) * SCALE
	overheat = _heat < 0


func _ref(p: Proc) -> int:
	return p.mid * 2 + (1 if p.main != null else 0)


func _proc(i: int, m: Sim.StationModule, def: ContentDb.ProcessDef, half: int) -> Proc:
	var p := Proc.new()
	p.module = i
	p.mods = [i]
	p.mid = m.id
	p.cycle = def.cycle_ticks
	p.full = SCALE / def.cycle_ticks * half / 2
	p.energy = def.energy_per_tick() * sim.energy_pm(m.def_id) / 1000 * def.cycle_ticks
	p.heat = def.heat_per_tick * def.cycle_ticks
	p.credits = def.credits_per_cycle
	p.reserve = def.reserve_permille
	p.any_out = def.refines != ""
	for rid in def.inputs.keys():
		p.inp.append([rid, int(def.inputs[rid])])
	var outs := sim._outputs_of(def, m.def_id)
	for rid in outs.keys():
		if int(outs[rid]) > 0:
			p.out.append([rid, int(outs[rid]), p.any_out or def.vent_outputs.has(rid)])
	return p


## Surecler icin ortalama guc (_power). Yorungede gunduz 55, gece 35 dakikadir:
## gece en cok bataryanin tasiyabildigi kadar is yapilir, o enerji gunduz
## uretiminden dusulur. Taban yuk gece ya da gunduz karsilanmiyorsa false.
func _power_budget(solar: int, base_use: int, demand: int, bat: int, bat_rate: int) -> bool:
	if sim.site != "":
		_power = (solar - base_use) * SCALE
		return _power >= 0
	var day := Fixed.ORBIT_SUNLIT_TICKS
	var night := Fixed.ORBIT_TICKS - day
	# Gece boyunca toplam: bosalma hizi, kapasite, gunduz sarj hizi ve istek.
	var night_total := mini(mini(bat_rate * night, bat), mini(bat_rate * day, demand * night))
	# Gunduz once taban yuku karsilar, artani sarja gider.
	night_total = mini(night_total, maxi(solar - base_use, 0) * day)
	var day_total := mini(demand * day, solar * day - night_total)
	_night = night_total
	_power = (day_total + night_total - base_use * Fixed.ORBIT_TICKS) * (SCALE / Fixed.ORBIT_TICKS)
	return night_total >= base_use * night and day_total >= base_use * day


## a * b / c, ara carpim tasmadan (b*c < 2^63 yeter).
static func _mul_div(a: int, b: int, c: int) -> int:
	return a / c * b + a % c * b / c


func _build_orbit(thrust: int, propellant: int) -> void:
	var s := sim.content.scenario
	var mass := 0
	for m in sim.modules:
		if m.is_built():
			mass += sim.content.get_module(m.def_id).mass
	for sh in sim.world().ships:
		if sh.at == sim.station_id and sh.slipway != 0 and sh.state != Sim.ShipState.AWAITING:
			mass += sim.ship_def(sh).mass
	mass = maxi(mass, 1)
	_mass = mass
	_thrust_unit = _mul_div(thrust * s.reference_mass, SCALE, mass)
	_drag_base = _mul_div(s.drag_factor_milli * sim.station_drag_area() * s.reference_mass, SCALE, mass)
	if _thrust_unit > 0:
		_thrust = Proc.new()
		_thrust.module = -2
		_thrust.mid = -2
		_thrust.full = SCALE
		_thrust.inp = [[ContentDb.THRUST_RESOURCE, propellant]]
		procs.append(_thrust)


# ----------------------------------------------------------------- hesap ---

func _is_full(rid: String) -> bool:
	return int(cap.get(rid, 0)) - int(stock.get(rid, 0)) < int(_in_max.get(rid, 0))


func _is_low(rid: String, floor_amount: int = 0) -> bool:
	return int(stock.get(rid, 0)) - floor_amount < int(_out_max.get(rid, 0))


func _floor_of(rid: String, permille: int) -> int:
	return int(cap.get(rid, 0)) / SCALE * permille / 1000 * SCALE


## Butun sabit hizlari bulur. Seviyeler sifirdan yukseltilir ve hicbir adim bir
## siniri bozmaz; bu yuzden sonuc her zaman gecerlidir.
func solve() -> void:
	events += 1
	if _dirty:
		_build()
	var full := {}
	var low := {}
	for rid in _in_max.keys():
		full[rid] = _is_full(rid) or cargo.has(rid) or waiting.has(rid)
	for rid in _out_max.keys():
		low[rid] = _is_low(rid)
	for p in procs:
		if p.module >= 0:
			p.group = G_ALT if p.main != null else G_MAIN
			if p.reserve > 0:
				for e in p.inp:
					if _is_low(e[0], _floor_of(e[0], p.reserve)):
						p.group = G_RESERVE

	_full = full
	_low = low

	# Itici: hedefteyken suruklemeyi karsilar, uzaktayken tam guc calisir. Hedefe
	# bir dakikadan az kaldiysa o dakika icin gerektigi kadar kisilir.
	_final = false
	alt_rate = 0
	if sim.site == "":
		var drag := _drag()
		var gap := sim.target_altitude * SCALE - altitude
		var wish := 0
		if gap != 0:
			wish = signi(gap) * _thrust_unit - drag
		wish = maxi(mini(wish, _thrust_unit - drag), -_thrust_unit - drag)
		_solve_push(full, low, wish, drag)
		if gap != 0 and signi(gap) == signi(alt_rate) and absi(alt_rate) >= absi(gap):
			_final = true
			_solve_push(full, low, clampi(gap, -_thrust_unit - drag, _thrust_unit - drag), drag)
	else:
		_slide(full, low, 0, 0)

	rate = _net.duplicate()
	vent_rate = {}
	credit_rate = 0
	for rid in rate.keys():
		if full.get(rid, false) and int(rate[rid]) > 0:
			vent_rate[rid] = rate[rid]
			rate[rid] = 0
	# Bekleyen kargo tuketilen kadar iner; son kirinti bir sonraki bosaltmada.
	cargo_rate = {}
	for rid in cargo.keys():
		var use := -int(rate.get(rid, 0))
		if use > 0 and int(cargo[rid]) >= use:
			cargo_rate[rid] = use
			rate[rid] = 0
	for p in procs:
		credit_rate += p.level * p.credits
	crew_supplied = _crew == null or _crew.level == _crew.full


## wish: istenen irtifa hizi. Yakit yetmezse itki oraninda kalir.
func _solve_push(full: Dictionary, low: Dictionary, wish: int, drag: int) -> void:
	var push := wish + drag
	var need := 0
	if _thrust != null:
		need = Fixed.div_ceil(absi(push) * SCALE, _thrust_unit)
	_slide(full, low, need, 0)
	if _thrust == null:
		push = 0
	elif _thrust.level < need:
		push = signi(push) * (_thrust.level * _thrust_unit / SCALE)
	alt_rate = push - drag


## Kayan denge. Kit kaynak "bos" sayilinca artiyor, "var" sayilinca azaliyorsa
## (dolu depoda tersi) hesap iki durum arasinda dakikada bir gidip gelirdi.
## Gercek hiz ikisinin karisimidir: kaynagin net hizini sifirlayan oran.
func _slide(full: Dictionary, low: Dictionary, need: int, depth: int) -> void:
	_levels(full, low, need)
	if depth >= MAX_SLIDE:
		return
	for flags in [low, full]:
		var up: bool = is_same(flags, low)
		for rid in flags.keys():
			var net_a := int(_net.get(rid, 0))
			if cargo.has(rid) or waiting.has(rid) or not flags[rid] or net_a == 0 or (net_a > 0) != up or not _held_back(rid, up):
				continue
			var a: Array = procs.map(func(p): return p.level)
			var freed: Dictionary = flags.duplicate()
			freed[rid] = false
			_slide(full if up else freed, freed if up else low, need, depth + 1)
			var net_b := int(_net.get(rid, 0))
			if net_b != 0 and (net_b > 0) != up:
				var wa := absi(net_b)
				var wb := absi(net_a)
				while maxi(wa, wb) > 1 << 30:
					wa >>= 1
					wb >>= 1
				for i in procs.size():
					a[i] = (a[i] * wa + procs[i].level * wb) / (wa + wb)
			# Seviyeler sinir olarak verilir: yuvarlama hicbir siniri bozamaz.
			for i in procs.size():
				procs[i].cap = a[i]
			_clear()
			_raise_all(full, low, [_power, _heat])


## Bu kaynagin esigi yuzunden kisilmis olabilecek biri var mi?
func _held_back(rid: String, up: bool) -> bool:
	for p in procs:
		if p.level < p.full:
			for e in (p.inp if up else p.out):
				if e[0] == rid:
					return true
	return false


func _levels(full: Dictionary, low: Dictionary, need: int) -> void:
	var stopped := brownout or overheat
	for p in procs:
		p.cap = need if p == _thrust else (0 if stopped and p.module >= 0 else p.full)
	# 1) Guc ve isi sinirsiz olsa kim ne kadar calisirdi?
	_clear()
	_raise_all(full, low, [NEVER, NEVER])
	# 2) Guc ve isi modul sirasiyla dagitilir (once kurulan once alir).
	var left := [_power, _heat]
	for p in procs:
		if p.module >= 0:
			p.cap = _fit(p, p.level, left)
			left[0] -= p.cap * p.energy
			left[1] -= p.cap * p.heat
	# 3) O paylarla yeniden; 4) artan guc isteyene gider.
	_clear()
	left = [_power, _heat]
	_raise_all(full, low, left)
	for p in procs:
		if p.module >= 0:
			p.cap = 0 if stopped else p.full
	_raise_all(full, low, left)


func _clear() -> void:
	_net = {}
	for p in procs:
		p.level = 0


## Verilen seviyeden guce ve isiya sigan kadari.
func _fit(p: Proc, level: int, left: Array) -> int:
	if p.energy > 0:
		level = mini(level, maxi(left[0], 0) / p.energy)
	if p.heat > 0:
		level = mini(level, maxi(left[1], 0) / p.heat)
	return level


## Once asil surecler, sonra yedekler, en son yalniz rezerv ustunu alanlar.
## Kit kaynakta ekip ve iticiler onceliklidir; doymazlarsa artani otekiler alir.
func _raise_all(full: Dictionary, low: Dictionary, left: Array) -> void:
	for group in [G_MAIN, G_ALT, G_RESERVE]:
		for reserve in [true, false]:
			for _pass in MAX_PASSES:
				var changed := false
				for p in procs:
					if p.group <= group and _raise(p, full, low, left, reserve):
						changed = true
				if not changed:
					break


func _raise(p: Proc, full: Dictionary, low: Dictionary, left: Array, reserve: bool) -> bool:
	var add := p.cap - p.level
	if p.main != null:
		# Yedek, asil surecin ciktisina yer kalmayinca bos kalan sureyi kullanir.
		var blocked := false
		for e in p.main.out:
			if not e[2] and full[e[0]]:
				blocked = true
		add = mini(add, p.full - p.main.level - p.level) if blocked else 0
	elif p.module >= 0:
		add = mini(add, p.full - p.level)
	if add <= 0:
		return false
	add = _fit(p, add, left)
	for e in p.inp:
		var rid: String = e[0]
		if low[rid] or p.group == G_RESERVE:
			var free := int(_net.get(rid, 0))
			if reserve and p.module >= 0:
				free -= _owed(_crew, rid) + _owed(_thrust, rid)
			add = mini(add, maxi(free, 0) / int(e[1]))
	if p.any_out:
		# Rafineri: ciktilarin en az birine yer oldugu surece calisir.
		var best := 0
		for e in p.out:
			best = maxi(best, _room(e, full))
		add = mini(add, best)
	else:
		for e in p.out:
			if not e[2]:
				add = mini(add, _room(e, full))
	if add <= 0:
		return false
	p.level += add
	left[0] -= add * p.energy
	left[1] -= add * p.heat
	for e in p.inp:
		_net[e[0]] = int(_net.get(e[0], 0)) - add * int(e[1])
	for e in p.out:
		_net[e[0]] = int(_net.get(e[0], 0)) + add * int(e[1])
	return true


## Cikti icin seviye olarak yer: dolu depoda yalniz tuketilen kadar.
func _room(e: Array, full: Dictionary) -> int:
	if cargo.has(e[0]) or waiting.has(e[0]):
		return 0
	if not full[e[0]]:
		return NEVER
	return maxi(-int(_net.get(e[0], 0)), 0) / int(e[1])


## Oncelikli tuketicinin bu kaynakta henuz alamadigi.
func _owed(p: Proc, rid: String) -> int:
	if p == null:
		return 0
	for e in p.inp:
		if e[0] == rid:
			return (p.cap - p.level) * int(e[1])
	return 0


## Bu irtifadaki surukleme (metre * SCALE / dakika). Hedefte tam deger;
## ucarken BAND yuksekligindeki kusagin ortasi.
func _drag() -> int:
	var alt := sim.target_altitude
	if altitude != sim.target_altitude * SCALE:
		alt = altitude / (BAND * SCALE) * BAND + BAND / 2
	return _mul_div(_drag_base, sim.density_permille(alt), 1000000)


# ------------------------------------------------------------- gosterim ---

## Sim'in gosterge alanlarini son hesaptan doldurur: modul durumlari, guc, isi,
## itki. Hicbiri kurala girmez. Gece/gunduz ve batarya, ortalama hesabin o
## dakikadaki yorunge konumuna gore cizilir.
func show() -> void:
	var used := 0
	var heat := 0
	for p in procs:
		used += p.level * p.energy
		heat += p.level * p.heat
	sim.power_generated = _solar if sim.sunlit else 0
	sim.power_used = _base_use + Fixed.div_ceil(used, SCALE)
	sim.battery_charge = _charge(sim.power_used)
	sim.brownout = brownout
	sim.overheat = overheat
	if sim.site == "":
		sim.air_density = sim.density_permille(sim.altitude)
	if _shown == events and _shown_sun == sim.sunlit:
		return
	_shown = events
	_shown_sun = sim.sunlit
	sim.heat_generated = _base_heat + Fixed.div_ceil(heat, SCALE)
	sim.power_limited = false
	sim.heat_limited = false
	for m in sim.modules:
		_show_module(m)
	for k in procs.size():
		var p: Proc = procs[k]
		if p.module < 0 or p.main != null:
			continue
		var alt: Proc = procs[k + 1] if k + 1 < procs.size() and procs[k + 1].main == p else null
		_show_procs(p, alt, [_power - used, _heat - heat])
	if sim.site == "":
		_show_thrust()


func _show_module(m: Sim.StationModule) -> void:
	if not m.is_built():
		return
	var d := sim.content.get_module(m.def_id)
	m.state = Sim.ModuleState.IDLE
	m.stall_reason = Sim.StallReason.NONE
	m.pace = 0
	if not m.enabled:
		return
	if sim.condition(m) == Sim.Condition.BROKEN:
		m.state = Sim.ModuleState.STALLED
		m.stall_reason = Sim.StallReason.BROKEN
		return
	if not d.has_process():
		if sim._passive_active(d):
			m.state = Sim.ModuleState.RUNNING
			m.pace = 1000


## Ortak surecin hizi modullere sirayla dagitilir: once kurulan once alir.
func _show_procs(p: Proc, alt: Proc, left: Array) -> void:
	var unit := p.full / p.mods.size()
	var main_left := p.level
	var alt_left := 0 if alt == null else alt.level
	var why := Sim.StallReason.NONE if main_left + alt_left >= p.full else _why(p, left)
	sim.power_limited = sim.power_limited or why == Sim.StallReason.POWER
	sim.heat_limited = sim.heat_limited or why == Sim.StallReason.HEAT
	for i in p.mods:
		if i >= sim.modules.size():
			break
		var m: Sim.StationModule = sim.modules[i]
		var a := mini(unit, main_left)
		var b := mini(unit - a, alt_left)
		main_left -= a
		alt_left -= b
		if not m.is_built() or not m.enabled or m.stall_reason == Sim.StallReason.BROKEN:
			continue
		if alt != null:
			m.alt = b > a
		m.pace = (a + b) * 1000 / (SCALE / p.cycle)
		m.state = Sim.ModuleState.RUNNING if a + b > 0 else Sim.ModuleState.STALLED
		m.stall_reason = why if a + b == 0 else Sim.StallReason.NONE


## Bu surec neden tam hizda degil?
func _why(p: Proc, left: Array) -> int:
	if brownout:
		return Sim.StallReason.BLACKOUT
	if overheat:
		return Sim.StallReason.OVERHEAT
	for e in p.inp:
		if _low.get(e[0], false) and int(_net.get(e[0], 0)) < int(e[1]):
			return Sim.StallReason.INPUT
		if p.group == G_RESERVE:
			return Sim.StallReason.RESERVE
	var room := false
	var blocked := false
	for e in p.out:
		if _room(e, _full) > 0:
			room = true
		elif not e[2]:
			blocked = true
	if blocked or (p.any_out and not room):
		return Sim.StallReason.OUTPUT_FULL
	if p.heat > 0 and left[1] < p.heat:
		return Sim.StallReason.HEAT
	return Sim.StallReason.POWER


func _show_thrust() -> void:
	var push := 0
	if _thrust != null:
		push = alt_rate + _drag()
	sim.station_mass = _mass
	sim.drag_per_tick = _drag() / SCALE
	sim.thrust_per_tick = _thrust_unit / SCALE
	sim.thrust_used = push / SCALE
	sim.thrust_burn = 0 if _thrust == null else _thrust.level * int(_thrust.inp[0][1]) / SCALE
	for m in sim.modules:
		if not m.is_built() or not m.enabled or sim.content.get_module(m.def_id).thrust_altitude <= 0 \
				or m.state == Sim.ModuleState.STALLED:
			continue
		var stuck: bool = _thrust != null and _thrust.level < _thrust.cap and _low.get(ContentDb.THRUST_RESOURCE, false)
		m.pace = 0 if _thrust == null else _thrust.level * 1000 / _thrust.full
		if stuck and m.pace == 0:
			m.state = Sim.ModuleState.STALLED
			m.stall_reason = Sim.StallReason.NO_FUEL
		else:
			m.state = Sim.ModuleState.RUNNING if push != 0 else Sim.ModuleState.IDLE


## Yorungenin bu dakikasinda bataryadaki enerji: gece dogrusal bosalir, gunduz
## dogrusal dolar. used: ortalama tuketim.
func _charge(used: int) -> int:
	if sim.site != "":
		return 0 if brownout else sim.battery_capacity
	var day := Fixed.ORBIT_SUNLIT_TICKS
	var night := Fixed.ORBIT_TICKS - day
	var drain := mini(mini(used * night, _night), sim.battery_capacity)
	# Gunduz artan enerji varsa batarya tam dolar; yoksa yalniz geceye yetecek kadar.
	var top := sim.battery_capacity if _solar * day - used * Fixed.ORBIT_TICKS > 0 else drain
	var phase := sim.tick % Fixed.ORBIT_TICKS
	if phase < day:
		return top - drain + drain * phase / day
	return top - drain * (phase - day) / night


# ---------------------------------------------------------- siradaki olay ---

## Son solve() hizlariyla, hesabi degistirecek ilk ana kalan dakika (>= 1).
func next_event() -> int:
	var t := NEVER
	for rid in rate.keys():
		var r := int(rate[rid])
		if r == 0:
			continue
		var have := int(stock.get(rid, 0))
		t = mini(t, _cross(int(cap.get(rid, 0)) - have, -r, int(_in_max.get(rid, 0))))
		t = mini(t, _cross(have, r, int(_out_max.get(rid, 0))))
		for p in procs:
			if p.reserve > 0 and p.inp[0][0] == rid:
				t = mini(t, _cross(have - _floor_of(rid, p.reserve), r, int(_out_max.get(rid, 0))))
	for rid in cargo_rate.keys():
		t = mini(t, int(cargo[rid]) / int(cargo_rate[rid]))
	if sim.site == "":
		t = mini(t, _altitude_event())
	return maxi(t, 1)


func _wear_event() -> int:
	var t := NEVER
	for i in wear.size():
		if _iv[i] > 0 and wear[i] < _iv[i] * 3:
			t = mini(t, _iv[i] - wear[i] % _iv[i])
	return t


## value, dakikada r degisirken "value < limit" sonucunun ilk donecegi dakika.
func _cross(value: int, r: int, limit: int) -> int:
	if value < limit:
		return NEVER if r <= 0 else Fixed.div_ceil(limit - value, r)
	return NEVER if r >= 0 else (value - limit) / -r + 1


func _altitude_event() -> int:
	var gap := sim.target_altitude * SCALE - altitude
	if _final:
		return 1
	if alt_rate == 0:
		return NEVER
	if gap == 0:
		return 1
	var band := BAND * SCALE
	var t := NEVER
	if alt_rate > 0:
		t = Fixed.div_ceil((altitude / band + 1) * band - altitude, alt_rate)
	else:
		t = (altitude % band) / -alt_rate + 1
		var fall := altitude - sim.content.scenario.deorbit_altitude * SCALE
		t = mini(t, maxi(Fixed.div_ceil(fall, -alt_rate), 1))
	if signi(gap) == signi(alt_rate):
		# Hedefe son dakikada itki kisilir: o dakikanin basinda dur.
		t = mini(t, maxi(Fixed.div_ceil(absi(gap) - absi(alt_rate), absi(alt_rate)), 1))
	return t
