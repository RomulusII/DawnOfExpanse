extends TestCase
## Insa ekonomisi testi: yapi taslari, siparis, transit, dok ve iade.
##
## Bu katman oyunun omurgasi: modullerin bedava olmasi, konsept dokumunun
## "Dunya'ya bagimliliktan kurtulma" yayini anlamsiz kiliyordu.

const MAX_TICKS := 600


func expected_stages() -> Array[String]:
	return ["tasari_bedava", "kismi_tedarik", "sokum_iadesi", "siparis_tavanlari",
		"liman_kilidi", "butce"]


func run() -> void:
	_test_design_is_free()
	_test_partial_fulfilment()
	_test_dismantle_refunds()
	_test_order_ceilings()
	_test_port_locks_when_full()
	_test_budget_is_binding()


func _test_design_is_free() -> void:
	var db := ContentLoader.new().load_all()
	var sim := Sim.new(db)
	var before := sim.amount_of("struct")

	check(sim.apply_action({ "type": "attach", "parent": 1, "dir": "e", "module": "truss" }),
		"omurga takilamadi")
	var m := sim.get_module(3)
	eq(m.state, Sim.ModuleState.PLANNED, "yeni modul tasari olarak baslamadi")
	eq(sim.amount_of("struct"), before, "tasari asamasinda malzeme harcandi")
	eq(sim.pending_bill().size(), 0, "onaylanmamis tasari faturaya girdi")

	check(sim.apply_action({ "type": "commit" }), "tasari onaylanamadi")
	eq(m.state, Sim.ModuleState.AWAITING, "onaydan sonra kuyruga girmedi")
	gte(int(sim.pending_bill().get("struct", 0)), 1, "onaydan sonra fatura olusmadi")
	eq(sim.amount_of("struct"), before, "kuyruga girerken malzeme harcandi")

	sim.step()
	eq(m.state, Sim.ModuleState.BUILDING, "malzeme varken insaat baslamadi")
	lte(sim.amount_of("struct"), before - 1, "insaat malzeme harcamadi")
	stage_done("tasari_bedava")


## KISMI TEDARIK: her modul KENDI faturasi karsilandiginda baslar. Aksi halde
## tek eksik elektronik butun tasarimi dondururdu ve bu can sikici olurdu.
func _test_partial_fulfilment() -> void:
	var db := ContentLoader.new().load_all()
	var sim := Sim.new(db)
	# Omurga yalnizca yapi elemani ister; elektrolizor ayrica mekanizma+elektronik.
	sim.apply_action({ "type": "attach", "parent": 1, "dir": "e", "module": "truss" })
	sim.apply_action({ "type": "attach", "parent": 3, "dir": "e", "module": "electrolyzer" })
	sim.apply_action({ "type": "commit" })
	# Elektronigi sifirla: elektrolizor kurulamaz hale gelsin.
	sim.store["elec"] = 0
	sim.step()

	eq(sim.get_module(3).state, Sim.ModuleState.BUILDING,
		"faturasi karsilanan omurga baslamadi")
	eq(sim.get_module(4).state, Sim.ModuleState.AWAITING,
		"faturasi karsilanmayan modul yine de baslatildi")
	stage_done("kismi_tedarik")


## Sokulen modulun faturasi TAM iade edilir: skor sure oldugu icin bedel zaten
## zamandir, malzemeden ayrica kesmek denemeyi cezalandirirdi.
func _test_dismantle_refunds() -> void:
	var db := ContentLoader.new().load_all()
	var sim := Sim.new(db)
	var before := sim.amount_of("struct")
	sim.apply_action({ "type": "attach", "parent": 1, "dir": "e", "module": "truss" })
	sim.apply_action({ "type": "commit" })
	sim.step()
	var during := sim.amount_of("struct")
	lte(during, before - 1, "insaat malzeme harcamadi")

	check(sim.apply_action({ "type": "remove", "module": 3 }), "modul sokulemedi")
	eq(sim.amount_of("struct"), before, "sokum faturayi tam iade etmedi")

	# Odenmemis bir tasarinin iadesi de olmaz.
	sim.apply_action({ "type": "attach", "parent": 1, "dir": "w", "module": "truss" })
	sim.apply_action({ "type": "remove", "module": 4 })
	eq(sim.amount_of("struct"), before, "odenmemis tasari icin iade yapildi")
	stage_done("sokum_iadesi")


func _test_order_ceilings() -> void:
	var db := ContentLoader.new().load_all()
	var sim := Sim.new(db)
	var s := db.get_supplier("earth")
	gte(s.max_payload, 1, "tedarikcinin tasima kapasitesi tanimsiz")

	# Roket kapasitesini asan siparis reddedilir ve kredi harcanmaz.
	var credits := sim.credits
	check(not sim.apply_action({ "type": "order", "supplier": "earth",
		"items": { "struct": 100000 } }), "kapasiteyi asan siparis kabul edildi")
	eq(sim.credits, credits, "reddedilen siparis kredi harcadi")
	eq(sim.orders.size(), 0, "reddedilen siparis kuyruga girdi")

	# Butceyi asan siparis de reddedilir.
	sim.credits = 10
	check(not sim.apply_action({ "type": "order", "supplier": "earth",
		"items": { "struct": 10 } }), "butceyi asan siparis kabul edildi")
	sim.credits = credits

	# Gecerli siparis kredi harcar ve TAM transit suresi sonunda iner.
	sim.store["struct"] = 0
	check(sim.apply_action({ "type": "order", "supplier": "earth",
		"items": { "struct": 10 } }), "gecerli siparis reddedildi")
	lte(sim.credits, credits - 1, "siparis kredi harcamadi")
	for _i in s.transit_ticks - 1:
		sim.step()
	eq(sim.amount_of("struct"), 0, "siparis transit suresi dolmadan indi")
	sim.step()
	gte(sim.amount_of("struct"), 10, "siparis transit sonunda inmedi")
	stage_done("siparis_tavanlari")


## Depoya sigmayan kargo dokta bekler ve o liman KILITLENIR. Depo kapasitesi
## boylece bir sayi degil, zamanlama problemi olur.
func _test_port_locks_when_full() -> void:
	var db := ContentLoader.new().load_all()
	var sim := Sim.new(db)
	var s := db.get_supplier("earth")

	# Su kapasitesi baslangicta yalnizca kontrol modulunun kucuk tanki kadardir
	# ve zaten doludur; gelen su inecek yer bulamaz.
	eq(sim.amount_of("water"), sim.capacity_of("water"), "baslangicta su tanki dolu degil")
	check(sim.apply_action({ "type": "order", "supplier": "earth",
		"items": { "water": 100000 } }), "su siparisi verilemedi")
	for _i in s.transit_ticks + 2:
		sim.step()
	check(sim.port_locked, "bosaltilamayan kargo limani kilitlemedi")

	# Iade bedelin yarisini geri verir ve limani serbest birakir.
	var credits := sim.credits
	var order_cost: int = sim.orders[0].cost
	check(sim.apply_action({ "type": "return_order", "order": sim.orders[0].id }),
		"siparis iade edilemedi")
	eq(sim.credits, credits + order_cost / 2, "iade bedelin yarisini vermedi")
	sim.step()
	check(not sim.port_locked, "iadeden sonra liman hala kilitli")
	stage_done("liman_kilidi")


## Para gercekten bir kisit mi? Referans kosu butceyi asmamali ama rahat da
## olmamali — asilirsa ekonomi anlamsiz, cok dar kalirsa oyun denenemez olur.
func _test_budget_is_binding() -> void:
	var db := ContentLoader.new().load_all()
	var goal := FuelGoal.new()
	var sim := goal.run(db, SliceSolution.build(true), MAX_TICKS)
	check(goal.reached, "referans kosu yakit hedefine ulasamadi — butce testi anlamsiz olur")
	gte(sim.credits, 0, "kredi negatife dustu")

	var spent := db.scenario.start_credits - sim.credits
	gte(spent, db.scenario.start_credits / 2,
		"referans kosu butcenin yarisini bile harcamiyor — para kisit degil")
	lte(spent, db.scenario.start_credits, "referans kosu butceyi asti")
	stage_done("butce")
