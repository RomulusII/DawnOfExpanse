class_name Timeline
extends RefCounted
## Zaman cizelgesi (docs/16): dunyanin butun isleri olaydan olaya ilerler.
## Surekli olanlar (uretim, insaat ve bakim isi, arastirma, tarama, kasa, faiz)
## "baslangic + hiz * sure" ile bulunur; kararlar (malzeme ayirma, siparis,
## alici, maas, gemiler) Sim'in KENDI islevleriyle, olayin tam dakikasinda verilir.
##
## Esitlik: kararlar yalniz belirli dakikalarda verilir ve o dakikalar adim
## boyundan bagimsizdir: bir isin bittigi, bir seyin vardigi, stokun bir
## cizgiyi gectigi dakika ve gun basi. advance() hicbirini atlamaz.
##
## Sim'i DEGISTIRIR. Her istasyonun payi Post'tadir; posts[0] Safak.

const SCALE := Flow.SCALE
const NEVER := Flow.NEVER

var sim: Sim
var posts: Array = []              ## Post, istasyon sirasiyla
var flow: Flow                     ## Safak'in akislari
var now: int = 0
var money: int = 0                 ## kasa * SCALE
var steps: int = 0                 ## islenen olay sayisi (kare butcesi)
## Olcum (telemetri): karar nedeni -> adet. Kayda girmez, sonucu etkilemez;
## okuyan bosaltir (Sim.take_tally).
var tally: Dictionary = {}
var turns: int = 0                 ## karar dakikasi sayisi (olcum)

var _debt: int = 0                 ## bugun biriken borc * dakika * SCALE
var _money_rate: int = 0
var _books: Dictionary = {}        ## defter kalemi -> hiz * SCALE / dakika
var _open: Dictionary = {}         ## defter kalemi -> yazilmamis tutar * SCALE
var _study: Dictionary = {}        ## suren arastirma: { id, rate }; bos = yok
var _paying: bool = false          ## enstitu butcesi isliyor (puan veriyor)
var _crumb: Dictionary = {}        ## dugum -> puanin kesri * SCALE
var _scan: int = 0
var _top: Dictionary = {}          ## { id: sirada arastirilabilen ilk dugum }; bos = bilinmiyor
var _due: int = 0                  ## dunyanin karar dakikasi (gun basi, bilim)
var _ship_at: int = 0              ## gemilere bakilacak dakika
var _ship_lines: Array = []        ## [[post, kaynak, stok * SCALE, yukari mi], ...]
var _ship_due: int = 0
var _faded: int = 0                ## pazarin en son eridigi saat


## saved: save() ciktisi; bos degilse kosu kaldigi yerden, birebir surer.
func _init(world: Sim, saved: Dictionary = {}) -> void:
	sim = world
	var marks: Array = saved.get("posts", [])
	for i in marks.size():
		if i < world.outposts.size() + 1:
			posts.append(Post.new(world.all_stations()[i], marks[i]))
	_adopt()
	flow = posts[0].flow
	now = world.tick
	_faded = now / Fixed.TICKS_PER_HOUR
	money = world.credits * SCALE + int(saved.get("money", 0))
	_debt = world.debt_minutes * SCALE + int(saved.get("debt", 0))
	_open = (saved.get("open", {}) as Dictionary).duplicate()
	_crumb = (saved.get("crumb", {}) as Dictionary).duplicate()
	_ship_at = int(saved.get("ship_at", now + 1))
	for l in saved.get("ship_lines", []):
		_ship_lines.append([posts[int(l[0])], l[1], l[2], l[3]])
	_beam()


## Sim'in tamsayilarina sigmayan her sey: kesirler ve bekleyen cizgiler.
func save() -> Dictionary:
	return {
		"money": posmod(money, SCALE), "debt": posmod(_debt, SCALE),
		"open": _open.duplicate(), "crumb": _crumb.duplicate(), "ship_at": _ship_at,
		"ship_lines": _ship_lines.map(func(l: Array) -> Array: return [posts.find(l[0]), l[1], l[2], l[3]]),
		"posts": posts.map(func(p: Post) -> Dictionary: return p.save()),
	}


## Sim cizelgeyi tutar; cizelge Sim'i yalniz ilerlerken (dongusel referans olmasin).
func bind(world: Sim) -> void:
	sim = world
	posts[0].sim = world
	flow.sim = world


func release() -> void:
	sim = null
	posts[0].sim = null
	flow.sim = null


## Yeni kurulan istasyonlari da cizelgeye alir.
func _adopt() -> void:
	var all := sim.all_stations()
	for i in range(posts.size(), all.size()):
		posts.append(Post.new(all[i]))


## Ilerleyen dakikayi dondurur; events > 0 ise en cok o kadar olay islenir.
func advance(minutes: int, events: int = 0) -> int:
	var start := now
	while minutes > 0 and not flow.fallen:
		var n := mini(minutes, _next())
		_run(n)
		minutes -= n
		if flow.fallen:
			break
		var hit := now >= _due or now >= _ship_due
		for p in posts:
			hit = hit or now >= p.due
		if hit:
			_decide()
		for p in posts:
			if now >= p.work_due:
				p.plan_due = true
				p.moved = false
				_note("is_bitti")
				p.settle()
				if p.built:
					_ship_at = now + 1
		steps += 1
		events -= 1
		if events == 0:
			break
	_pull()
	for p in posts:
		p.flow.show()
	if flow.fallen:
		sim.deorbited = true
	return now - start


## Sim disaridan degisti (oyuncu emri): farki alir, sonraki dakikada islenir.
## Kesirler korunur: yalniz tamsayi degerin farki eklenir.
func absorb() -> void:
	_adopt()
	now = sim.tick
	_faded = now / Fixed.TICKS_PER_HOUR
	money += (sim.credits - Fixed.div_floor(money, SCALE)) * SCALE
	_debt += (sim.debt_minutes - _debt / SCALE) * SCALE
	for p in posts:
		p.absorb()
	_beam()
	_top = {}
	_ship_at = now + 1


func _note(what: String) -> void:
	tally[what] = int(tally.get(what, 0)) + 1


## Emri uygular ve isler (cizelgeyi dogrudan kullanan testler icin).
func act(action: Dictionary) -> bool:
	if not sim.apply_action(action):
		return false
	absorb()
	return true


## Hizlari bastan hesaplatir (test: sonuc degismemeli).
func invalidate() -> void:
	for p in posts:
		p.flow.invalidate()
		p.plan_due = true


# ------------------------------------------------------------------ hizlar ---

## Siradaki olaya kalan dakika.
func _next() -> int:
	var n := NEVER
	for p in posts:
		n = mini(n, p.ready())
	_plan()
	_money_rate = 0
	_books = {}
	for p in posts:
		_money_rate += p.flow.credit_rate
		for pr in p.flow.procs:
			if pr.credits > 0 and pr.level > 0:
				var cat := "sale:" + String(p.sim.modules[pr.module].def_id)
				_books[cat] = int(_books.get(cat, 0)) + pr.level * pr.credits
	if _paying:
		var pay := sim.institute_budget * (SCALE / Fixed.TICKS_PER_HOUR)
		_books["institute"] = -pay
		_money_rate -= pay
	for p in posts:
		p.agenda(now)
		n = mini(n, mini(p.due, p.work_due) - now)
	_due = _agenda()
	_ship_due = _ship_at
	for line in _ship_lines:
		_ship_due = mini(_ship_due, now + (line[0] as Post).cross(line[1], line[2], line[3]))
	return maxi(mini(n, mini(_due, _ship_due) - now), 1)


## Is gucu, arastirma ve tarama: modul, ekip ya da is degisince.
func _plan() -> void:
	for p in posts:
		if p.top_due:
			p.top_due = false
			_top = {}
	var fresh := _top.is_empty()
	if fresh:
		for p in posts:
			p.plan_due = true
		_top = { "id": sim._first_researchable() }
	for p in posts:
		if p.plan_due:
			p.plan(_top["id"] != "", now)
			fresh = true
	if not fresh:
		return
	# Tek havuz: enstitunun (kredi -> puan) ve cekirdeklerin puani toplanir.
	var points := 0
	_scan = 0
	for p in posts:
		points += p.points
		_scan += p.scan
	var bought := sim.institute_budget / sim.content.science.credits_per_point
	_paying = bought > 0 and not sim.institute_unpaid and _pays_institute()
	if _paying:
		points += bought
	_study_points(points)
	if sim.asteroid_search_blocker() != "":
		_scan = 0


func _pays_institute() -> bool:
	return sim.institute_level > 0 and sim.institute_budget > 0 and String(_top.get("id", "")) != ""


## points: saatlik puan. Dugumun alaninda bagli laboratuvar varsa bonus hizin
## icindedir.
func _study_points(points: int) -> void:
	_study = {}
	sim.research_rate = 0
	var id := String(_top.get("id", ""))
	if id == "" or points <= 0:
		return
	var mult := 1000
	if sim.rd_bonus_fields().has(sim.content.get_science(id).field):
		mult += sim.content.science.addon_bonus
	sim.research_rate = points * mult / 1000
	_study = { "id": id, "rate": points * mult * (SCALE / Fixed.TICKS_PER_HOUR) / 1000 }


func _study_left(id: String) -> int:
	return (sim.research_cost(id) - sim.research_points(id)) * SCALE - int(_crumb.get(id, 0))


## Dunyanin siradaki karar dakikasi.
func _agenda() -> int:
	var t := (now / Fixed.TICKS_PER_DAY + 1) * Fixed.TICKS_PER_DAY
	if sim.institute_upgrade_at > 0:
		t = mini(t, sim.institute_upgrade_at)
	if not _study.is_empty():
		t = mini(t, now + Fixed.div_ceil(_study_left(_study["id"]), _study["rate"]))
	if _scan > 0:
		t = mini(t, now + Fixed.div_ceil(sim.nea_search_need() - sim.nea_search_pts, _scan))
	if _paying:
		var free := money + sim.credit_limit() * SCALE
		t = mini(t, now + flow._cross(free, _money_rate, sim.institute_budget * SCALE))
	var solving := _solving()
	for aid in solving.keys():
		var left := sim.content.get_anomaly(aid).hours - sim.anomaly_hours(aid)
		t = mini(t, (now / Fixed.TICKS_PER_HOUR + maxi(Fixed.div_ceil(left, solving[aid]), 1)) * Fixed.TICKS_PER_HOUR)
	return maxi(t, now + 1)


## Cozulen anomaliler: anomali -> basindaki gemi sayisi.
func _solving() -> Dictionary:
	var out := {}
	for sh in sim.ships:
		var a := sim.ship_anomaly(sh)
		if a != null:
			out[a.id] = int(out.get(a.id, 0)) + 1
	return out


# ----------------------------------------------------------------- ilerleme ---

func _run(n: int) -> void:
	for p in posts:
		p.run(n)
	var hours := (now + n) / Fixed.TICKS_PER_HOUR - now / Fixed.TICKS_PER_HOUR
	if hours > 0:
		var solving := _solving()
		for aid in solving.keys():
			sim.anomaly_progress[aid] = sim.anomaly_hours(aid) + hours * int(solving[aid])
	now += n
	_owe(n)
	for cat in _books.keys():
		_open[cat] = int(_open.get(cat, 0)) + int(_books[cat]) * n
	if not _study.is_empty():
		var id: String = _study["id"]
		var fine := int(_crumb.get(id, 0)) + int(_study["rate"]) * n
		sim.research_progress[id] = sim.research_points(id) + fine / SCALE
		_crumb[id] = fine % SCALE
	sim.nea_search_pts += _scan * n


## Kasa ve borc: her dakikanin sonundaki borcun toplami, seri toplamiyla.
func _owe(n: int) -> void:
	var c := money
	var r := _money_rate
	money = c + r * n
	if c < 0 and money <= 0:
		_debt -= c * n + r * (n * (n + 1) / 2)
	elif c < 0 or money < 0:
		# Isaret arada degisti: borclu dakikalar bastaki ya da sondaki k tanedir.
		if c < 0:
			var k := mini((-c) / r, n)
			_debt -= c * k + r * (k * (k + 1) / 2)
		else:
			var first := c / -r + 1
			var k := n - first + 1
			_debt -= c * k + r * ((first + n) * k / 2)


# ------------------------------------------------------------------ kararlar ---

## O dakikanin kararlari, Sim.step() ile ayni sirada: vakti gelen istasyonlar,
## gemiler, gun basi, bilim.
func _decide() -> void:
	turns += 1
	_pull()
	var cash := sim.credits
	var ships := now >= _ship_due
	for p in posts:
		p.open()
	var chosen: Array = []
	for p in posts:
		if now >= p.due:
			chosen.append(p)
			_note(p.why if p.sim.site == "" else "maden_" + p.why)
			p.decide()
			if p.moved or p.sim.store.hash() != p._seen.hash():
				ships = ships or _ships_wait(p.sim)
	if ships and not sim.ships.is_empty():
		_note("gemi")
		_step_ships()
	elif ships:
		_ship_at = NEVER
	if now % Fixed.TICKS_PER_DAY == 0:
		sim._prune_auto_log()
		sim._ledger_roll()
		sim._step_payroll()
		sim._step_energy()
		sim.debt_minutes = _debt / SCALE
		_debt = 0
		sim._charge_interest()
	var learned := _learn()

	money += (sim.credits - cash) * SCALE
	for p in posts:
		p.close()
		if learned or p.moved or chosen.has(p):
			p.settle(not p.shifted and not learned and not ships)
			if p.built and not sim.ships.is_empty():
				_ship_at = now + 1
	for p in chosen:
		p.draw_lines()
	if ships:
		# Geminin robotu, murettebati, kutlesi istasyonun hesabina girer.
		for p in posts:
			if not learned and not p.moved and not chosen.has(p):
				p.settle()
		_draw_ship_lines()
	_beam()


## Guc Alicisi: kusagin verebildigi pay degistiyse (dizi, aktarim, verim ya da
## baska bir alici) alicisi olan her istasyonun guc hesabi yenilenir.
func _beam() -> void:
	var share := sim.beam_share_now()
	if share == sim.beam_share:
		return
	sim.beam_share = share
	for p in posts:
		if p.sim.beam_need > 0:
			p.flow.resync()


## Arastirma ilerlediyse true: etkisi her istasyonun hizini degistirebilir.
func _learn() -> bool:
	var learned := false
	if sim.institute_upgrade_at > 0 and now >= sim.institute_upgrade_at:
		sim.institute_upgrade_at = 0
		sim.institute_level += 1
		_top = {}
	if not _study.is_empty():
		var id: String = _study["id"]
		if _study_left(id) <= 0:
			_crumb.erase(id)
			sim._advance_research(id)
			_study = {}
			_top = {}
			learned = true
	var unpaid := _pays_institute() and sim.spendable() < sim.institute_budget
	if unpaid != sim.institute_unpaid:
		sim.institute_unpaid = unpaid
		_top = {}
	if _scan > 0 and sim.nea_search_pts >= sim.nea_search_need():
		sim.nea_search_pts = 0
		sim.nea_found.append(sim.next_nea_target())
		_top = {}
	for aid in sim.anomaly_progress.keys():
		if sim.anomaly_hours(aid) >= sim.content.get_anomaly(aid).hours:
			sim.anomaly_progress.erase(aid)
			sim.anomalies_solved[aid] = true
			_top = {}
			_ship_at = now + 1    # isi biten gemi donuse gecer
	return learned


# ------------------------------------------------------------------- gemiler ---

## Bu istasyonun stoguna bakan (malzeme, yuk, yer, yakit bekleyen) gemi var mi?
func _ships_wait(st: Sim) -> bool:
	for sh in sim.ships:
		if sh.at != st.station_id or sh.state == Sim.ShipState.TRANSIT:
			continue
		if sh.state == Sim.ShipState.AWAITING or sh.stall == Sim.ShipStall.NO_FUEL \
				or sh.stall == Sim.ShipStall.NO_SPACE:
			return true
		if sh.state == Sim.ShipState.BERTHED and sh.phase != Sim.ShipPhase.READY:
			return true
	return false


func _ship_mark() -> int:
	var out: Array = []
	for sh in sim.ships:
		out.append([sh.state, sh.phase, sh.stall, sh.at, sh.leg, sh.berth, sh.slipway, sh.recall, sh.fuel_order])
	return out.hash()


## Sim'in gemi adimi; bir gemi durum degistirdiyse sonraki dakika yeniden.
func _step_ships() -> void:
	var before := _ship_mark()
	sim._step_ships()
	_adopt()
	_ship_at = now + 1 if _ship_mark() != before else _ship_agenda()


## Gemilerin saati belli olan ilk olayi: varis, yakit teslimi, pencere.
func _ship_agenda() -> int:
	var t := (now / Fixed.TICKS_PER_DAY + 1) * Fixed.TICKS_PER_DAY
	var hour := (now / Fixed.TICKS_PER_HOUR + 1) * Fixed.TICKS_PER_HOUR
	for sh in sim.ships:
		if sh.state == Sim.ShipState.TRANSIT:
			t = mini(t, sh.arrive_tick)
			continue
		if sh.fuel_order > 0:
			t = mini(t, sh.fuel_order_tick)
		if sh.state < Sim.ShipState.DOCKING:
			continue
		var leg := sim.ship_leg_target(sh)
		if leg == null:
			# Bostaki tasiyici: tasinacak yuk birikti mi?
			if sim.is_hauler(sh) and (sh.auto or not sh.routes.is_empty()):
				t = mini(t, (now / Post.RETRY + 1) * Post.RETRY)
			continue
		var wait := leg.ticks_to_green(sim.ship_leg_tick(sh))
		if wait > 0:
			t = mini(t, now + wait)
		# Gereken yakit takvimle degisir: yakit ya da hizli kalkis bekleyene
		# saat basi bakilir.
		if sh.stall == Sim.ShipStall.NO_FUEL or sh.hurry or sh.fast:
			t = mini(t, hour)
	return maxi(t, now + 1)


## Gemilerin bekledigi stok cizgileri: bosaltmaya yer, yukleyecek mal, yakit,
## kizaktakine malzeme. Parca parca (deponun %5'i) aktarilir.
func _draw_ship_lines() -> void:
	_ship_lines = []
	for p: Post in posts:
		var waiting := {}
		for sh in sim.ships:
			if sh.at != p.sim.station_id or sh.state == Sim.ShipState.TRANSIT:
				continue
			if sh.state == Sim.ShipState.AWAITING:
				var bill := sim.ship_bill(sh)
				for rid in bill.keys():
					var need := int(bill[rid]) - int(sh.staged.get(rid, 0))
					if need > 0:
						_ship_lines.append([p, rid, need * SCALE, true])
				continue
			if sh.state != Sim.ShipState.BERTHED:
				continue
			var fuel := sim.ship_def(sh).fuel
			if sh.stall == Sim.ShipStall.NO_FUEL:
				_rise(p, fuel, sim.ship_def(sh).fuel_capacity - sh.fuel)
			if sh.phase == Sim.ShipPhase.LOAD:
				for rid in sh.bring:
					_rise(p, String(rid), 1 << 40)
			elif not sh.cargo.is_empty():
				for rid in sh.cargo.keys():
					var room := p.sim.capacity_of(rid)
					if room <= 0 or int(sh.cargo[rid]) <= 0:
						continue
					# Yer once gemiye: uretim, bekleyen kargonun yerini kapamaz.
					if sh.stall == Sim.ShipStall.NO_SPACE:
						waiting[rid] = true
					var part := mini(int(sh.cargo[rid]), maxi(room / 20, 1))
					_ship_lines.append([p, rid, (room - part) * SCALE + 1, false])
		if waiting != p.flow.waiting:
			p.flow.waiting = waiting
			p.flow.stir()


## Stok bir parca artinca (ya da depo dolmaya yaklasinca) yeniden bak.
func _rise(p: Post, rid: String, want: int) -> void:
	var cap := int(p.flow.cap.get(rid, 0))
	var part := mini(want, maxi(p.sim.capacity_of(rid) / 20, 1)) * SCALE
	var line := mini(int(p.flow.stock.get(rid, 0)) + part, cap - 2 * int(p.flow._in_max.get(rid, 0)))
	if line > int(p.flow.stock.get(rid, 0)):
		_ship_lines.append([p, rid, line, true])


# --------------------------------------------------------------- Sim ile esleme ---

## Ince olcekli degerleri Sim'in tamsayilarina yazar (asagi yuvarlayarak).
func _pull() -> void:
	# Defter once yazilir: birikenler biten gunundur.
	for cat in _open.keys():
		var whole: int = int(_open[cat]) / SCALE
		if whole != 0:
			_open[cat] = int(_open[cat]) - whole * SCALE
			sim._book(cat, whole)
	_fade()
	for p in posts:
		p.pull(now)
	sim.credits = Fixed.div_floor(money, SCALE)
	sim.debt_minutes = _debt / SCALE


## Pazar her saat basi bir kez erir.
func _fade() -> void:
	for _h in now / Fixed.TICKS_PER_HOUR - _faded:
		if sim.market.is_empty():
			break
		sim._fade_market()
	_faded = now / Fixed.TICKS_PER_HOUR
