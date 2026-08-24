extends SceneTree
## Sunum katmani duman testi (headless).
##
##   godot --headless --path . --script res://tools/ui_smoke.gd
##
## Ekran olmadan, [3] katmaninin [1] ile sozlesmesini dogrular:
## port dugmesi -> modul takma -> izgara hucresi. Cikis kodu: 0 = gecti.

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
	# 1) Oyun bos baslamaz: kok modul hazir durur ve dort portu vardir.
	_check(main.sim.modules.size() == 1, "kok modul yerlestirilmedi")
	_check(main.sim.free_ports(1).size() == 4, "kok modulun dort bos portu olmali")
	_check(_cell_count() == 1, "kok modul icin izgara hucresi olusmadi")
	_check(_port_button_count() == 4, "kok modulun portlari icin dugme olusmadi")

	# 2) Porta modul takmak hem simulasyona hem gorunume yansimali.
	_attach(1, "e", "truss")
	_check(main.sim.modules.size() == 2, "takma eylemi modul yaratmadi")
	_check(_cell_count() == 2, "takma eylemi izgara hucresi yaratmadi")

	# 3) Dolu hucreye takilamaz.
	_check(not main.sim.can_attach(1, "e", "solar"), "dolu hucreye takma kabul edildi")

	# 4) Tek portlu modul takildiktan sonra dallanmaz.
	_attach(2, "e", "solar")
	_check(main.sim.free_ports(3).is_empty(), "tek portlu modulun bos portu var")

	# 5) Kok modul sokulemez; uzerinde modul olan modul de sokulemez.
	_check(not main.sim.apply_action({ "type": "remove", "module": 1 }), "kok modul sokulebildi")
	_check(not main.sim.apply_action({ "type": "remove", "module": 2 }),
		"uzerinde modul olan omurga sokulebildi")

	# 6) Her kabul edilen eylem replay'e tam olarak bir kez yazilmali.
	_check(main.replay.actions.size() == 2,
		"replay kaydi eylemlerle ortusmuyor: %d" % main.replay.actions.size())

	# 7) Simulasyon ilerleyebilmeli ve yorunge dongusu isliyor olmali.
	for _i in Fixed.ORBIT_TICKS:
		main.sim.step()
	_check(main.sim.tick == Fixed.ORBIT_TICKS, "simulasyon beklenen tick sayisina ulasmadi")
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


func _port_button_count() -> int:
	return main._port_buttons.size()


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
