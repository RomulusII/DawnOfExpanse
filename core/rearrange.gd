class_name Rearrange
extends RefCounted
## Ussu yeniden duzenleme PLANI (Akin, 2026-12-29; docs/08 §9).
##
## Kok yerinde kalir; oteki butun moduller bos bir usse, otomatik yerlestirmenin
## (Sim.quick_spot) sectigi yerlere sirayla yeniden konur. Boylece sonuc elle
## kurulabilecek bir ustur (her adim olagan yerlesim kuralina uyar) ve derli
## toplu yerlesim puanini kullanir. Eldeki omurgalar yeniden kullanilir, yeni
## yerlesimde gerekmeyenler ve koridorlar plana girmez (uygulanirken sokulur,
## bedeli iade edilir); yetmezse yeni omurga istenir (id 0).
##
## drop_small ("Kucuk modulleri sok", Akin 2026-12-29): ayni turun daha buyuk
## boyu kurulu olan moduller (Sim.droppable_small) plana hic girmez; uygulanirken
## sokulur, bedelleri iade edilir. Daha az modul: plan da kisalir (telefonda
## 345 modul 32 sn, 239 modul 18,5 sn).
##
## Plan bir KOPYA uzerinde cikarilir, gercek kosuya dokunmaz. Uzun surer (her
## modul icin bir yer aramasi): step() bir modul yerlestirir, cagiran kareler
## arasina boler. Sonuc `steps`, Sim'in "rearrange" eylemine aynen verilir;
## kurallari o eylem yeniden denetler.
##
## SIRA (denenip secildi, tests/test_rearrange.gd): once kurulu moduller, sonra
## insaati bitmemisler (kurulu govde ve ARGE baglantisi yarim modullere
## dayanmasin). Her grupta once basincli govde, sonra bilim platformlari, sonra
## buyukten kucuge oteki moduller; onunde alani olanlar (liman, kizak, kazici)
## en sonda uca gider.

var work: Sim                              ## calisma kopyasi (istasyon)
var steps: Array = []                      ## [[id, x, y], ...]; id 0 = yeni omurga
var failed := ""                           ## plan cikmadiysa yerlesemeyen modulun tipi
var done := false
var moved := 0                             ## yeri (ya da yonu) degisen modul sayisi
var total := 0                             ## yerlestirilecek modul sayisi
var drop_small := false                    ## kucuk moduller plana girmez (sokulur)
var dropped := {}                          ## sokulecek kucukler: modul tipi -> adet
var dropped_n := 0

var session := true                        ## arama oturumu plan boyunca acik
var _world: Sim                            ## kopya dunya (istasyon onu zayif tutar)
var _todo: Array[Sim.StationModule] = []
var _late: Array[Sim.StationModule] = []   ## bu turda yeri cikmayanlar
var _spare: Array[Sim.StationModule] = []  ## yeniden kullanilacak omurgalar
var _was := {}                             ## id -> [x, y, zone_dir, foot_dir]
var _progress := false                     ## bu turda en az bir modul yerlesti
var _truss_ok := false                     ## yeni omurga kurulabilir mi (kilit, adet)


## station: duzenlenecek istasyon (Safak ya da bir asteroit ussu). Dunyanin
## kopyasi alinir; istasyon o kopyada aranir.
## keep_session = false: yalniz test (her aramada taze oturum; plan ayni cikmali).
static func begin(station: Sim, keep_session := true, drop := false) -> Rearrange:
	var r := Rearrange.new()
	r.session = keep_session
	r.drop_small = drop
	r._world = station.world().clone()
	r.work = r._world.get_station(station.station_id)
	r._prepare()
	return r


func _prepare() -> void:
	var c := work.content
	var truss := c.filler_of(false)
	_truss_ok = truss != null and work.quick_block(truss.id) == Sim.PlaceError.OK
	# Yerlesen moduller zaten ussun: kilit / adet / on modul kosulu sorulmaz.
	work._owned = true
	for m in work.modules:
		_was[m.id] = [m.x, m.y, m.zone_dir, m.foot_dir]
	var small := {}
	if drop_small:
		for m in work.droppable_small():
			small[m.id] = true
	var lifted := work._lift_all()
	if not work._stays_connected_without(null, false):
		# Yerinde kalan bir modul koke oteki modullerle bagliydi: duzenlenemez.
		for m in work.modules:
			if m.id != work._root_id():
				failed = m.def_id
		done = true
		return
	var ids: Array = lifted.keys()
	ids.sort()
	for id: int in ids:
		var m: Sim.StationModule = lifted[id]
		var d := c.get_module(m.def_id)
		if small.has(id):
			dropped[m.def_id] = int(dropped.get(m.def_id, 0)) + 1
			dropped_n += 1
		elif not d.filler:
			_todo.append(m)
		elif not d.pressurized:
			_spare.append(m)
	_todo.sort_custom(func(a: Sim.StationModule, b: Sim.StationModule) -> bool:
		var ka := _rank(a)
		var kb := _rank(b)
		return ka < kb if ka != kb else a.id < b.id)
	# Kurulu omurgalar once kullanilir.
	_spare.sort_custom(func(a: Sim.StationModule, b: Sim.StationModule) -> bool:
		return a.id < b.id if a.is_built() == b.is_built() else a.is_built())
	total = _todo.size()
	done = _todo.is_empty()
	# Arama oturumu plan boyunca acik kalir (calisma kopyasi yalniz bizim):
	# her yer aramasi alan listelerini bastan kurmaz, _set_down gunceller.
	# Plan ayni cikar, 329 modulde 4,4 -> 3,5 sn (tests/test_rearrange.gd "plan").
	if session:
		work.scan_begin()


## Yerlestirme sirasi (kucuk once). Bkz. sinif aciklamasi.
func _rank(m: Sim.StationModule) -> int:
	var d := work.content.get_module(m.def_id)
	var k := 0 if m.is_built() else 1000
	if d.port_area > 0 or d.has_zone() or (d.footprint > 0 and not d.multicell):
		return k + 900
	if d.rd_core:
		return k
	if d.pressurized:
		return k + 100
	if not d.rd_addon.is_empty():
		return k + 200
	return k + 300 + (10 - mini(d.footprint, 10)) * 10


## Bir modul yerlestirir. true: daha is var.
func step() -> bool:
	if done:
		return false
	if _todo.is_empty():
		if _late.is_empty() or not _progress:
			done = true
			if not _late.is_empty():
				failed = _late[0].def_id
				steps = []
			return false
		_todo = _late
		_late = []
		_progress = false
	var m: Sim.StationModule = _todo.pop_front()
	var spot := work.quick_spot(m.def_id)
	if not spot.is_empty() and (spot["truss"] as Array).size() > _spare.size() and not _truss_ok:
		spot = {}                  # yeni omurga gerek ama kurulamiyor
	if spot.is_empty():
		_late.append(m)
		return true
	var truss := work.content.filler_of(false)
	for t: Vector2i in spot["truss"]:
		var f: Sim.StationModule = null
		if _spare.is_empty():
			f = work._new_module(t.x, t.y, truss, "")
			steps.append([0, t.x, t.y])
		else:
			# O hucrede zaten duran omurga varsa o kalir (kimlikler bosuna yer
			# degistirmesin: duzenli us ikinci kez duzenlenince hic kaymaz).
			var pick := 0
			for i in _spare.size():
				var w: Array = _was[_spare[i].id]
				if int(w[0]) == t.x and int(w[1]) == t.y:
					pick = i
					break
			f = _spare[pick]
			_spare.remove_at(pick)
			steps.append([f.id, t.x, t.y])
		work._set_down(f, t.x, t.y)
		_note(f)
	var at: Vector2i = spot["at"]
	work._set_down(m, at.x, at.y)
	steps.append([m.id, at.x, at.y])
	_note(m)
	_progress = true
	if _todo.is_empty() and _late.is_empty():
		done = true
		return false
	return true


func _note(m: Sim.StationModule) -> void:
	var w: Array = _was.get(m.id, [])
	if not w.is_empty() and (int(w[0]) != m.x or int(w[1]) != m.y or String(w[2]) != m.zone_dir or String(w[3]) != m.foot_dir):
		moved += 1


## Yeri belli olan modul sayisi (0..total): ilerleme cubugu icin.
func placed() -> int:
	return total - _todo.size() - _late.size()


## Plan bir sey degistiriyor mu? (Hicbir modul kaymiyor ve hicbir dolgu parca
## sokulmuyorsa uygulamaya deger yok.)
func changes() -> bool:
	if failed != "" or steps.is_empty():
		return false
	if moved > 0:
		return true
	var placed := {}
	for s: Array in steps:
		placed[int(s[0])] = true
	for m in work.modules:
		placed[m.id] = true
	for id: int in _was.keys():
		if not placed.has(id):
			return true
	return false
