extends SceneTree
## Sunum katmani duman testi (headless).
##
##   godot --headless --path . --script res://tools/ui_smoke.gd
##
## Ekran olmadan, [3] katmaninin [1] ile sozlesmesini dogrular:
## port dugmesi -> tasari -> insa et -> siparis -> malzeme -> insaat.
## Cikis kodu: 0 = gecti.

var main: Control
var failures: Array[String] = []
var checks := 0
var frame := 0


func _initialize() -> void:
	main = (load("res://game/main.tscn") as PackedScene).instantiate()
	root.add_child(main)


func _process(_delta: float) -> bool:
	frame += 1
	if frame == 2:
		_drive()
	if frame < 6:
		return false
	_report()
	return true


func _drive() -> void:
	# 1) Oyun bos baslamaz: kontrol + en az bir dok hazir gelir.
	#    Dok olmadan hicbir siparis inemez, yani oyun baslamaz bile.
	_check(main.sim.modules.size() == 2, "kontrol + dok ile baslanmadi")
	_check(main.sim.berth_total() >= 1, "baslangicta iskele yok")
	_check(main.sim.free_ports(1).size() == 3, "kontrolun uc bos portu olmali")
	_check(_cell_count() == 2, "baslangic modulleri icin izgara hucresi olusmadi")
	_check(main.sim.credits == main.content.scenario.start_credits, "baslangic butcesi konmadi")

	# 2) Takilan modul once TASARIDIR: malzeme henuz harcanmaz.
	var struct_before: int = main.sim.amount_of("struct")
	_attach(1, "e", "truss")
	_check(main.sim.modules.size() == 3, "takma eylemi modul yaratmadi")
	_check(main.sim.get_module(3).state == Sim.ModuleState.PLANNED, "yeni modul tasari degil")
	_check(main.sim.amount_of("struct") == struct_before, "tasari asamasinda malzeme harcandi")
	_check(main.sim.planned_count() == 1, "tasari sayaci yanlis")

	# 3) "Insa Et" tasariyi malzeme kuyruguna alir.
	main._on_commit_pressed()
	_check(main.sim.get_module(3).state == Sim.ModuleState.AWAITING, "onaydan sonra kuyruga girmedi")
	_check(main.sim.planned_count() == 0, "onaydan sonra tasari kaldi")

	# 4) Malzeme varsa insaat baslar ve fatura stoktan duser.
	main.sim.step()
	_check(main.sim.get_module(3).state == Sim.ModuleState.BUILDING, "malzeme varken insaat baslamadi")
	_check(main.sim.amount_of("struct") < struct_before, "insaat malzeme harcamadi")

	# 5) Siparis planlayici iki tavana birden uymali: depo boslugu ve roket
	#    kapasitesi. Sigmayan siparis limani kilitler ve sebebi gorunmez.
	var big: Dictionary = main._plan_block_order()
	if not big.is_empty():
		var s: ContentDb.SupplierDef = main.content.get_supplier(main._supplier_id())
		_check(main.content.order_payload(big) <= s.max_payload,
			"planlanan siparis roket kapasitesini asiyor")
		for rid in big.keys():
			_check(int(big[rid]) <= main.sim.capacity_of(String(rid)),
				"planlanan siparis depo kapasitesini asiyor: %s" % rid)

	# 6) Siparis kredi harcar ve transit suresi sonunda iner.
	var credits_before: int = main.sim.credits
	main._do({ "type": "order", "supplier": "earth", "items": { "struct": 10 } })
	_check(main.sim.credits < credits_before, "siparis kredi harcamadi")
	_check(main.sim.orders.size() == 1, "siparis olusmadi")
	var arrived_struct: int = main.sim.amount_of("struct")
	for _i in main.content.get_supplier("earth").transit_ticks + 2:
		main.sim.step()
	_check(main.sim.amount_of("struct") > arrived_struct, "siparis transit sonunda inmedi")

	# 7) Kapasiteyi asan siparis reddedilmeli — kredi hic harcanmamali.
	credits_before = main.sim.credits
	_check(not main.sim.apply_action({ "type": "order", "supplier": "earth",
		"items": { "struct": 5000 } }), "roket kapasitesini asan siparis kabul edildi")
	_check(main.sim.credits == credits_before, "reddedilen siparis kredi harcadi")

	# 8) Her kabul edilen eylem replay'e tam olarak bir kez yazilmali.
	#    (takma + commit + siparis = 3)
	_check(main.replay.actions.size() == 3,
		"replay kaydi eylemlerle ortusmuyor: %d" % main.replay.actions.size())

	# 9) Yorunge dongusu isliyor olmali.
	_check(main.sim.altitude < main.content.scenario.start_altitude,
		"surukleme irtifayi hic dusurmedi")


func _attach(parent_id: int, dir: String, module_id: String) -> void:
	main._on_port_pressed(parent_id, dir)
	# main degiskeni Control olarak tipli oldugu icin uyeleri Variant doner;
	# ":=" ile cikarim bu projede parse hatasidir, tip acikca yazilir.
	var index: int = main._menu_options.find(module_id)
	if index < 0:
		_check(false, "port menusunde '%s' yok" % module_id)
		return
	main._on_menu_selected(index)
	main._rebuild_station()


func _cell_count() -> int:
	return main._cells.size()


func _check(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures.append(message)


func _report() -> void:
	print("")
	print("Sunum katmani duman testi")
	print("-".repeat(50))
	if failures.is_empty():
		print("  gecti — %d dogrulama" % checks)
	else:
		for f in failures:
			print("  KALDI - " + f)
	print("")
	quit(1 if not failures.is_empty() else 0)
